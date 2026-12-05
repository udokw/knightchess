"""从 Q 版概念图（cn_*.jpg / dirA*.jpg）抠出可喂混元的正视参考图。

产物：RGBA PNG —— RGB 为深底合成图（投影/预览用），alpha 为角色遮罩（gen_shape 用）。
按 piecepipe README 的源图口径：全身、无底座、透明底；不做重绘，只做抠像与去座。

用法：
  python prep_concept_ref.py --id daoshi --min daoshi
  python prep_concept_ref.py --all
"""
import argparse
import os

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = r'g:\AI\app逆向\KnightChessGodot'
ART = os.path.join(ROOT, 'design-demos', 'pieces', 'art')
OUT = os.path.join(ROOT, '_staging', 'refs_cn')

SRC = {
    'swordsman': 'cn_jianke.jpg',
    'daoshi': 'cn_daoshi.jpg',
    'gongshou': 'cn_gongshou.jpg',
    'diwang': 'cn_diwang.jpg',
    'anqi': 'cn_anqi.jpg',
    'biaoshi': 'cn_biaoshi.jpg',
    'jiguan': 'cn_jiguan.jpg',
}


def fg_mask(arr):
    """背景是深蓝渐变（蓝道远高于红/绿），角色里既有纯黑靴也有深紫/深蓝袍。
    单阈值色差会把深色袍子打成洞，所以用"强种子 + 测地膨胀"：
      强种子 = 与行背景色差大，或明显不偏蓝（蓝不占优）且不是纯背景黑；
      弱掩膜 = 色差 > 0.045（容忍渐变）；
      在弱掩膜里从强种子长出去，最后补洞、保留主体与细长部件。"""
    h, w, _ = arr.shape
    edge = np.concatenate([arr[:, :10], arr[:, -10:]], axis=1)
    bg = np.median(edge, axis=1)                     # (h,3) 逐行背景色
    d = np.abs(arr - bg[:, None, :]).max(2)
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    lum = arr @ np.array([0.299, 0.587, 0.114])
    blue_dom = b - np.maximum(r, g)
    strong = ((d > 0.14) | ((blue_dom < 0.04) & (lum > 0.07))) & (d > 0.06)
    weak = d > 0.075
    m = ndi.binary_propagation(strong, mask=weak)
    # 背景光晕：概念图给角色打了紫色环境光，紧贴轮廓的背景会变紫，色差判据抓不住。
    # 改用"从画面边缘沿低梯度区泛洪"：背景是平滑的，角色轮廓/细节是高频边，泛洪到边为止。
    gx = ndi.sobel(arr[..., 0], axis=1)
    gy = ndi.sobel(arr[..., 0], axis=0)
    G = np.hypot(gx, gy)
    for c in (1, 2):
        G = np.maximum(G, np.hypot(ndi.sobel(arr[..., c], axis=1), ndi.sobel(arr[..., c], axis=0)))
    smooth = G < 0.075
    seed = np.zeros_like(m)
    seed[0, :] = seed[-1, :] = seed[:, 0] = seed[:, -1] = True
    seed &= smooth
    bgflood = ndi.binary_propagation(seed, mask=smooth)
    bgflood = ndi.binary_dilation(bgflood, iterations=2)
    m &= ~bgflood
    bg_like = (r < 0.075) & (g < 0.10) & (b > 0.09)
    m &= ~bg_like
    m = ndi.binary_closing(m, iterations=4)
    m = ndi.binary_fill_holes(m)
    m = ndi.binary_opening(m, iterations=2)
    # 右下角"AI 生成"水印：不属于角色，直接抹掉
    m[int(h * 0.88):, int(w * 0.78):] = False
    lab, n = ndi.label(m)
    if n == 0:
        return m
    sizes = ndi.sum(m, lab, range(1, n + 1))
    keep = np.zeros(n + 1, bool)
    keep[int(np.argmax(sizes)) + 1] = True
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        if len(ys) and (ys.max() - ys.min()) > 0.05 * h and sizes[i - 1] > 0.002 * h * w:
            keep[i] = True                      # 兵器/拂尘/发绺等细长部件
    return keep[lab]


def drop_pedestal(m, arr):
    """去掉脚下的云纹石座。

    石座 = 全身最宽段（宽度骤增），从最宽行往上找到宽度跌破 62% 的行作为座顶；
    座顶以下只保留脚（亮度 < 0.30），并沿“脚底连通块”重建脚型，
    这样既不会把灰白座面留成裙摆，也不会把靴子切断。"""
    h, w = m.shape
    widths = np.array([np.count_nonzero(m[y]) for y in range(h)], np.float32)
    ks = np.ones(15, np.float32) / 15.0
    ws = np.convolve(widths, ks, mode='same')
    ys = np.where(widths > 0)[0]
    if len(ys) == 0:
        return m, None
    top, bot = int(ys[0]), int(ys[-1])
    span = max(bot - top + 1, 1)
    wmax = float(ws.max())
    y_wide = int(np.argmax(ws))
    cut = None
    for y in range(y_wide, top, -1):
        if ws[y] < 0.62 * wmax:
            cut = y
            break
    if cut is None or (bot - cut) < 0.03 * span or (bot - cut) > 0.32 * span:
        return m, None
    lum = arr @ np.array([0.299, 0.587, 0.114])
    # 平滑会把座顶判低十几像素，往上收一点，避免留下座面亮边
    cut = max(top + 1, cut - 14)
    out = m.copy()
    out[cut:, :] = False
    # 脚：座顶以下紧邻的暗像素连通块（从座顶上一行往下长），限制在座顶下 110px。
    # 先用竖向结构元开运算，切掉座面上的横向暗纹，只留真正有厚度的靴子。
    feet_seed = m & (lum < 0.30)
    feet_seed[:max(0, cut - 40), :] = False
    feet_seed[cut + 110:, :] = False
    # 只保留身体在座顶处的横向范围内，避免把地面阴影碎屑一起带回来
    band = m[max(0, cut - 80):max(1, cut - 15), :]
    if band.any():
        bx = np.nonzero(band.any(0))[0]
        feet_seed[:, :max(0, bx.min() - 12)] = False
        feet_seed[:, bx.max() + 12:] = False
    feet_seed = ndi.binary_opening(feet_seed, structure=np.ones((7, 5), bool))
    lab, n = ndi.label(feet_seed)
    if n:
        keep = np.zeros(n + 1, bool)
        for i in range(1, n + 1):
            yy, xx = np.nonzero(lab == i)
            if not len(yy):
                continue
            if (yy.max() - yy.min()) >= 18 and len(yy) >= 300 and yy.max() > cut - 2:
                keep[i] = True
        out |= keep[lab]
    # 座面上的柔和投影也是深蓝，会顺着靴子连回来；只在座顶以下按背景蓝剔除
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    below = np.zeros_like(out)
    below[cut:, :] = True
    out &= ~(below & (r < 0.075) & (g < 0.105) & (b > 0.085) & (b - r > 0.05))

    ys2 = np.where(out.any(1))[0]
    out[int(ys2[-1]) + 1:, :] = False
    return out, cut


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--all', action='store_true')
    a = ap.parse_args()
    ids = list(SRC) if a.all else [a.id]
    os.makedirs(OUT, exist_ok=True)
    for pid in ids:
        p = os.path.join(ART, SRC[pid])
        arr = np.asarray(Image.open(p).convert('RGB'), np.float32) / 255.0
        h, w, _ = arr.shape
        m = fg_mask(arr)
        m, cut = drop_pedestal(m, arr)
        # 边缘去溢色 + 1px 羽化
        alpha = ndi.gaussian_filter(m.astype(np.float32), 0.7)
        rgba = np.zeros((h, w, 4), np.uint8)
        rgb = arr.copy()
        bgc = np.array([0.09, 0.11, 0.16], np.float32)
        rgb[~m] = bgc
        rgba[..., :3] = (np.clip(rgb, 0, 1) * 255).astype(np.uint8)
        rgba[..., 3] = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
        # 裁掉大片空白：按遮罩 bbox 留 4% 边距（保持长宽比，仍是竖图）
        ys, xs = np.nonzero(m)
        y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
        pad = int(0.04 * max(y1 - y0, x1 - x0))
        y0 = max(0, y0 - pad); y1 = min(h - 1, y1 + pad)
        x0 = max(0, x0 - pad); x1 = min(w - 1, x1 + pad)
        # 保持正方形画幅（gen_shape 习惯），两侧补深底
        side = max(y1 - y0, x1 - x0) + 1
        cy, cx = (y0 + y1) // 2, (x0 + x1) // 2
        ny0 = max(0, cy - side // 2); nx0 = max(0, cx - side // 2)
        crop = rgba[ny0:ny0 + side, nx0:nx0 + side]
        d = os.path.join(OUT, pid)
        os.makedirs(d, exist_ok=True)
        Image.fromarray(crop).save(os.path.join(d, 'front.png'))
        Image.fromarray(crop).save(os.path.join(d, 'front_dark.png'))
        cov = m.mean()
        print('%-9s %s cut=%s fg=%.3f out=%s' % (pid, SRC[pid], cut, cov, crop.shape))


if __name__ == '__main__':
    main()
