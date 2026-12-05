"""统一脸部修整（全角色同一套参数，禁止单角色手改）。

做两件事：
  1) 几何：把前脸区域沿 +Z 轻压平（0.58 倍），削掉鼻梁/面罩造成的深阴影。
  2) 贴图：按固定比例在 albedo 上重绘眼睛和嘴（尺寸以脸宽为基准）：
       眼宽 22% 脸宽、双眼中心距 30% 脸宽、嘴宽 18% 脸宽。
     绘制走"逐面元在 UV 空间栅格化"，不依赖 UV 岛是否连续，也不做整体投影。

前提：模型正面朝 +Z（与 Arena 相机一致）。albedo 行号 = (1-v)*H。

用法：
  python face_fix.py --id swordsman
  python face_fix.py --glb <path> [--out <path>]
"""
import argparse, json, os, sys

import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot'
PIECES = os.path.join(ROOT, 'assets', 'pieces')

EYE_W = 0.22        # 眼宽 / 脸宽
EYE_GAP = 0.30      # 双眼中心距 / 脸宽
MOUTH_W = 0.18      # 嘴宽 / 脸宽
FLATTEN = 0.58      # 前脸 Z 压缩比
FACE_W_FRAC = 0.54  # 脸宽 / 头宽（头宽按头部最大水平跨度，实测剑客 0.54）
FACE_H_FRAC = 0.20  # 脸高 / 身高（鼻尖到下巴约 0.20h）


def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / max(e1 - e0, 1e-9), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def face_metrics(v, n):
    y = v[:, 1]
    hi, lo = float(y.max()), float(y.min())
    h = hi - lo
    head = y > hi - 0.48 * h
    head_w = float(np.ptp(v[head, 0])) if head.any() else float(np.ptp(v[:, 0]))
    # 鼻尖：头部中轴、最靠前
    band = head & (np.abs(v[:, 0]) < 0.18 * head_w)
    idx = np.where(band)[0]
    zmax = float(v[idx, 2].max())
    front = idx[v[idx, 2] > zmax - 0.04 * h]
    y_face = float(np.median(v[front, 1]))
    fw = FACE_W_FRAC * head_w
    fh = FACE_H_FRAC * h
    return dict(hi=hi, lo=lo, h=h, head_w=head_w, y_face=y_face, z_face=zmax,
                fw=fw, fh=fh, head=head)


def flatten_face(m, fm):
    v = np.asarray(m.vertices, np.float64).copy()
    n = np.asarray(m.vertex_normals, np.float64)
    dx = v[:, 0] / (0.52 * fm['fw'])
    dy = (v[:, 1] - fm['y_face']) / (0.60 * fm['fh'])
    r = np.sqrt(dx * dx + dy * dy)
    w = (1.0 - _smoothstep(0.70, 1.15, r)) * (np.asarray(n)[:, 2] > 0.15)
    zm = float(np.median(v[w > 0.5, 2])) if np.any(w > 0.5) else fm['z_face']
    v[:, 2] = np.where(w > 0, zm + (v[:, 2] - zm) * (1.0 - (1.0 - FLATTEN) * w), v[:, 2])
    m.vertices = v
    m.vertex_normals
    return m


def sample_skin(tex, uv, sel):
    arr = np.asarray(tex.convert('RGB'), np.float64) / 255.0
    H, W = arr.shape[:2]
    px = np.clip((uv[sel, 0] * (W - 1)).round().astype(int), 0, W - 1)
    py = np.clip(((1 - uv[sel, 1]) * (H - 1)).round().astype(int), 0, H - 1)
    rgb = arr[py, px]
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    keep = rgb[lum > np.percentile(lum, 85)]
    if len(keep) < 20:
        keep = rgb
    c = np.median(keep, axis=0)
    if c.mean() < 0.45:  # 选到头发：退回浅肤色，避免把脸涂黑
        c = np.array([0.94, 0.92, 0.90])
    return c


def make_visibility(verts, faces, fn, fm, res=320):
    """从 +Z 方向做深度缓冲，返回 visible(points)->bool。只认真正露在最前的面。"""
    y = verts[:, 1]
    x0, x1 = -0.62 * fm['head_w'], 0.62 * fm['head_w']
    y0 = fm['y_face'] - 0.38 * fm['h']
    y1 = float(y.max())
    sx = (res - 1) / max(x1 - x0, 1e-6)
    sy = (res - 1) / max(y1 - y0, 1e-6)
    zb = np.full((res, res), -1e9, np.float64)

    def to_px(p):
        return (p[..., 0] - x0) * sx, (p[..., 1] - y0) * sy

    for fi, tri in enumerate(faces):
        cx, cy = to_px(verts[tri].mean(0))
        if not (0 <= cx < res and 0 <= cy < res):
            continue
        if fn[fi, 2] <= 0.05:
            continue
        p = verts[tri]
        nz = np.cross(p[1] - p[0], p[2] - p[0])[2]
        if nz <= 0:
            continue
        px, py = to_px(p)
        ix0, ix1 = int(max(0, np.floor(px.min()))), int(min(res - 1, np.ceil(px.max())))
        iy0, iy1 = int(max(0, np.floor(py.min()))), int(min(res - 1, np.ceil(py.max())))
        if ix1 < ix0 or iy1 < iy0:
            continue
        den = (py[1] - py[2]) * (px[0] - px[2]) + (px[2] - px[1]) * (py[0] - py[2])
        if abs(den) < 1e-9:
            continue
        yy, xx = np.mgrid[iy0:iy1 + 1, ix0:ix1 + 1]
        l0 = ((py[1] - py[2]) * (xx - px[2]) + (px[2] - px[1]) * (yy - py[2])) / den
        l1 = ((py[2] - py[0]) * (xx - px[2]) + (px[0] - px[2]) * (yy - py[2])) / den
        l2 = 1 - l0 - l1
        ins = (l0 >= -0.002) & (l1 >= -0.002) & (l2 >= -0.002)
        if not ins.any():
            continue
        z = l0 * p[0, 2] + l1 * p[1, 2] + l2 * p[2, 2]
        sub = zb[iy0:iy1 + 1, ix0:ix1 + 1]
        sub[ins] = np.maximum(sub[ins], z[ins])

    def visible(pts):
        px, py = to_px(pts)
        ix = np.clip(px.round().astype(int), 0, res - 1)
        iy = np.clip(py.round().astype(int), 0, res - 1)
        return pts[:, 2] >= zb[iy, ix] - 0.020 * fm['h']

    return visible


def paint_face(tex, uv, faces, verts, fm, skin, visible):
    """逐三角面在 UV 空间栅格化，写回 albedo（含眼/嘴）。"""
    arr = np.asarray(tex.convert('RGB'), np.float64).copy() / 255.0
    H, W = arr.shape[:2]
    fw, fh, yf = fm['fw'], fm['fh'], fm['y_face']
    eye_y = 0.050 * fm['h']
    mouth_y = -0.075 * fm['h']
    eye_rx = EYE_W * fw * 0.5
    eye_ry = 0.85 * eye_rx
    eye_cx = EYE_GAP * fw * 0.5
    mouth_rx = MOUTH_W * fw * 0.5

    ctr = verts[faces].mean(axis=1)
    fx_all = ctr[:, 0] / fw
    fy_all = ctr[:, 1] - yf
    dxc = ctr[:, 0] / (0.62 * fw)
    dyc = fy_all / (0.72 * fh)
    nz = np.asarray(trimesh.Trimesh(vertices=verts, faces=faces).face_normals)[:, 2]
    # 原贴图颜色：暗面（头发/刘海）不涂；旧眼睛/旧嘴在重绘区内的允许覆盖
    arr0 = np.asarray(tex.convert('RGB'), np.float64) / 255.0
    H0, W0 = arr0.shape[:2]
    uv_tri = uv[faces]
    cu = np.clip((uv_tri[:, :, 0].mean(1) * (W0 - 1)).astype(int), 0, W0 - 1)
    cv = np.clip(((1 - uv_tri[:, :, 1].mean(1)) * (H0 - 1)).astype(int), 0, H0 - 1)
    lum0 = arr0[cv, cu].mean(1)
    feature = np.zeros(len(ctr), bool)
    for sgn in (-1.0, 1.0):
        e = ((fx_all - sgn * eye_cx) / (1.6 * eye_rx)) ** 2 + ((fy_all - eye_y) / (1.6 * eye_ry)) ** 2
        feature |= e < 1.0
    feature |= (np.abs(fx_all) < 1.35 * mouth_rx) & (np.abs(fy_all - mouth_y) < 0.045 * fm['h'])
    vis = visible(ctr)
    sel = ((dxc * dxc + dyc * dyc < 1.0) & (nz > 0.10) & vis
           & ((lum0 > 0.45) | feature))
    faces = faces[sel]
    if not len(faces):
        return tex

    for tri in faces:
        p3 = verts[tri]
        tuv = uv[tri]
        xs = tuv[:, 0] * (W - 1)
        ys = (1.0 - tuv[:, 1]) * (H - 1)
        x0, x1 = int(np.floor(xs.min())), int(np.ceil(xs.max()))
        y0, y1 = int(np.floor(ys.min())), int(np.ceil(ys.max()))
        x0, x1 = max(x0, 0), min(x1, W - 1)
        y0, y1 = max(y0, 0), min(y1, H - 1)
        if x1 < x0 or y1 < y0:
            continue
        den = ((ys[1] - ys[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (ys[0] - ys[2]))
        if abs(den) < 1e-9:
            continue
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]
        l0 = ((ys[1] - ys[2]) * (xx - xs[2]) + (xs[2] - xs[1]) * (yy - ys[2])) / den
        l1 = ((ys[2] - ys[0]) * (xx - xs[2]) + (xs[0] - xs[2]) * (yy - ys[2])) / den
        l2 = 1.0 - l0 - l1
        inside = (l0 >= -0.002) & (l1 >= -0.002) & (l2 >= -0.002)
        if not inside.any():
            continue
        # 面内 3D 坐标 -> 脸坐标
        px3 = l0 * p3[0, 0] + l1 * p3[1, 0] + l2 * p3[2, 0]
        py3 = l0 * p3[0, 1] + l1 * p3[1, 1] + l2 * p3[2, 1]
        fx = px3 / fw
        fy = py3 - yf
        # 脸外缘柔化
        edge = np.sqrt((px3 / (0.52 * fw)) ** 2 + (fy / (0.62 * fh)) ** 2)
        alpha = 1.0 - _smoothstep(0.82, 1.02, edge)
        col = np.broadcast_to(skin, fx.shape + (3,)).copy()

        # 眼睛（左右）
        for sgn in (-1.0, 1.0):
            ex = fx - sgn * eye_cx
            ey = fy - eye_y
            e = (ex / eye_rx) ** 2 + (ey / eye_ry) ** 2
            iris = 1.0 - _smoothstep(0.92, 1.06, np.sqrt(e))
            if iris.any():
                dark = np.array([0.16, 0.13, 0.12])
                col = col * (1 - iris[..., None]) + dark * iris[..., None]
                # 高光
                hx = ex + 0.34 * eye_rx
                hy = ey - 0.30 * eye_ry
                hh = (hx / (0.26 * eye_rx)) ** 2 + (hy / (0.34 * eye_ry)) ** 2
                hi = (1.0 - _smoothstep(0.85, 1.10, np.sqrt(hh)))
                col = col * (1 - hi[..., None]) + np.array([0.98, 0.97, 0.95]) * hi[..., None]
                # 上眼线
                lid = (np.abs(ey - (-0.85 * eye_ry)) < 0.10 * eye_ry) & (np.abs(ex) < 1.05 * eye_rx)
                col[lid] = np.array([0.10, 0.09, 0.09])
                # 眉
                brow = ((np.abs(ex) < 0.92 * eye_rx) & (np.abs(ey - 1.45 * eye_ry) < 0.09 * fm['h']))
                col[brow] = np.array([0.12, 0.10, 0.10])

        # 嘴（轻微笑弧）
        if np.any(np.abs(fx) < mouth_rx * 1.1):
            my = fy - mouth_y - 0.010 * fh * (np.cos(np.pi * fx / max(mouth_rx, 1e-6)) - 1.0)
            mm = (np.abs(my) < 0.010 * fh) & (np.abs(fx) < mouth_rx)
            col[mm] = np.array([0.42, 0.28, 0.26])

        sub = arr[yy[inside], xx[inside]]
        a = alpha[inside][:, None]
        arr[yy[inside], xx[inside]] = sub * (1 - a) + col[inside] * a
    return Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8))


def run(glb, out=None):
    m = trimesh.load(glb, force='mesh')
    v = np.asarray(m.vertices, np.float64)
    n = np.asarray(m.vertex_normals, np.float64)
    uv = np.asarray(m.visual.uv, np.float64)
    tex = m.visual.material.baseColorTexture.convert('RGB')
    fm = face_metrics(v, n)
    # 采样脸部顶点（正前、脸框内）取肤色
    sel = (v[:, 1] > fm['y_face'] - 0.35 * fm['fh']) & (v[:, 1] < fm['y_face'] + 0.45 * fm['fh']) \
        & (np.abs(v[:, 0]) < 0.55 * fm['fw']) & (n[:, 2] > 0.30)
    skin = sample_skin(tex, uv, sel) if sel.sum() > 20 else np.array([0.95, 0.93, 0.91])
    m = flatten_face(m, fm)
    v = np.asarray(m.vertices, np.float64)
    fa = np.asarray(m.faces)
    fn = np.asarray(m.face_normals)
    print('[face] 计算 +Z 可见性 ...', flush=True)
    vis = make_visibility(v, fa, fn, fm)
    tex2 = paint_face(tex, uv, fa, v, fm, skin, vis)
    m.visual.material.baseColorTexture = tex2
    out = out or glb
    m.export(out)
    png = os.path.splitext(out)[0] + '_albedo.png'
    tex2.save(png)
    print(f'[face] {os.path.basename(out)} skin={np.round(skin,2)} fw={fm["fw"]:.1f} '
          f'fh={fm["fh"]:.1f} yface={fm["y_face"]:.1f}', flush=True)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--glb')
    ap.add_argument('--out')
    a = ap.parse_args()
    glb = a.glb or os.path.join(PIECES, a.id, 'gen', f'final_{a.id}_hy3d.glb')
    if not os.path.exists(glb):
        ap.error('缺 ' + glb)
    run(glb, a.out)


if __name__ == '__main__':
    main()
