# -*- coding: utf-8 -*-
"""复验 9 项返工：材质归零金属度 + 按面 UV 重画 + 局部几何增删。

用法:
  py -3.12 tools/piecepipe/fix9.py matte            # 全部 24 件：metallic=0 / roughness=0.82
  py -3.12 tools/piecepipe/fix9.py <piece[,piece]>  # 指定件的复验修改（含材质）
备份: G:\\AI\\piece_backup_pre_fix\\round2b\\
"""
import math
import os
import shutil
import sys

import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot'
BAK = r'G:\AI\piece_backup_pre_fix\round2b'
PIECES = os.path.join(ROOT, 'assets', 'pieces')


def list_all():
    out = {}
    for d in sorted(os.listdir(PIECES)):
        g = os.path.join(PIECES, d, 'gen')
        if d.startswith('_') or not os.path.isdir(g):
            continue
        glbs = [f for f in os.listdir(g) if f.lower().endswith('.glb')]
        if glbs:
            out[d] = glbs[0]
    return out


ALL = list_all()


def path_of(pid):
    return os.path.join(PIECES, pid, 'gen', ALL[pid])


def backup(pid):
    os.makedirs(BAK, exist_ok=True)
    src = path_of(pid)
    dst = os.path.join(BAK, os.path.basename(src))
    if not os.path.exists(dst):
        shutil.copyfile(src, dst)


def load(pid):
    p = path_of(pid)
    sc = trimesh.load(p, force='scene')
    name = list(sc.geometry.keys())[0]
    mesh = sc.geometry[name]
    return sc, mesh, p


def matte(mesh, metallic=0.0, rough=0.82):
    mat = mesh.visual.material
    mat.metallicFactor = metallic
    mat.roughnessFactor = rough


def colors_of(mesh):
    img = np.asarray(mesh.visual.material.baseColorTexture.convert('RGB'))
    uv, tri = mesh.visual.uv, mesh.faces
    h, w = img.shape[:2]
    uvc = uv[tri].mean(axis=1)
    x = (np.clip(uvc[:, 0], 0, 0.999999) * w).astype(int)
    y = ((1 - np.clip(uvc[:, 1], 0, 0.999999)) * h).astype(int)
    return img[y, x].astype(np.int32)


def centers(mesh):
    return mesh.vertices[mesh.faces].mean(axis=1)


def paint(mesh, pil, ids, cols, expand=1.06):
    d = ImageDraw.Draw(pil)
    W, H = pil.size
    uv, tri = mesh.visual.uv, mesh.faces
    for k, fi in enumerate(ids):
        t = uv[tri[fi]]
        pts = np.column_stack([t[:, 0] * W, (1.0 - t[:, 1]) * H])
        c = pts.mean(axis=0)
        pts = c + (pts - c) * expand
        d.polygon([tuple(q) for q in pts],
                  fill=tuple(int(max(0, min(255, v))) for v in cols[k]))


def set_tex(mesh, pil):
    mesh.visual.material.baseColorTexture = pil
    try:
        mesh.visual.material.image = pil
    except Exception:
        pass


def srgb_to_linear(c):
    v = c / 255.0
    return v ** 2.2


def gamma_lift(pil, g):
    """整图提亮（保留纹理层次）：只抬暗部，亮部基本不动。"""
    a = np.asarray(pil.convert('RGB')).astype(np.float32) / 255.0
    a = np.clip(a, 0.0, 1.0) ** float(g)
    return Image.fromarray((a * 255.0 + 0.5).astype(np.uint8))


def add_part(sc, verts, faces, rgb, name, rough=0.9, metal=0.0, uv_point=None):
    m = trimesh.Trimesh(vertices=verts, faces=faces, process=False)
    lin = [srgb_to_linear(float(v)) for v in rgb]
    mat = trimesh.visual.material.PBRMaterial(
        name=name, baseColorFactor=[lin[0], lin[1], lin[2], 1.0],
        metallicFactor=metal, roughnessFactor=rough)
    if uv_point is not None:
        uv = np.tile(np.asarray(uv_point, dtype=float), (len(verts), 1))
        m.visual = trimesh.visual.TextureVisuals(uv=uv, material=mat)
    else:
        m.visual = trimesh.visual.TextureVisuals(material=mat)
    sc.add_geometry(m, geom_name=name)


def ellipse(cx, cy, rx, ry, cen):
    return ((cen[:, 0] - cx) / rx) ** 2 + ((cen[:, 1] - cy) / ry) ** 2 < 1.0


# ---------------------------------------------------------------- jiguan
def fix_jiguan(pid='jiguan'):
    sc, mesh, p = load(pid)
    matte(mesh)
    col, cen = colors_of(mesh), centers(mesh)
    blue = (col[:, 2] - col[:, 0] > 24) & (col[:, 2] - col[:, 1] > 4) & (col[:, 2] > 55)
    print('  blue faces', int(blue.sum()))
    mesh.update_faces(~blue)
    cen = centers(mesh)
    col = colors_of(mesh)
    # 后脑与正面面具取同一基色（正面均值），只留极轻的纵向明暗与甲片缝
    front = (cen[:, 1] > 84) & (cen[:, 2] > 0)
    base = col[front].mean(axis=0) if front.sum() else np.array([36, 27, 18])
    print('  front bronze base', base.round(0))
    ids = np.where((cen[:, 1] > 84) & (cen[:, 2] < 0))[0]
    yy, xx = cen[ids, 1], cen[ids, 0]
    t = np.clip((yy - 84) / 62.0, 0, 1)
    cols = base[None, :] * (0.64 + 0.16 * t)[:, None]
    seam = ((np.floor(yy / 11.0) % 2) * 0.14 - 0.07)[:, None]
    cols = np.clip(cols * (1.0 + seam), 0, 255)
    # 与正面同样的青铜鎏金语言：中脊 + 上下两道箍
    gold = (np.abs(xx) < 3.4) | (np.abs(yy - 90.0) < 3.2) | (np.abs(yy - 121.0) < 2.6)
    if gold.any():
        g = np.array([150.0, 108.0, 52.0])
        cols[gold] = np.clip(g[None, :] * (0.86 + 0.26 * t[gold])[:, None], 0, 255)
    pil = mesh.visual.material.baseColorTexture.convert('RGB')
    paint(mesh, pil, ids, cols)
    # 正面面具偏暗：整图抬暗部，青铜纹样层次保住
    pil = gamma_lift(pil, 0.68)
    set_tex(mesh, pil)
    print('  bronze back', len(ids))
    sc.export(p)


# ---------------------------------------------------------------- valkyrie
def fix_valkyrie(pid='clay_valkyrie'):
    sc, mesh, p = load(pid)
    matte(mesh)
    cen = centers(mesh)
    ids = np.where((cen[:, 1] > 84) & (cen[:, 2] < 0))[0]
    yy, xx = cen[ids, 1], cen[ids, 0]
    edge = 128 + 4.0 * np.sin(xx * 0.40) + 2.5 * np.sin(xx * 1.05 + 1.2)
    helm = yy >= edge
    cols = np.zeros((len(ids), 3))
    t = np.clip((yy - edge) / 26.0, 0, 1)
    # 与正面取证一致：银白盔壳 (193,188,184)、白金色后发 (191,148,99)
    steel = np.stack([216 + 12 * (1 - t), 212 + 12 * (1 - t), 208 + 14 * (1 - t)], axis=1)
    steel += (np.abs(np.sin(xx * 0.85)) < 0.20)[:, None] * 8
    strand = 0.86 + 0.26 * (0.5 + 0.5 * np.sin(xx * 1.30 + yy * 0.16))
    hair = np.stack([222 * strand, 204 * strand, 176 * strand], axis=1)
    cols[helm] = np.clip(steel[helm], 0, 255)
    cols[~helm] = np.clip(hair[~helm], 0, 255)
    near = np.abs(yy - edge) < 1.5
    cols[near] = np.array([186, 182, 176])
    pil = mesh.visual.material.baseColorTexture.convert('RGB')
    paint(mesh, pil, ids, cols)
    set_tex(mesh, pil)
    print('  helm %d hair %d' % (int(helm.sum()), int((~helm).sum())))
    sc.export(p)


# ---------------------------------------------------------------- swordsman
def fix_swordsman(pid='swordsman'):
    sc, mesh, p = load(pid)
    matte(mesh)
    v = mesh.vertices
    for (ex, ey) in [(-10.9, 107.6), (7.9, 107.4)]:
        m = (np.abs(v[:, 0] - ex) < 2.8) & (np.abs(v[:, 1] - ey) < 2.6) & (v[:, 2] > 18)
        zf = float(np.percentile(v[m][:, 2], 80)) if m.any() else 34.0
        s = trimesh.creation.icosphere(subdivisions=4, radius=1.0)
        vv = s.vertices * np.array([5.9, 4.2, 2.2]) + np.array([ex, ey, zf - 0.6])
        add_part(sc, vv, s.faces, (238, 236, 230), 'sclera', rough=0.55)
        pv = s.vertices * np.array([3.0, 3.2, 0.95]) + np.array([ex, ey, zf + 1.55])
        add_part(sc, pv, s.faces, (32, 26, 30), 'pupil', rough=0.4)
        hv = s.vertices * np.array([1.05, 1.05, 0.7]) + np.array([ex - 1.5, ey + 1.5, zf + 2.2])
        add_part(sc, hv, s.faces, (252, 252, 250), 'glint', rough=0.3)
        print('  eye (%.1f,%.1f) zf=%.1f' % (ex, ey, zf))
    sc.export(p)


# ---------------------------------------------------------------- archer
def fix_archer(pid='clay_archer'):
    sc, mesh, p = load(pid)
    matte(mesh)
    col, cen = colors_of(mesh), centers(mesh)
    box = (cen[:, 0] > 16) & (cen[:, 2] < -12) & (cen[:, 1] > 40) & (cen[:, 1] < 122)
    skin = (col[:, 0] > 95) & (col[:, 0] - col[:, 2] > 15)
    mm = mesh.copy()
    mm.merge_vertices()
    comps = trimesh.graph.connected_components(
        edges=mm.face_adjacency, nodes=np.arange(len(mesh.faces)), min_len=1)
    kill = np.zeros(len(mesh.faces), dtype=bool)
    for c in comps:
        c = np.asarray(c)
        if box[c].mean() > 0.6 and skin[c].mean() > 0.5:
            kill[c] = True
    print('  hand comps faces', int(kill.sum()))
    if kill.sum():
        q = cen[kill]
        print('  bbox x[%.1f,%.1f] y[%.1f,%.1f] z[%.1f,%.1f]'
              % (q[:, 0].min(), q[:, 0].max(), q[:, 1].min(), q[:, 1].max(),
                 q[:, 2].min(), q[:, 2].max()))
    mesh.update_faces(~kill)
    # 侧视那块浅色面是角色头部（带蓝色刺青），不是兜帽内衬，不能平涂；
    # 这里只删漂浮手掌，其余保持原样。
    sc.export(p)


# ---------------------------------------------------------------- dragoon
def fix_dragoon(pid='clay_dragoon'):
    sc, mesh, p = load(pid)
    matte(mesh)
    v = mesh.vertices
    near = (np.abs(v[:, 0]) < 8) & (v[:, 1] > 22) & (v[:, 1] < 40) & (v[:, 2] < -35)
    zout = v[near][:, 2].min() if near.any() else -56.0
    col, cen = colors_of(mesh), centers(mesh)
    cape = (cen[:, 2] < -40) & (cen[:, 1] > 18) & (cen[:, 1] < 52) & \
           (np.abs(cen[:, 0]) < 16) & (col[:, 0] - col[:, 2] > 30)
    rgb = col[cape].mean(axis=0) if cape.sum() else np.array([150, 30, 32])
    uvs = mesh.visual.uv[mesh.faces[cape]].mean(axis=(0, 1)) if cape.sum() else np.array([0.5, 0.5])
    # 用洞口周围披风面的平均法线摆补片，光照与周围完全一致
    ring = (np.abs(cen[:, 0]) < 16) & (cen[:, 1] > 18) & (cen[:, 1] < 46) & \
           (cen[:, 2] < -45) & (col[:, 0] - col[:, 2] > 25)
    n = mesh.face_normals[ring].mean(axis=0) if ring.sum() else np.array([0.0, -0.25, -1.0])
    n = n / max(1e-6, float(np.linalg.norm(n)))
    c0 = cen[ring].mean(axis=0) if ring.sum() else np.array([0.0, 30.0, zout])
    print('  cape z %.2f  n=%d  uv=%s  patch normal %s c0 %s'
          % (zout, int(cape.sum()), uvs.round(3), n.round(2), c0.round(1)))
    c = trimesh.creation.cylinder(radius=9.5, height=0.5, sections=48)
    c.apply_transform(trimesh.geometry.align_vectors(np.array([0.0, 0.0, 1.0]), n))
    vv = c.vertices + c0 + n * 0.6
    add_part(sc, vv, c.faces, (150, 36, 38), 'cape_patch', rough=0.98, uv_point=uvs)
    sc.export(p)


# ---------------------------------------------------------------- assassin
def fix_assassin(pid='clay_assassin'):
    sc, mesh, p = load(pid)
    matte(mesh)
    cen = centers(mesh)
    ids = np.where((cen[:, 1] > 84) & (cen[:, 2] < 0))[0]
    yy, xx = cen[ids, 1], cen[ids, 0]
    t = np.clip((yy - 84) / 62.0, 0, 1)
    base = np.stack([30 + 22 * t, 36 + 26 * t, 56 + 30 * t], axis=1)
    fold = 0.84 + 0.24 * (0.5 + 0.5 * np.sin(xx * 1.15 + yy * 0.14))
    cols = np.clip(base * fold[:, None], 0, 255)
    cols[yy < 96] *= 0.80
    pil = mesh.visual.material.baseColorTexture.convert('RGB')
    paint(mesh, pil, ids, cols)
    set_tex(mesh, pil)
    print('  hood faces', len(ids))
    sc.export(p)


# ---------------------------------------------------------------- yulong
def fix_yulong(pid='yulong'):
    sc, mesh, p = load(pid)
    matte(mesh)
    cen = centers(mesh)
    ids = np.where((cen[:, 1] > 84) & (cen[:, 2] < 0))[0]
    yy, xx = cen[ids, 1], cen[ids, 0]
    t = np.clip((yy - 84) / 62.0, 0, 1)
    base = np.stack([34 + 24 * t, 26 + 18 * t, 22 + 14 * t], axis=1)
    strand = 0.74 + 0.40 * (0.5 + 0.5 * np.sin(xx * 1.2 + yy * 0.1))
    cols = np.clip(base * strand[:, None], 0, 255)
    pil = mesh.visual.material.baseColorTexture.convert('RGB')
    paint(mesh, pil, ids, cols)
    set_tex(mesh, pil)
    print('  hair faces', len(ids))
    sc.export(p)


# ---------------------------------------------------------------- nvjiang
def fix_nvjiang(pid='nvjiang'):
    sc, mesh, p = load(pid)
    matte(mesh)
    cen = centers(mesh)
    ids = np.where((cen[:, 1] > 84) & (cen[:, 2] < 0))[0]
    yy, xx = cen[ids, 1], cen[ids, 0]
    t = np.clip((yy - 84) / 62.0, 0, 1)
    base = np.stack([196 + 26 * t, 202 + 24 * t, 214 + 22 * t], axis=1)
    fold = 0.88 + 0.18 * (0.5 + 0.5 * np.sin(xx * 1.05 + yy * 0.12))
    cols = np.clip(base * fold[:, None], 0, 255)
    cols[yy < 96] *= 0.84
    cols[np.abs(xx) < 1.5] *= 0.80
    pil = mesh.visual.material.baseColorTexture.convert('RGB')
    paint(mesh, pil, ids, cols)
    set_tex(mesh, pil)
    print('  hood faces', len(ids))
    sc.export(p)


# ---------------------------------------------------------------- yingwei
def fix_yingwei(pid='yingwei'):
    sc, mesh, p = load(pid)
    matte(mesh)
    # 背面下缘红色锯齿残片 -> 深蓝灰布色
    col, cen = colors_of(mesh), centers(mesh)
    red = (col[:, 0] > 90) & (col[:, 0] - col[:, 2] > 40) & (cen[:, 2] < 0) & (cen[:, 1] < 64)
    print('  red hem faces', int(red.sum()))
    if red.sum():
        pil = mesh.visual.material.baseColorTexture.convert('RGB')
        paint(mesh, pil, np.where(red)[0],
              np.tile([34, 38, 52], (int(red.sum()), 1)))
        set_tex(mesh, pil)
    v = mesh.vertices
    low = v[v[:, 1] < 7]
    for side, grp in [('R', low[low[:, 0] < 0]), ('L', low[low[:, 0] >= 0])]:
        if not len(grp):
            continue
        cx, cz = float(grp[:, 0].mean()), float(grp[:, 2].mean())
        print('  %s foot x=%.1f z=%.1f n=%d' % (side, cx, cz, len(grp)))
        s = trimesh.creation.icosphere(subdivisions=3, radius=1.0)
        vv = s.vertices * np.array([7.2, 5.6, 11.6]) + np.array([cx, 5.4, cz + 2.6])
        add_part(sc, vv, s.faces, (74, 64, 52), 'boot_%s' % side, rough=0.92)
        sole = trimesh.creation.box(extents=[12.4, 2.0, 15.0])
        sv = sole.vertices + np.array([cx, 1.0, cz + 2.6])
        add_part(sc, sv, sole.faces, (26, 24, 26), 'sole_%s' % side, rough=0.95)
    seg, rows = 26, 6
    th0, th1 = math.radians(186), math.radians(354)
    verts, faces = [], []
    for i in range(rows + 1):
        t = i / rows
        y = 70.0 + (26.0 - 70.0) * t
        r = 23.0 + 11.0 * t
        for j in range(seg + 1):
            a = th0 + (th1 - th0) * j / seg
            verts.append([r * math.cos(a), y + 1.6 * math.sin(a * 3.0) * t, r * math.sin(a)])
    for i in range(rows):
        for j in range(seg):
            a = i * (seg + 1) + j
            b, c, d = a + 1, a + seg + 1, a + seg + 2
            faces.append([a, b, d])
            faces.append([a, d, c])
    m = trimesh.Trimesh(vertices=np.array(verts), faces=np.array(faces), process=False)
    rad = m.triangles_center.copy()
    rad[:, 1] = 0
    if (m.face_normals * rad).sum() < 0:
        m.invert()
    add_part(sc, m.vertices, m.faces, (48, 54, 70), 'back_skirt', rough=0.9)
    print('  skirt faces', len(m.faces))
    sc.export(p)


FIX = {
    'jiguan': fix_jiguan,
    'clay_valkyrie': fix_valkyrie,
    'swordsman': fix_swordsman,
    'clay_archer': fix_archer,
    'clay_dragoon': fix_dragoon,
    'clay_assassin': fix_assassin,
    'yulong': fix_yulong,
    'nvjiang': fix_nvjiang,
    'yingwei': fix_yingwei,
}


def do_matte(pid):
    sc, mesh, p = load(pid)
    matte(mesh)
    sc.export(p)
    print('matte', pid)


def main():
    args = sys.argv[1] if len(sys.argv) > 1 else 'matte'
    if args == 'matte':
        for pid in ALL:
            backup(pid)
            do_matte(pid)
        return
    for pid in args.split(','):
        backup(pid)
        print('===', pid)
        FIX[pid]()


if __name__ == '__main__':
    main()
