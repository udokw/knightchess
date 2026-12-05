# -*- coding: utf-8 -*-
"""复验第二轮：9 项返工。

1 yingwei  从原始模型重建：按分量 minR/宽薄盘删石座，脚部保留；背面下半身补布色。
2 valkyrie 后脑：上半银盔壳 + 下半金发（带发丝），压暗。
3 jiguan   按颜色删蓝色硬带；后脑按正面青铜重涂。
4 swordsman 眼窝：在贴图上画眼白+虹膜+瞳孔+高光。
5 archer   删头侧漂浮手（前侧头高、肤色、小分量）。
6 dragoon  披风圆洞补面。
7 camp/iceland/lujiazui 光照在 Arena.gd 单独处理。
8 assassin 后脑兜帽布色。
9 yulong 背发压深；nvjiang 白兜帽背重涂银白（带折痕）。
"""
import os
import shutil

import numpy as np
import trimesh
from PIL import Image, ImageDraw
from trimesh.graph import connected_components
from trimesh.visual.texture import TextureVisuals

ROOT = r'g:\AI\app逆向\KnightChessGodot\assets\pieces'
LO = r'g:\AI\app逆向\KnightChessGodot\assets\pieces_lod'
BK = r'G:\AI\piece_backup_pre_fix\strip_base'
OUTBK = r'G:\AI\piece_backup_pre_fix\round2'
os.makedirs(OUTBK, exist_ok=True)


def glb(slug):
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = '%s/%s/gen/%s' % (ROOT, slug, n)
        if os.path.exists(p):
            return p
    raise SystemExit(slug)


def backup(p):
    d = os.path.join(OUTBK, os.path.basename(p))
    if not os.path.exists(d):
        shutil.copy2(p, d)


def norm(m):
    v = np.asarray(m.vertices, np.float64)
    m.apply_scale(156.0 / (v[:, 1].max() - v[:, 1].min()))
    v = np.asarray(m.vertices, np.float64)
    c = (v.min(0) + v.max(0)) * 0.5
    m.apply_translation([-c[0], -v[:, 1].min(), -c[2]])
    return m


def subset(m, keep):
    f = np.asarray(m.faces)
    v = np.asarray(m.vertices, np.float64)
    ff = f[keep]
    vid = np.unique(ff)
    remap = -np.ones(len(v), np.int64)
    remap[vid] = np.arange(len(vid))
    uv = np.asarray(m.visual.uv)[vid]
    return trimesh.Trimesh(vertices=v[vid], faces=remap[ff],
                           visual=TextureVisuals(uv=uv, material=m.visual.material),
                           process=False)


def write(p, slug, m, img=None):
    backup(p)
    if img is not None:
        (m if not hasattr(m, 'geometry') else list(m.geometry.values())[0]) \
            .visual.material.baseColorTexture = img
        img.resize((2048, 2048), Image.LANCZOS).save(
            os.path.join(LO, 'final_%s_ai3d_albedo.png' % slug))
    with open(p, 'wb') as fh:
        fh.write(m.export(file_type='glb'))


def sample(img, m):
    v = np.asarray(m.vertices)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv)
    tex = np.asarray(img.convert('RGB'), np.float32) / 255
    H, W = tex.shape[:2]
    fu = uv[f].mean(1)
    px = np.clip((fu[:, 0] % 1) * (W - 1), 0, W - 1).astype(int)
    py = np.clip((1 - fu[:, 1] % 1) * (H - 1), 0, H - 1).astype(int)
    return tex[py, px], fu


def paint_z(m, img, y0, y1, color, fold=0.0, zmax=-5, nx_max=1.01):
    v = np.asarray(m.vertices)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv)
    fc = v[f].mean(1)
    fn = np.asarray(m.face_normals)
    W, H = img.size
    tex = img.copy()
    d = ImageDraw.Draw(tex)
    n = 0
    for i in range(len(f)):
        if fc[i, 2] > zmax or abs(fn[i, 0]) > nx_max:
            continue
        if not (y0 <= fc[i, 1] <= y1):
            continue
        b = 1 + (fold * np.sin(fc[i, 0] * 0.4 + fc[i, 1] * 0.13) if fold else 0)
        c = tuple(int(max(0, min(255, q * b))) for q in color)
        tri = [((float(uv[k, 0]) % 1) * (W - 1), (1 - float(uv[k, 1]) % 1) * (H - 1))
               for k in f[i]]
        d.polygon(tri, fill=c)
        n += 1
    print('   back faces', n)
    return tex


# ---------------- 1 yingwei 重建
p = glb('yingwei')
m = trimesh.load(os.path.join(BK, 'final_yingwei_ai3d.glb'), force='mesh')
v = np.asarray(m.vertices)
f = np.asarray(m.faces)
cc = connected_components(edges=m.face_adjacency, nodes=np.arange(len(f)), min_len=1)
kill = np.zeros(len(f), bool)
for ci in cc:
    vv = v[np.unique(f[ci])]
    lo, hi = vv.min(0), vv.max(0)
    r = np.sqrt(vv[:, 0] ** 2 + vv[:, 2] ** 2)
    W, D = hi[0] - lo[0], hi[2] - lo[2]
    if (r.min() > 22 and hi[1] < 55) or (hi[1] < 20 and (W > 40 or D > 40)):
        kill[ci] = True
# 顶板整块在 y<18.2：删掉所有顶点都低于 19 的面（靴底以上不动）
fmaxy = v[f][:, :, 1].max(1)
kill |= (fmaxy < 19.0)
nm = norm(subset(m, ~kill))
img = m.visual.material.baseColorTexture.convert('RGB')
# 背面下半身补裙摆布色，再整背兜帽
img = paint_z(nm, img, 6, 96, (48, 60, 76), fold=0.12, zmax=-2)
img = paint_z(nm, img, 96, 220, (42, 52, 68), fold=0.10, zmax=-4)
write(p, 'yingwei', nm, img)
print('yingwei done')

# ---------------- 2 clay_valkyrie
p = glb('clay_valkyrie')
m = trimesh.load(p, force='mesh')
img = trimesh.load(os.path.join(BK, 'final_clay_valkyrie_ai3d.glb'), force='mesh') \
    .visual.material.baseColorTexture.convert('RGB')
img = paint_z(m, img, 128, 220, (150, 156, 164), fold=0.10, zmax=-3, nx_max=0.85)
img = paint_z(m, img, 122, 130, (92, 98, 108), fold=0.05, zmax=-3, nx_max=0.9)
img = paint_z(m, img, 92, 122, (168, 142, 92), fold=0.14, zmax=-3, nx_max=0.9)
write(p, 'clay_valkyrie', m, img)
print('valkyrie done')

# ---------------- 3 jiguan
p = glb('jiguan')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
col, fu = sample(img, m)
hsv = np.asarray(img.convert('HSV')).astype(np.float32)
h, s, vv = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255, hsv[..., 2] / 255
fc = np.asarray(m.vertices)[np.asarray(m.faces)].mean(1)
px = np.clip((fu[:, 0] % 1) * (img.width - 1), 0, img.width - 1).astype(int)
py = np.clip((1 - fu[:, 1] % 1) * (img.height - 1), 0, img.height - 1).astype(int)
blue = (h[py, px] >= 185) & (h[py, px] <= 268) & (s[py, px] > 0.32) & (vv[py, px] > 0.18)
kill = blue & (fc[:, 1] < 82)
print('jiguan blue faces', int(kill.sum()))
nm = subset(m, ~kill)
img = paint_z(nm, img, 86, 220, (118, 80, 44), fold=0.22, zmax=-3)
write(p, 'jiguan', nm, img)
print('jiguan done')

# ---------------- 4 swordsman 眼睛
p = glb('swordsman')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
col, fu = sample(img, m)
fc = np.asarray(m.vertices)[np.asarray(m.faces)].mean(1)
fn = np.asarray(m.face_normals)
br = col.mean(1)
sel = (fn[:, 2] > 0.3) & (fc[:, 1] > 124) & (fc[:, 1] < 152) & (np.abs(fc[:, 0]) < 26) & (br < 0.16)
print('eye faces', int(sel.sum()))
d = ImageDraw.Draw(img)
for side in (-1, 1):
    s2 = sel & (np.sign(fc[:, 0]) == side)
    if s2.sum() < 4:
        continue
    us, vs = fu[s2, 0] % 1, fu[s2, 1] % 1
    u0, u1, v0, v1 = us.min(), us.max(), vs.min(), vs.max()
    if (u1 - u0) < 0.002 or (v1 - v0) < 0.002:
        continue
    W, H = img.size
    x0, x1 = u0 * W, u1 * W
    y0, y1 = (1 - v1) * H, (1 - v0) * H
    d.rectangle([x0, y0, x1, y1], fill=(242, 238, 230))
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    rx, ry = (x1 - x0) * 0.34, (y1 - y0) * 0.34
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(96, 62, 40))
    d.ellipse([cx - rx * 0.45, cy - ry * 0.45, cx + rx * 0.45, cy + ry * 0.45],
              fill=(20, 16, 14))
    d.ellipse([cx - rx * 0.62, cy - ry * 0.62, cx - rx * 0.15, cy - ry * 0.15],
              fill=(255, 252, 245))
    print('  eye bbox', side, round(u0, 3), round(u1, 3), round(v0, 3), round(v1, 3))
write(p, 'swordsman', m, img)
print('swordsman eyes done')

# ---------------- 5 clay_archer 漂浮手
p = glb('clay_archer')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
col, fu = sample(img, m)
v = np.asarray(m.vertices)
f = np.asarray(m.faces)
cc = connected_components(edges=m.face_adjacency, nodes=np.arange(len(f)), min_len=1)
kill = np.zeros(len(f), bool)
n = 0
for ci in cc:
    vv = v[np.unique(f[ci])]
    lo, hi = vv.min(0), vv.max(0)
    c = (lo + hi) / 2
    a = col[ci].mean(0)
    if c[2] > 28 and c[1] > 102 and len(ci) < 500 and a[0] > 0.6 and a[0] > a[2] * 1.12:
        kill[ci] = True
        n += 1
print('archer hand comps', n, 'faces', int(kill.sum()))
if kill.sum():
    nm = norm(subset(m, ~kill))
    write(p, 'clay_archer', nm)
print('archer done')

# ---------------- 6 clay_dragoon 补洞
p = glb('clay_dragoon')
m = trimesh.load(p, force='mesh')
before = len(m.faces)
m.fill_holes()
print('dragoon faces', before, '->', len(m.faces))
write(p, 'clay_dragoon', m)

# ---------------- 8 clay_assassin 后脑
p = glb('clay_assassin')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_z(m, img, 96, 220, (44, 45, 52), fold=0.12, zmax=-3)
write(p, 'clay_assassin', m, img)

# ---------------- 9 yulong 背发 / nvjiang 白兜帽
p = glb('yulong')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_z(m, img, 112, 220, (40, 34, 32), fold=0.09, zmax=-3)
write(p, 'yulong', m, img)

p = glb('nvjiang')
m = trimesh.load(p, force='mesh')
img = trimesh.load(os.path.join(BK, 'final_nvjiang_ai3d.glb'), force='mesh') \
    .visual.material.baseColorTexture.convert('RGB')
img = paint_z(m, img, 84, 220, (198, 202, 208), fold=0.10, zmax=-3)
write(p, 'nvjiang', m, img)
print('all done')
