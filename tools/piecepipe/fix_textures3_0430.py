# -*- coding: utf-8 -*-
"""背面重画 v3：修正 UV 方向（图像行 = (1-v)*H）。

- clay_valkyrie：后脑头发、披风背面
- yingwei：先恢复原始贴图，再画背面兜帽/披风
- nvjiang：先恢复原始贴图，再画披风红 + 盔壳银灰（带折痕明暗）
- swordsman：后侧发束补黑、披风背面补深红
"""
import os

import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot\assets\pieces'
LO = r'g:\AI\app逆向\KnightChessGodot\assets\pieces_lod'
BK = r'G:\AI\piece_backup_pre_fix\strip_base'


def glb(slug):
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = '%s/%s/gen/%s' % (ROOT, slug, n)
        if os.path.exists(p):
            return p
    raise SystemExit(slug)


def save(p, slug, m, img):
    (m if not hasattr(m, 'geometry') else list(m.geometry.values())[0]) \
        .visual.material.baseColorTexture = img
    with open(p, 'wb') as fh:
        fh.write(m.export(file_type='glb'))
    img.resize((2048, 2048), Image.LANCZOS).save(
        os.path.join(LO, 'final_%s_ai3d_albedo.png' % slug))


def paint(m, img, y0, y1, color, nz_max=0.1, nx_max=1.01,
          skin_only=False, fold=0.0):
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv)
    fn = np.asarray(m.face_normals)
    fc = v[f].mean(1)
    W, H = img.size
    tex = img.copy()
    d = ImageDraw.Draw(tex)
    if skin_only:
        hs, ss, vs = (lambda a: (a[..., 0] * 360 / 255, a[..., 1] / 255, a[..., 2] / 255))(
            np.asarray(img.convert('HSV')).astype(np.float32))
        fu = uv[f].mean(1)
        px = np.clip((fu[:, 0] % 1) * (W - 1), 0, W - 1).astype(int)
        py = np.clip((1 - fu[:, 1] % 1) * (H - 1), 0, H - 1).astype(int)
        ok = (hs[py, px] >= 2) & (hs[py, px] <= 52) & (ss[py, px] >= 0.08) & (vs[py, px] >= 0.35)
    else:
        ok = np.ones(len(f), bool)
    n = 0
    for i in range(len(f)):
        if fn[i, 2] > nz_max or abs(fn[i, 0]) > nx_max:
            continue
        if not (y0 <= fc[i, 1] <= y1) or not ok[i]:
            continue
        b = 1.0 + (fold * np.sin(fc[i, 0] * 0.35 + fc[i, 1] * 0.11) if fold else 0)
        col = tuple(int(max(0, min(255, c * b))) for c in color)
        tri = [((float(uv[k, 0]) % 1) * (W - 1), (1 - float(uv[k, 1]) % 1) * (H - 1))
               for k in f[i]]
        d.polygon(tri, fill=col)
        n += 1
    print('   painted', n)
    return tex


# ---- valkyrie（当前贴图已是原版）
p = glb('clay_valkyrie')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint(m, img, 106, 220, (206, 190, 148), nz_max=0.12, nx_max=0.75, fold=0.06)
img = paint(m, img, 28, 106, (226, 220, 208), nz_max=0.12, fold=0.09)
save(p, 'clay_valkyrie', m, img)

# ---- yingwei：恢复原始贴图再画
p = glb('yingwei')
m = trimesh.load(p, force='mesh')
orig = trimesh.load(os.path.join(BK, 'final_yingwei_ai3d.glb'), force='mesh')
img = orig.visual.material.baseColorTexture.convert('RGB')
img = paint(m, img, 55, 220, (46, 58, 74), nz_max=0.3, skin_only=True, fold=0.10)
save(p, 'yingwei', m, img)

# ---- nvjiang：恢复原始贴图再画
p = glb('nvjiang')
m = trimesh.load(p, force='mesh')
orig = trimesh.load(os.path.join(BK, 'final_nvjiang_ai3d.glb'), force='mesh')
img = orig.visual.material.baseColorTexture.convert('RGB')
img = paint(m, img, 12, 84, (148, 32, 34), nz_max=0.12, fold=0.16)
img = paint(m, img, 84, 220, (176, 180, 186), nz_max=0.12, fold=0.05)
save(p, 'nvjiang', m, img)

# ---- swordsman：后发束补黑、披风背面补深红
p = glb('swordsman')
m = trimesh.load(p, force='mesh')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint(m, img, 30, 122, (150, 32, 36), nz_max=0.15, fold=0.14)
img = paint(m, img, 118, 220, (38, 32, 30), nz_max=0.25, skin_only=False, fold=0.05)
save(p, 'swordsman', m, img)
print('done')
