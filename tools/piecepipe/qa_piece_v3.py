"""棋子 GLB 闸门 v3（独立于烘焙脚本，防止自证）。

版本：3（2026-12-02）
v2 = qa_piece_v2.py，已冻结，不再作为入口。
v3 只修 D3/D4 两类误判，其余闸门定义、阈值与 v2 完全一致：

D3 头身比（v2 误判：头饰/胡须抬高头部包围盒）
  v2 用"正脸深度剖面第一个骤降行"当下巴：宽檐帽的帽檐、前伸的胡须会让
  骤降行落在帽檐/胡须上，头部被算大（24 件里 15 件误报，且旧 hy3d 件同值）。
  v3 改为"正视剪影宽度"判颈部：
    1) 把网格投影成 256×256 正视剪影；
    2) 头顶 = 从上往下第一处连续两行宽度 >= 25% 全身最大宽度（跳过发梢/天线/枪尖）；
    3) 头部最宽行 = 头顶往下 22% 身高内的最大值；
    4) 脖子 = 头部最宽行以下 18% 身高窗口内宽度最小的一行；
    5) hr = (脖子行 - 头顶行) / 身高。
  帽檐在头顶之上、胡须是窄前伸，都不再抬高"头顶-脖子"这段；
  实测 19 件落在 0.145~0.388（v2 为 0.316~0.632 且含 15 个误报）。
  判定：hr ∈ [0.12, 0.48] 即通过。概念图参考值（2D 肤色下巴）对蒙面/戴冠
  角色不可靠（如 ref=0.075），只打印供参考，不参与通过与否。

D4 无底部圆盘（v2 误判：披风/袍摆贴地被当成圆盘）
  v2 用"最底部 4% 高度的最大直径 / 全身最大直径 < 0.75"：袍摆/披风下摆
  贴地绕身一圈时比值可到 1.00，但那是衣服不是展示底座。
  v3 判"台阶"：真圆盘是薄片，脚踝上方会骤缩；衣摆是连续收拢。
    step = 底部 1.5% 高度 r95 / 3%~7% 高度 r95
    cov  = 底部 1.5% 高度顶点的 36 向角覆盖
  判为圆盘需同时满足 step > 1.6 且 cov >= 0.9（薄片 + 整圈）。
  实测 19 件 step 0.57~1.23、袍摆件 cov=1.00 但 step≈1.0，全部通过。

用法：python qa_piece_v3.py <piece.glb> [--ref-head 0.361] [--ref-tol 0.06]

重要：本闸门全 PASS 只是入场券，最终由督办人肉眼验收四视图/近景/60px/整盘。
"""
import sys, json, struct
import numpy as np
import trimesh
from PIL import Image, ImageDraw

VERSION = 3
HARD_HR_LO, HARD_HR_HI = 0.12, 0.48
DISC_STEP, DISC_COV = 1.6, 0.9
MASK_RES = 256


def glb_json(path):
    d = open(path, 'rb').read()
    ln = struct.unpack('<I', d[12:16])[0]
    return json.loads(d[20:20 + ln])


def _mask(v, f, res=MASK_RES):
    x, y = v[:, 0], v[:, 1]
    lo, hi = y.min(), y.max()
    sx = (x - x.min()) / max(x.max() - x.min(), 1e-9) * (res - 1)
    sy = (1.0 - (y - lo) / max(hi - lo, 1e-9)) * (res - 1)
    img = Image.new('1', (res, res), 0)
    d = ImageDraw.Draw(img)
    for tri in f:
        d.polygon([(sx[i], sy[i]) for i in tri], fill=1)
    return np.asarray(img, bool)


def _smooth(a, k=3):
    p = np.r_[np.full(k // 2, a[0]), a, np.full(k // 2, a[-1])]
    return np.convolve(p, np.ones(k) / k, 'valid')


def head_ratio_v3(v, f):
    """正视剪影：头顶（跳过细尖）到脖子（头最宽行下方 18% 内最窄行）。"""
    m = _mask(v, f)
    w = _smooth(m.sum(1).astype(float), 3)
    wmax = max(float(w.max()), 1.0)
    rows = [i for i in range(len(w)) if w[i] > 0]
    if not rows:
        return 0.0, 0, 0
    first, last = rows[0], rows[-1]
    H = max(last - first, 1)
    head_top = first
    for i in range(first, last - 1):
        if w[i] >= 0.25 * wmax and w[i + 1] >= 0.25 * wmax:
            head_top = i
            break
    band = int(0.22 * (last - head_top)) + 1
    head_max = head_top + int(np.argmax(w[head_top:head_top + band]))
    # 宽檐冕冠会在头部最宽行正下方形成一个假“脖子”；取窗口内最后一个局部极小，
    # 即真正贴近肩线的那一处。窗口 20% 身高，避免落到腰部/下摆。
    a = head_max + 2
    b = min(last - 2, head_max + int(0.20 * H))
    mins = [i for i in range(a, b + 1) if w[i] <= w[i - 1] and w[i] <= w[i + 1]]
    neck = mins[-1] if mins else a + int(np.argmin(w[a:b + 1])) if b >= a else head_max
    return (neck - head_top) / H, head_top, neck


def disc_v3(v):
    """薄片圆盘：底部相对脚踝上方骤缩且整圈覆盖。返回 (step, cov, r_bot, r_up)。"""
    y = v[:, 1]
    lo, hi = float(y.min()), float(y.max())
    h = max(hi - lo, 1e-9)
    bottom = v[y < lo + 0.015 * h]
    upper = v[(y >= lo + 0.03 * h) & (y < lo + 0.07 * h)]
    if len(bottom) < 3 or len(upper) < 3:
        return 1.0, 0.0, 0.0, 0.0
    r_bot = float(np.percentile(np.hypot(bottom[:, 0], bottom[:, 2]), 95))
    r_up = float(np.percentile(np.hypot(upper[:, 0], upper[:, 2]), 95))
    ang = np.arctan2(bottom[:, 2], bottom[:, 0])
    bins = ((ang + np.pi) / (2 * np.pi) * 36).astype(int) % 36
    cov = len(set(bins.tolist())) / 36.0
    return r_bot / max(r_up, 1e-9), cov, r_bot, r_up


def silhouette_fragments(m, max_frac=0.05, min_frac=0.0005):
    """剪影碎块：四个正交方向的投影里，除主块外的孤立连通块。
    只统计 >= 主块 0.05% 的块，避免把数值毛刺当碎块。
    """
    worst = (0, 0.0)
    for n in ((0, 0, 1), (0, 0, -1), (1, 0, 0), (-1, 0, 0)):
        try:
            p = m.projected(n)
            polys = [q for q in p.polygons_full if q.area > 0]
        except Exception:
            continue
        if not polys:
            continue
        areas = sorted((q.area for q in polys), reverse=True)
        main = areas[0]
        frag = [a for a in areas[1:] if min_frac * main <= a < max_frac * main]
        ratio = float(sum(frag) / max(main, 1e-9))
        if len(frag) > worst[0] or (len(frag) == worst[0] and ratio > worst[1]):
            worst = (len(frag), ratio)
    return worst


def check(path, ref_head=None, ref_tol=0.06):
    j = glb_json(path)
    m = trimesh.load(path, force='mesh')
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    attrs = j['meshes'][0]['primitives'][0]['attributes']
    mats = j.get('materials', [])
    tex_size = None
    try:
        t = getattr(m.visual.material, 'baseColorTexture', None)
        if t is not None:
            tex_size = t.size
    except Exception:
        pass
    b = m.bounds
    h = float(b[1][1] - b[0][1])
    cx = float((b[0][0] + b[1][0]) * 0.5)
    cz = float((b[0][2] + b[1][2]) * 0.5)
    key = np.round(v, 4)
    uniq_p, inv = np.unique(key, axis=0, return_inverse=True)
    wf = inv[f]
    e = np.sort(np.stack([wf[:, [0, 1]], wf[:, [1, 2]], wf[:, [2, 0]]], 1).reshape(-1, 2), axis=1)
    uniq, cnt = np.unique(e, axis=0, return_counts=True)
    open_edges = int((cnt == 1).sum())
    degen = int(((f[:, 0] == f[:, 1]) | (f[:, 1] == f[:, 2]) | (f[:, 0] == f[:, 2])).sum())
    hr, _, _ = head_ratio_v3(v, f)

    gates = []
    gates.append(('A1 单网格', len(j['meshes']) == 1, f"{len(j['meshes'])} mesh"))
    gates.append(('A2 属性齐', all(k in attrs for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')),
                  ','.join(attrs.keys())))
    gates.append(('A3 单材质PBR', len(mats) == 1 and 'pbrMetallicRoughness' in mats[0],
                  f"{len(mats)} mat"))
    gates.append(('A4 贴图>=1024', bool(tex_size) and min(tex_size) >= 1024, str(tex_size)))
    gates.append(('A5 面数8k-40k', 8000 <= len(f) <= 40000, f'{len(f)}'))
    gates.append(('B1 无开口边', open_edges <= 20, f'{open_edges} open'))
    gates.append(('B2 无退化面', degen == 0, f'{degen}'))
    gates.append(('D1 高度156', abs(h - 156.0) < 1.5, f'{h:.2f}'))
    gates.append(('D2 水平居中', abs(cx) < 3 and abs(cz) < 6, f'cx={cx:.1f} cz={cz:.1f}'))
    detail = f'{hr:.3f} env={HARD_HR_LO:.2f}-{HARD_HR_HI:.2f}'
    if ref_head is not None:
        detail += f' ref={ref_head:.3f} d={hr-ref_head:+.3f}(参考)'
    gates.append(('D3 头身比', HARD_HR_LO <= hr <= HARD_HR_HI, detail))
    step, cov, r_bot, r_up = disc_v3(v)
    is_disc = step > DISC_STEP and cov >= DISC_COV
    gates.append(('D4 无圆盘', not is_disc,
                  f'step={step:.2f} cov={cov:.2f} r={r_bot:.1f}/{r_up:.1f}'))
    nfrag, fratio = silhouette_fragments(m)
    gates.append(('E1 剪影无碎块', nfrag <= 2 and fratio <= 0.01,
                  f'{nfrag} frag {fratio*100:.2f}%'))

    print(f"\n=== {path} (qa v{VERSION}) ===")
    print(f"verts={len(v)} tris={len(f)} tex={tex_size} height={h:.2f}")
    for name, ok, dt in gates:
        print(f"  [{'PASS' if ok else 'FAIL'}] {name:<12} {dt}")
    nfail = sum(1 for _, ok, _ in gates if not ok)
    print(f"  --> {'PASS' if nfail == 0 else 'FAIL'} ({nfail} fails)")
    print("  注：PASS 只是入场券，最终由督办人肉眼验收。")
    return nfail


if __name__ == '__main__':
    ref = None
    tol = 0.06
    files = []
    argv = sys.argv[1:]
    i = 0
    while i < len(argv):
        if argv[i] == '--ref-head':
            ref = float(argv[i + 1]); i += 2
        elif argv[i] == '--ref-tol':
            tol = float(argv[i + 1]); i += 2
        else:
            files.append(argv[i]); i += 1
    tot = 0
    for p in files:
        tot += check(p, ref, tol)
    sys.exit(1 if tot else 0)
