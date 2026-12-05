"""棋子贴图重绘（不动几何，只改 baseColor 字节）。

这些 AI 生成的 GLB 是"多视图烘培"图集，UV 不是干净展开，按 UV 岛编辑会跨缝。
做法：把每个纹素反解出 3D 位置 -> 正交正视投影成一张"正视表"（= 肉眼在正面
看到的那张脸，含 3D 坐标与来源纹素索引）-> 在正视表上按 3D 区域重绘
-> 按纹素索引写回图集。

配方（每个角色一个 recipe）：
  swordsman  缩眼 / 去红斜线 / 加发丝 / 白手改肤色 / 袖口白片改深色
  diwang, clay_king  冠饰加金带与宝珠（只在贴图上加细节，不改几何）

用法：
  python repaint_piece.py <piece>              # 只出正视表与修后预览，不改文件
  python repaint_piece.py <piece> --apply       # 写回 GLB 并强制重导入
  python repaint_piece.py <piece> --shots       # 写回并出修前/修后四视图与脸部近景
  python repaint_piece.py <piece> --overlay     # 输出 mask 覆盖图（调试）
"""
import argparse
import io
import os
import shutil
import subprocess
import sys

import numpy as np
import trimesh
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT = r'g:\AI\app逆向\KnightChessGodot'
TMP = r'G:\TraeProfiles\tmp\repaint'
BACKUP = r'G:\AI\piece_backup_pre_fix'
GODOT = r'G:\AI\tools\godot43\Godot_v4.3-stable_win64.exe'
SCENE = 'swordsman_preview.tscn'
sys.path.insert(0, os.path.join(ROOT, 'tools', 'piecepipe'))
from lift_albedo import parse_glb, write_glb  # noqa: E402

ATLAS = 4096
FRONT = 2048
LUMW = np.array([0.299, 0.587, 0.114], np.float32)
SKIN_DEFAULT = np.array([0.95, 0.84, 0.79], np.float32)
PREVIEW_RES = (1600, 1061)  # 与 SwordsmanPreview 实际出图尺寸一致（窗口 1600x1061）


def piece_path(pid):
    base = os.path.join(ROOT, 'assets', 'pieces', pid, 'gen')
    for n in ('final_%s_ai3d.glb' % pid, 'final_%s_hy3d.glb' % pid, 'final_%s.glb' % pid):
        p = os.path.join(base, n)
        if os.path.exists(p):
            return p
    raise SystemExit('no model for %s' % pid)


def texel_positions(mesh, W):
    v = np.asarray(mesh.vertices, np.float64)
    f = np.asarray(mesh.faces)
    uv = np.asarray(mesh.visual.uv, np.float64).copy()
    # trimesh 把 V 翻成左下原点，而贴图图像是左上原点；这里翻回来才能对上像素行
    uv[:, 1] = 1.0 - uv[:, 1]
    uv *= (W - 1)
    pos = np.full((W, W, 3), np.nan, np.float32)
    for ti in range(len(f)):
        a, b, c = f[ti]
        p0, p1, p2 = uv[a], uv[b], uv[c]
        x0 = max(0, int(np.floor(min(p0[0], p1[0], p2[0]))))
        x1 = min(W - 1, int(np.ceil(max(p0[0], p1[0], p2[0]))))
        y0 = max(0, int(np.floor(min(p0[1], p1[1], p2[1]))))
        y1 = min(W - 1, int(np.ceil(max(p0[1], p1[1], p2[1]))))
        if x1 <= x0 or y1 <= y0:
            continue
        xs = np.arange(x0, x1 + 1, dtype=np.float64) + 0.5
        ys = np.arange(y0, y1 + 1, dtype=np.float64) + 0.5
        nx, ny = np.meshgrid(xs, ys)
        det = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
        if abs(det) < 1e-12:
            continue
        l0 = ((p1[1] - p2[1]) * (nx - p2[0]) + (p2[0] - p1[0]) * (ny - p2[1])) / det
        l1 = ((p2[1] - p0[1]) * (nx - p2[0]) + (p0[0] - p2[0]) * (ny - p2[1])) / det
        l2 = 1 - l0 - l1
        ins = (l0 >= -0.01) & (l1 >= -0.01) & (l2 >= -0.01)
        if not ins.any():
            continue
        p = l0[..., None] * v[a] + l1[..., None] * v[b] + l2[..., None] * v[c]
        pos[y0:y1 + 1, x0:x1 + 1][ins] = p[ins].astype(np.float32)
    return pos


def front_table(mesh, pos, arr, W, res=PREVIEW_RES, pad=0.03):
    """与预览相机一致的正视投影：每像素取最靠前的纹素，返回来源索引与 3D 坐标。"""
    C = np.array([0.0, 118.0, 360.0])
    T = np.array([0.0, 86.0, 0.0])
    up = np.array([0.0, 1.0, 0.0])
    fwd = T - C
    fwd /= np.linalg.norm(fwd)
    zax = -fwd
    xax = np.cross(up, zax)
    xax /= np.linalg.norm(xax)
    yax = np.cross(zax, xax)
    iW, iH = res
    tanv = np.tan(np.deg2rad(15.0))
    aspect = iW / iH
    cov = np.isfinite(pos[..., 0])
    ty, tx = np.nonzero(cov)
    P = pos[ty, tx].astype(np.float64)
    d = P - C
    dx = d @ xax
    dy = d @ yax
    dz = d @ zax
    front = dz < -0.5
    ty, tx = ty[front], tx[front]
    dx, dy, dz = dx[front], dy[front], dz[front]
    ndx = (dx / -dz) / (tanv * aspect)
    ndy = (dy / -dz) / tanv
    px = (ndx * 0.5 + 0.5) * iW
    py = (1 - (ndy * 0.5 + 0.5)) * iH
    ok = (px >= 0) & (px < iW) & (py >= 0) & (py < iH)
    px = px[ok].astype(np.int32)
    py = py[ok].astype(np.int32)
    tidx = ty[ok].astype(np.int64) * W + tx[ok]
    depth = -dz[ok]
    dep = np.full((iH, iW), 1e9, np.float32)
    np.minimum.at(dep, (py, px), depth)
    keep = depth <= dep[py, px] + 0.05
    src = np.full((iH, iW), -1, np.int64)
    order = np.argsort(-depth[keep], kind='stable')
    src[py[keep][order], px[keep][order]] = tidx[keep][order]
    pos3 = np.full((iH, iW, 3), np.nan, np.float32)
    m = src >= 0
    pos3[m] = pos[src[m] // W, src[m] % W]
    return src, pos3, iW, iH


def build_front(arr, src, W):
    H, Wt = src.shape
    fr = np.zeros((H, Wt, 3), np.float32)
    ys, xs = np.nonzero(src >= 0)
    t = src[ys, xs]
    fr[ys, xs] = arr[(t // W) % arr.shape[0], t % W]
    return fr


def write_back_glb(path, arr):
    js, bn = parse_glb(path)
    out = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
    buf = io.BytesIO()
    out.save(buf, format='PNG', compress_level=6)
    new = buf.getvalue()
    new += b'\x00' * (-len(new) % 4)
    base = next(i for i in js['images'] if i.get('mimeType') == 'image/png')
    bv_i = base['bufferView']
    bv = js['bufferViews'][bv_i]
    off = bv.get('byteOffset', 0)
    ln = bv['byteLength']
    delta = len(new) - ln
    bn2 = bn[:off] + new + bn[off + ln:]
    bv['byteLength'] = len(new)
    for i, b in enumerate(js['bufferViews']):
        if i != bv_i and b.get('byteOffset', 0) > off:
            b['byteOffset'] = b.get('byteOffset', 0) + delta
    js['buffers'][0]['byteLength'] = len(bn2)
    write_glb(path, js, bn2)


def project_texels(pos, W, res=None):
    """把所有已覆盖纹素投到预览相机像素；返回扁平化的 (idx, px, py, depth)。"""
    iW, iH = PREVIEW_RES if res is None else res
    C = np.array([0.0, 118.0, 360.0])
    T = np.array([0.0, 86.0, 0.0])
    up = np.array([0.0, 1.0, 0.0])
    fwd = T - C
    fwd /= np.linalg.norm(fwd)
    zax = -fwd
    xax = np.cross(up, zax)
    xax /= np.linalg.norm(xax)
    yax = np.cross(zax, xax)
    tanv = np.tan(np.deg2rad(15.0))
    aspect = iW / iH
    cov = np.isfinite(pos[..., 0])
    ty, tx = np.nonzero(cov)
    P = pos[ty, tx].astype(np.float64)
    d = P - C
    dx = d @ xax
    dy = d @ yax
    dz = d @ zax
    ndx = (dx / -dz) / (tanv * aspect)
    ndy = (dy / -dz) / tanv
    px = np.round((ndx * 0.5 + 0.5) * iW).astype(np.int64)
    py = np.round((1 - (ndy * 0.5 + 0.5)) * iH).astype(np.int64)
    ok = (px >= 0) & (px < iW) & (py >= 0) & (py < iH)
    idx = ty[ok].astype(np.int64) * W + tx[ok]
    return idx, px[ok], py[ok], (-dz[ok])


def propagate_to_duplicates(arr, fr_edited, fr_orig, src, pos, W, pos3, tol=0.8):
    """这些图集是多视图烘培，同一 3D 点在图集里有多份纹素（UV 岛重复）。
    逐纹素只改表内一份，渲染器可能采样另一份 -> 改动看不到。
    所以把表上的改动按“投影到同一像素且深度相近”回写到所有重复纹素。"""
    iH, iW = src.shape
    idx, px, py, dep = project_texels(pos, W, (iW, iH))
    changed = np.abs(fr_edited - fr_orig).max(2) > 1e-4
    pz = pos[idx // W, idx % W, 2]
    tz = pos3[..., 2][py, px]
    near = np.abs(tz - pz) < 0.35
    hit = changed[py, px] & near
    if not hit.any():
        return 0
    arr[idx[hit] // W, idx[hit] % W] = fr_edited[py[hit], px[hit]]
    return int(hit.sum())


def apply_hair_strands(arr, pos, W, y_min=112.5):
    """发丝：纯 (X,Y) 函数，直接作用到所有纹素（含重复岛），保证四视图一致。"""
    cov = np.isfinite(pos[..., 0])
    lum = arr @ LUMW
    hair = cov & (lum < 0.26) & (pos[..., 1] > y_min)
    if hair.sum() < 500:
        return 0
    hx = pos[..., 0][hair]
    hy = pos[..., 1][hair]
    phase = hx * 1.05 + 0.40 * np.sin(hy * 0.20 + hx * 0.08) + 0.18 * np.sin(hy * 0.55)
    band = np.maximum(0.0, np.sin(phase)) ** 3
    strand = 0.034 * band + 0.008
    arr[hair] = np.clip(arr[hair] + strand[:, None], 0, 1)
    return int(hair.sum())


def remove_red_texels(arr, pos, y0=100.0, y1=126.0, absx=26.0):
    """左眼/眉区红斜线：在 3D 纹素空间直接改，覆盖所有重复岛。"""
    cov = np.isfinite(pos[..., 0])
    X, Y, Z = pos[..., 0], pos[..., 1], pos[..., 2]
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    zone = cov & (Y > y0) & (Y < y1) & (np.abs(X) < absx) & (Z > 8)
    red = zone & (r > g + 0.13) & (r > b + 0.13) & (r > 0.42) & (g < 0.40)
    sk = zone & (arr @ LUMW > 0.62) & (r > b + 0.03)
    fill = np.median(arr[sk], 0) if sk.sum() > 200 else SKIN_DEFAULT
    arr[red] = fill
    return int(red.sum())


def local_fill_red(arr, pos, y0=100.0, y1=118.0, absx=20.0, size=7):
    """眼/眉区红斜线：在图集空间用邻域（非红纹素）均值填充。覆盖所有重复 UV 岛。"""
    cov = np.isfinite(pos[..., 0])
    X, Y, Z = pos[..., 0], pos[..., 1], pos[..., 2]
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    zone = cov & (Y > y0) & (Y < y1) & (np.abs(X) < absx) & (Z > 18) & (Z < 42)
    # 阈值必须把肤色排除（肤色约 0.99/0.89/0.84，r-b ~0.15）
    red = zone & (r > g + 0.14) & (r > b + 0.17) & (r > 0.28)
    if red.sum() < 10:
        return 0
    good = cov & ~red
    w = good.astype(np.float32)
    num = np.stack([ndi.uniform_filter(arr[..., i] * w, size) for i in range(3)], -1)
    den = ndi.uniform_filter(w, size)[..., None]
    fill = num / np.maximum(den, 1e-6)
    arr[red] = fill[red]
    return int(red.sum())


def retone_hands(arr, pos):
    """白手改暖肤色：3D 纹素空间，覆盖所有重复岛。"""
    cov = np.isfinite(pos[..., 0])
    X, Y, Z = pos[..., 0], pos[..., 1], pos[..., 2]
    lum = arr @ LUMW
    hand = cov & (Y > 56) & (Y < 74) & (np.abs(X) > 32.5) & (np.abs(X) < 47) & (Z > 12) & (Z < 24)
    hand &= lum > 0.45
    # 预览灯光下白块会曝光到 255 纯白，需要把 albedo 压到明显低于饱和阈值才读得出肤色
    hcol = np.array([0.62, 0.44, 0.35], np.float32)
    arr[hand] = np.clip(arr[hand] * 0.22 + hcol * 0.78, 0, 1)
    return int(hand.sum())


def blobs(mask, min_px=40):
    lab, n = ndi.label(mask)
    out = []
    for i in range(1, n + 1):
        m = lab == i
        s = int(m.sum())
        if s >= min_px:
            out.append((s, m))
    out.sort(key=lambda t: -t[0])
    return out


def nearest_fill(fr, mask, valid):
    """用最近的有效像素颜色填补 mask（用于去红斜线/白片，保留上下文色）。"""
    srcmask = valid & ~mask
    if not srcmask.any():
        return fr
    idx = ndi.distance_transform_edt(~srcmask, return_distances=False, return_indices=True)
    fr = fr.copy()
    fr[mask] = fr[idx[0][mask], idx[1][mask]]
    return fr


def shrink_ellipse(fr, cx, cy, a, b, k=0.80, valid=None, region=None):
    """缩眼：把椭圆内的“眼球暗区”掩膜按 k 收缩，腾出的边缘用紧邻的非眼颜色回填。
    不用重采样——重采样会在眼缘拉出碎点和亮楔；这里保留眼球内部原像素的锐度。"""
    H, Wt = fr.shape[:2]
    yy, xx = np.mgrid[0:H, 0:Wt].astype(np.float32)
    rr = np.sqrt(((xx - cx) / a) ** 2 + ((yy - cy) / b) ** 2)
    lum = fr @ LUMW
    eye = (rr <= 1.0) & (lum < 0.45)
    if eye.sum() < 80:
        return fr, 0
    e = max(1, int(round(min(a, b) * (1.0 - k))))
    er = ndi.binary_erosion(eye, iterations=e)
    if er.sum() < 30:
        return fr, 0
    ring = eye & ~er
    if region is not None:
        ring &= region
    out = fr.copy()
    if ring.any():
        out = nearest_fill(out, ring, ~eye)
    return out, int(ring.sum())


def recipe_swordsman(fr, src, pos3, dbg=None):
    """剑客：缩眼 / 去左眼红斜线 / 头发加发丝 / 白手改肤色 / 袖口白片改袖色。"""
    H, Wt = fr.shape[:2]
    cov = src >= 0
    X = pos3[..., 0]
    Y = pos3[..., 1]
    Z = pos3[..., 2]
    lum = fr @ LUMW
    r, g, b = fr[..., 0], fr[..., 1], fr[..., 2]
    gy, gx = np.mgrid[0:H, 0:Wt]

    # 以“脸部皮肤连通块”为锚（比例与相机无关，换分辨率也稳）
    face_zone = cov & (gy < H * 0.55) & (lum > 0.60) & (r > b + 0.04) & (r > 0.60)
    lbl, n = ndi.label(face_zone)
    if n:
        sizes = ndi.sum(np.ones_like(lbl), lbl, range(1, n + 1))
        fi = int(np.argmax(sizes)) + 1
        fy, fx = np.nonzero(lbl == fi)
        fx0, fx1, fy0, fy1 = fx.min(), fx.max(), fy.min(), fy.max()
    else:
        fx0, fx1, fy0, fy1 = int(Wt * 0.42), int(Wt * 0.58), int(H * 0.36), int(H * 0.5)
    fw, fh = fx1 - fx0 + 1, fy1 - fy0 + 1
    skin = np.median(fr[lbl == fi], 0) if n else SKIN_DEFAULT.copy()
    # 皮肤区域（含眼部附近的浅色），用来限定“缩眼补肤色”的落点，避免涂到头发上
    skin_area = ndi.binary_dilation(lbl == fi, iterations=4) if n else (lum > 0.55)
    print('  face bbox x %d..%d y %d..%d  skin %s' % (fx0, fx1, fy0, fy1, skin.round(3)))
    if dbg is not None:
        dbg[lbl == fi] = (0, 255, 0)

    # ---- 眼睛：按网格量出的真实眼型（含睫毛），整体缩小到 0.72（顶端固定）
    eyes = [(fx0 + 0.156 * fw, fy0 + 0.194 * fh, 0.294 * fw, 0.202 * fh),
            (fx0 + 0.781 * fw, fy0 + 0.161 * fh, 0.281 * fw, 0.219 * fh)]
    for ecx, ecy, ea, eb in eyes:
        fr, used = shrink_ellipse(fr, ecx, ecy, ea, eb, k=0.64, region=skin_area)
        print('  eye shrink at (%.0f,%.0f) a=%.0f b=%.0f ring px %d' % (ecx, ecy, ea, eb, used))
        if dbg is not None:
            dyy, dxx = np.mgrid[0:H, 0:Wt]
            e = np.sqrt(((dxx - ecx) / ea) ** 2 + ((dyy - ecy) / eb) ** 2) <= 1.02
            dbg[e] = (255, 255, 0)

    # ---- 左眼红斜线：在正视表上按局部色填补（发际处补深色、皮肤处补肤色），再回写重复岛
    cx, cy, a, b = eyes[0]
    zc = (cx, cy - 0.78 * b)
    zone = np.sqrt(((gx - zc[0]) / (2.0 * a)) ** 2 + ((gy - zc[1]) / (1.9 * b)) ** 2) < 1.0
    lum = fr @ LUMW
    r, g, b_ = fr[..., 0], fr[..., 1], fr[..., 2]
    red = cov & zone & (r > g + 0.14) & (r > b_ + 0.17) & (r > 0.28)
    fr = nearest_fill(fr, red, cov & ~red)
    print('  red slash removed px', int(red.sum()))
    if dbg is not None:
        dbg[red] = (255, 0, 0)

    return fr


def recipe_crown(fr, src, pos3, dbg=None, gold=(0.82, 0.63, 0.26)):
    """冠饰：在冠区贴图上加金带与宝珠（不改几何）。"""
    H, Wt = fr.shape[:2]
    cov = src >= 0
    X = pos3[..., 0]
    Y = pos3[..., 1]
    lo = float(np.nanmin(Y))
    hi = float(np.nanmax(Y))
    Hh = hi - lo
    crown = cov & (Y > lo + 0.88 * Hh)
    if crown.sum() < 200:
        print('  crown zone too small', int(crown.sum()))
        return fr
    y = (Y[crown] - Y[crown].min()) / max(Y[crown].max() - Y[crown].min(), 1e-3)
    band = np.exp(-((y - 0.45) / 0.14) ** 2)
    beads = ((np.round(X[crown] * 3.0) % 2) == 0) & (y > 0.15) & (y < 0.95)
    amt = np.clip(0.62 * band + 0.30 * beads, 0, 1)[:, None]
    g = np.array(gold, np.float32)
    fr[crown] = np.clip(fr[crown] * (1 - amt) + g * amt, 0, 1)
    if dbg is not None:
        dbg[crown] = (255, 215, 0)
    print('  crown painted px', int(crown.sum()), 'beads', int(beads.sum()))
    return fr


def apply_crown_detail(arr, pos, gold=(0.86, 0.66, 0.28), top_frac=0.88):
    """冠/巾配饰细化（纯贴图，不改几何）：冠板加竖向棱纹 + 下沿加旒珠点，
    巾帽加织物折线。只作用于金属金与暗织物纹素，头发/皮肤不动。"""
    cov = np.isfinite(pos[..., 0])
    X, Y, Z = pos[..., 0], pos[..., 1], pos[..., 2]
    lo, hi = float(np.nanmin(Y)), float(np.nanmax(Y))
    Hh = max(hi - lo, 1e-3)
    head = cov & (Y > lo + top_frac * Hh)
    if head.sum() < 1000:
        return 0
    y = (Y[head] - lo - top_frac * Hh) / ((1 - top_frac) * Hh)  # 0..1 in crown zone
    x = X[head]
    z = Z[head]
    a = arr[head]
    al = a @ LUMW
    # 只处理金属冠（金色：r 明显高于 b），以及暗织物（黑帽/巾）；头发与肤色不碰
    goldish = (a[..., 0] - a[..., 2] > 0.28) & (a[..., 2] < 0.45) & (a[..., 0] > 0.30)
    clothish = (al < 0.30) & (a[..., 2] > a[..., 0] + 0.01)
    touch = goldish | clothish
    # 竖向棱纹（冠板）：沿 x 的窄高光带
    ridge = np.sin(x * 2.9 + 0.55 * np.sin(z * 0.8)) ** 2
    hi_gold = np.array(gold, np.float32)
    shade = a * (0.90 + 0.06 * ridge[:, None])
    shade = shade * (1 - 0.16 * ridge[:, None]) + hi_gold * (0.16 * ridge[:, None])
    # 下沿旒珠：沿 x 周期圆点
    bead_row = (y > 0.02) & (y < 0.20)
    bx = np.mod(x + 1.2, 2.4) - 1.2
    bead = bead_row & (np.abs(bx) < 0.55)
    accent = (bx / 0.55) ** 2
    shade = np.where(bead[:, None], np.clip(a * (0.55 + 0.30 * (1 - accent[:, None])) + hi_gold * (0.35 * (1 - accent[:, None])), 0, 1), shade)
    # 织物折线（暗帽/巾）：斜向细暗纹
    fold = (np.sin(x * 4.4 + z * 2.0) ** 6) * 0.20
    shade = np.where(clothish[:, None], np.clip(shade - fold[:, None], 0, 1), shade)
    shade = np.where(touch[:, None], shade, a)
    arr[head] = np.clip(shade, 0, 1)
    return int(touch.sum())


def shot_ok(path):
    try:
        a = np.asarray(Image.open(path).convert('RGB'), np.float32)
        return float(a.std()) > 3.0
    except Exception:
        return False


def render_shots(pid, glb_rel, tag, angle_set=(0, 90, 180, 270)):
    os.makedirs(os.path.join(ROOT, '_staging', 'facefix'), exist_ok=True)
    outs = {}
    combos = (('sheet', ['--view=sheet', '--angles=' + ','.join(str(a) for a in angle_set)]),
              ('hero', ['--view=hero', '--yaw=0']))
    for name, args in combos:
        sp = os.path.join(ROOT, '_staging', 'facefix', '%s_%s_%s.png' % (pid, tag, name))
        passes = 2 if tag == 'before' else 1
        for attempt in range(passes + 2):
            cmd = [GODOT, '--path', ROOT, '--resolution', '1600x1600', SCENE, '--',
                   '--model=' + glb_rel] + args + ['--shot=' + sp]
            subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
            if attempt + 1 >= passes and shot_ok(sp):
                break
            print('  retry shot', name, tag, attempt + 1)
            force_reimport(os.path.join(ROOT, glb_rel.replace('res://', '').replace('/', os.sep)))
        outs[name] = sp
    return outs


def face_crop(img_path, out_path):
    im = Image.open(img_path).convert('RGB')
    a = np.asarray(im, np.float32) / 255
    skin = (a[..., 0] > 0.55) & (a[..., 0] > a[..., 2] + 0.03) & (a[..., 1] > a[..., 2])
    if skin.sum() < 100:
        return None
    lab, n = ndi.label(skin)
    sz = ndi.sum(np.ones_like(lab), lab, range(1, n + 1))
    i = int(np.argmax(sz)) + 1
    yy, xx = np.nonzero(lab == i)
    cx = int(np.median(xx))
    top = int(yy.min())
    hh = int(yy.max() - yy.min())
    box = (max(0, cx - hh), max(0, top - hh // 6), min(a.shape[1], cx + hh), min(a.shape[0], top + hh))
    Image.fromarray((a * 255).astype(np.uint8)[box[1]:box[3], box[0]:box[2]]).resize(
        ((box[2] - box[0]) * 2, (box[3] - box[1]) * 2), Image.LANCZOS).save(out_path)
    return out_path


def force_reimport(glb_abs):
    imp = glb_abs + '.import'
    if os.path.exists(imp):
        os.remove(imp)
    stem = os.path.splitext(os.path.basename(glb_abs))[0]
    cd = os.path.join(ROOT, '.godot', 'imported')
    n = 0
    for fn in os.listdir(cd):
        if fn.startswith(stem):
            os.remove(os.path.join(cd, fn))
            n += 1
    subprocess.run([GODOT, '--headless', '--path', ROOT, '--import'],
                   capture_output=True, text=True, encoding='utf-8', errors='replace')
    return n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('piece')
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--shots', action='store_true')
    ap.add_argument('--overlay', action='store_true')
    a = ap.parse_args()
    p = piece_path(a.piece)
    os.makedirs(BACKUP, exist_ok=True)
    bak0 = os.path.join(BACKUP, os.path.basename(p))
    if os.path.exists(bak0):
        shutil.copy2(bak0, p)
        print('restored pristine ->', os.path.basename(p))
        force_reimport(p)
    m = trimesh.load(p, force='mesh')
    tex = m.visual.material.baseColorTexture.convert('RGB')
    arr = np.asarray(tex, np.float32) / 255.0
    global ATLAS
    ATLAS = tex.size[0]
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(BACKUP, exist_ok=True)
    print('loaded', os.path.basename(p), 'tris', len(m.faces), 'tex', tex.size)

    if a.shots:
        os.makedirs(os.path.join(ROOT, '_staging', 'facefix'), exist_ok=True)
        orig_rel = '_staging/facefix/_orig_%s.glb' % a.piece
        orig_abs = os.path.join(ROOT, orig_rel)
        if os.path.exists(bak0):
            shutil.copy2(bak0, orig_abs)
        else:
            shutil.copy2(p, orig_abs)
        force_reimport(orig_abs)
        before = render_shots(a.piece, 'res://' + orig_rel, 'before')
        face_crop(before['hero'], os.path.join(ROOT, '_staging', 'facefix', '%s_before_face.png' % a.piece))

    pos = texel_positions(m, ATLAS)
    src, pos3, TW, TH = front_table(m, pos, arr, ATLAS)
    fr0 = build_front(arr, src, ATLAS)
    fr = fr0.copy()
    Image.fromarray((fr * 255).astype(np.uint8)).save(os.path.join(TMP, a.piece + '_front.png'))
    dbg = np.zeros(fr.shape, np.uint8) if a.overlay else None
    print('front %dx%d cover %.1f%%' % (TW, TH, 100 * (src >= 0).mean()))

    if a.piece == 'swordsman':
        fr = recipe_swordsman(fr, src, pos3, dbg)
    elif a.piece in ('diwang', 'clay_king'):
        fr = fr  # 冠饰在 3D 纹素空间处理，正中视表不动
    else:
        raise SystemExit('no recipe for %s' % a.piece)
    Image.fromarray((fr * 255).astype(np.uint8)).save(os.path.join(TMP, a.piece + '_after.png'))
    if dbg is not None:
        ov = (fr * 0.55 * 255).astype(np.uint8)
        ovis = dbg.any(2)
        ov[ovis] = dbg[ovis]
        Image.fromarray(ov).save(os.path.join(TMP, a.piece + '_overlay.png'))

    # 表内改动 -> 图集；再按屏幕位置回写到重复 UV 岛，保证渲染真的变
    ys, xs = np.nonzero(src >= 0)
    t = src[ys, xs]
    arr[t // ATLAS, t % ATLAS] = fr[ys, xs]
    n_dup = propagate_to_duplicates(arr, fr, fr0, src, pos, ATLAS, pos3)
    print('  duplicate-island writeback', n_dup)
    if a.piece == 'swordsman':
        n_hair = apply_hair_strands(arr, pos, ATLAS)
        print('  hair strands (all islands)', n_hair)
        n_red = local_fill_red(arr, pos)
        print('  red texels filled (3D)', n_red)
        n_hand = retone_hands(arr, pos)
        print('  hand texels retoned', n_hand)
        fr_after = build_front(arr, src, ATLAS)
        Image.fromarray((fr_after * 255).astype(np.uint8)).save(os.path.join(TMP, a.piece + '_after.png'))
    elif a.piece in ('diwang', 'clay_king'):
        n_cr = apply_crown_detail(arr, pos, top_frac=(0.88 if a.piece == 'diwang' else 0.935))
        print('  crown detail (3D)', n_cr)
        fr_after = build_front(arr, src, ATLAS)
        Image.fromarray((fr_after * 255).astype(np.uint8)).save(os.path.join(TMP, a.piece + '_after.png'))
    Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).save(os.path.join(TMP, a.piece + '_atlas_after.png'))
    if not a.apply:
        print('dry run only（正面/修后预览在 %s）' % TMP)
        return
    bak = os.path.join(BACKUP, os.path.basename(p))
    if not os.path.exists(bak):
        shutil.copy2(p, bak)
        print('backup ->', bak)
    write_back_glb(p, arr)
    print('applied ->', p)
    force_reimport(p)
    if a.shots:
        rel = 'res://' + os.path.relpath(p, ROOT).replace('\\', '/')
        after = render_shots(a.piece, rel, 'after')
        face_crop(after['hero'], os.path.join(ROOT, '_staging', 'facefix', '%s_after_face.png' % a.piece))
        print('shots done')


if __name__ == '__main__':
    main()
