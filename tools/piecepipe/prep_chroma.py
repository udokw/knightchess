"""绿幕环绕图预处理：抠绿 -> 去溢色 -> 去水印/碎块 -> 深色底 + 真 alpha。

重要：Hunyuan3D 的 pipeline 直接用 PNG 的 alpha 通道做前景遮罩。
      若只给不透明 RGB，它会把整张矩形当主体，生成一块大平板（实测）。
      所以本脚本输出 RGBA：RGB 为深底合成图（给投影烘焙用），alpha 为角色遮罩（给 gen_shape 用）。

用法：
  python prep_chroma.py --in a.jpg --out a_prep.png [--mask a_mask.png] [--bg 38,42,56]
"""
import argparse, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi


def green_key(arr):
    """回归绿幕判定：绿色通道显著高于红/蓝，且整体亮度够高。"""
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    green = (g > 0.35) & (g - np.maximum(r, b) > 0.12)
    return green


def drop_base(fg, arr, ratio=0.24):
    """裁掉概念图脚下的云纹石座。

    24 张概念图全部站在同一块石座上，它会被一起重建出来，
    表现就是低模里脚下一块白/灰圆盘，以及纵向映射把石座纹路拉成竖条。
    判据：自底部往上，先经历"石座平台"的宽段，再遇到明显变窄处（小腿），
    从那里切断；且被切掉的高度不超过整图 24%。
    """
    h, w = fg.shape
    widths = np.array([np.count_nonzero(fg[y]) for y in range(h)], np.float32)
    ys = np.where(widths > 0)[0]
    if len(ys) == 0:
        return fg
    top, bot = int(ys[0]), int(ys[-1])
    span = max(bot - top + 1, 1)
    k = np.ones(9, np.float32) / 9.0
    ws = np.convolve(widths, k, mode='same')
    w_max = float(ws.max())
    # 石座必须够宽（脚踝带以上 25% 行都比它窄很多），否则视为没有底座
    cut = None
    for y in range(bot, top + int(0.45 * span), -1):
        if ws[y] >= 0.45 * w_max:
            continue
        cut = y
        break
    if cut is None:
        return fg
    y_cut = cut
    # 往上找到"从宽到窄"的最陡跳变点，作为真正的切面
    best, best_y = 0.0, None
    for y in range(cut, max(cut - int(0.16 * span), top), -1):
        d = float(ws[y] - ws[y - 1]) if y > 0 else 0.0   # 往上变窄 = 正值
        if d > best:
            best, best_y = d, y
    if best_y is None:
        return fg
    y_cut = best_y
    if (bot - y_cut) < 0.02 * span or (bot - y_cut) > ratio * span:
        return fg
    out = fg.copy()
    out[y_cut:, :] = False
    print('[prep] drop_base cut v=%.3f (切掉 %.1f%% 高度)' %
          (y_cut / max(h - 1, 1), 100.0 * (bot - y_cut) / span))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--in', dest='src', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--mask', default='')
    ap.add_argument('--bg', default='38,42,56')
    ap.add_argument('--min-comp', type=float, default=0.0015, help='保留的最小连通块面积占比')
    ap.add_argument('--keep-base', action='store_true', help='保留脚下石座（默认裁掉）')
    a = ap.parse_args()

    src = Image.open(a.src)
    arr = np.asarray(src.convert('RGB'), np.float32) / 255.0
    h, w, _ = arr.shape
    has_alpha = src.mode in ('RGBA', 'LA') or 'transparency' in src.info
    a_arr = None
    if has_alpha:
        a_arr = np.asarray(src.convert('RGBA'), np.uint8)[..., 3]
        if a_arr.min() > 8:          # 全不透明就不算真有 alpha
            has_alpha = False
    green = green_key(arr) if not has_alpha else np.zeros((h, w), bool)

    fg = (a_arr > 127) if has_alpha else ~green
    # 缩一圈，吃掉绿边溢色
    fg_er = ndi.binary_erosion(fg, iterations=2)
    # 保留：最大连通块 + 有明显高度的附带块（兵器/发绺），丢弃水印与噪点
    lab, n = ndi.label(fg_er)
    if n > 0:
        sizes = ndi.sum(fg_er, lab, range(1, n + 1))
        big = int(np.argmax(sizes)) + 1
        keep = np.zeros(n + 1, bool)
        keep[big] = True
        min_area = a.min_comp * sizes.max()
        for i in range(1, n + 1):
            if sizes[i - 1] < min_area:
                continue
            ys, xs = np.where(lab == i)[0], np.where(lab == i)[1]
            if ys.max() - ys.min() > 0.06 * h:      # 纵跨够长 -> 是角色部件
                keep[i] = True
        fg = keep[lab]
    fg = ndi.binary_fill_holes(fg)
    fg = ndi.binary_dilation(fg, iterations=1)
    if not a.keep_base:
        fg = drop_base(fg, arr)

    # 去绿溢：边缘像素若绿道高于红蓝均值则压回
    spill = fg & (arr[..., 1] > 0.5 * (arr[..., 0] + arr[..., 2]) + 0.02)
    arr[spill, 1] = 0.5 * (arr[spill, 0] + arr[spill, 2])

    bg = np.array([float(s) for s in a.bg.split(',')], np.float32) / 255.0
    out = arr.copy()
    out[~fg] = bg

    # 边缘 1px 抗锯齿过渡，避免硬绿边
    edge = fg & ~ndi.binary_erosion(fg, iterations=1)
    out[edge] = 0.75 * arr[edge] + 0.25 * bg

    rgba = np.zeros((h, w, 4), np.uint8)
    rgba[..., :3] = (np.clip(out, 0, 1) * 255).astype(np.uint8)
    alpha = np.clip(fg.astype(np.float32), 0, 1)
    alpha = ndi.gaussian_filter(alpha, 0.8)
    rgba[..., 3] = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(rgba).save(a.out)
    if a.mask:
        Image.fromarray((fg * 255).astype(np.uint8)).save(a.mask)
    print('[prep] %s fg=%.3f -> %s (RGBA)' % (os.path.basename(a.src), fg.mean(), a.out))


if __name__ == '__main__':
    main()
