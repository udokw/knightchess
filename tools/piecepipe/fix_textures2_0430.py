# -*- coding: utf-8 -*-
"""04:30 修复补丁：剑客恢复原贴图后重做红披风；影卫/女武神/女将背面重画。

上一版剑客把发丝高光误判成皮肤染成米色，这里改用原始 hy3d 贴图重来：
皮肤掩膜收紧到 v>=0.52 且 s>=0.12，发丝不再命中。
背面重画扩大到 nz<0.1 的侧面，避免只刷到正后方留下斑块。
"""
import os

import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot\assets\pieces'
LO = r'g:\AI\app逆向\KnightChessGodot\assets\pieces_lod'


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


def hsv_arr(img):
    hsv = np.asarray(img.convert('HSV')).astype(np.float32)
    return hsv[..., 0] * 360.0 / 255.0, hsv[..., 1] / 255.0, hsv[..., 2] / 255.0


def merge(img, h, s, v, iv, tint):
    out = np.stack([h / 360.0 * 255.0, s * 255.0, v * 255.0], -1)
    res = np.asarray(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'HSV')
                     .convert('RGB'), np.float32) / 255.0
    res[iv] = np.clip(res[iv] * tint, 0, 1)
    return Image.fromarray((res * 255).astype(np.uint8), 'RGB')


# ---------------- swordsman：原贴图 + 更严的皮肤掩膜
b = trimesh.load(r'G:\AI\piece_backup_pre_fix\final_swordsman_hy3d.glb', force='mesh')
img = b.visual.material.baseColorTexture.convert('RGB')
h, s, v = hsv_arr(img)
navy = (h >= 190) & (h <= 278) & (s >= 0.22) & (v > 0.08) & (v < 0.70)
h[navy] = 356.0
s[navy] = 0.80
v[navy] = np.clip(v[navy] * 1.35 + 0.10, 0.10, 0.62)
skin = (h >= 4) & (h <= 48) & (s >= 0.12) & (v >= 0.52) & ~navy
h[skin] = 21.0
s[skin] = np.clip(np.maximum(s[skin] * 1.35, 0.40), 0, 0.60)
v[skin] = np.clip(v[skin] * 1.02, 0, 0.95)
sp, sm = glb('swordsman'), trimesh.load(glb('swordsman'), force='mesh')
save(sp, 'swordsman', sm, merge(img, h, s, v, np.zeros_like(s, bool), (1, 1, 1)))
print('swordsman ok')


def paint_back(m, img, y_lo, y_hi, color, nz_max=0.1, skin_only=False, fold=0.0):
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv)
    fn = np.asarray(m.face_normals)
    fc = v[f].mean(1)
    tex = img.copy()
    W, H = tex.size
    d = ImageDraw.Draw(tex)
    if skin_only:
        hh, ss, vv = hsv_arr(img)
        fu = uv[f].mean(1)
        px = np.clip((fu[:, 0] % 1.0) * (W - 1), 0, W - 1).astype(int)
        py = np.clip((fu[:, 1] % 1.0) * (H - 1), 0, H - 1).astype(int)
        hs = (hh[py, px] >= 2) & (hh[py, px] <= 50) & (ss[py, px] >= 0.10) & (vv[py, px] >= 0.30)
    else:
        hs = np.ones(len(f), bool)
    n = 0
    for i in range(len(f)):
        if fn[i, 2] > nz_max or not (y_lo <= fc[i, 1] <= y_hi) or not hs[i]:
            continue
        bb = 1.0 + (fold * np.sin(fc[i, 0] * 0.35 + fc[i, 1] * 0.11) if fold else 0.0)
        col = tuple(int(max(0, min(255, c * bb))) for c in color)
        tri = [((float(uv[k, 0]) % 1.0) * (W - 1),
                (float(uv[k, 1]) % 1.0) * (H - 1)) for k in f[i]]
        d.polygon(tri, fill=col)
        n += 1
    print('   painted', n)
    return tex


p, m = (glb('yingwei'), trimesh.load(glb('yingwei'), force='mesh'))
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_back(m, img, 55, 200, (46, 58, 74), nz_max=0.25, skin_only=True, fold=0.10)
save(p, 'yingwei', m, img)

p, m = (glb('clay_valkyrie'), trimesh.load(glb('clay_valkyrie'), force='mesh'))
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_back(m, img, 106, 200, (206, 190, 148), nz_max=0.1, fold=0.06)
img = paint_back(m, img, 28, 105, (226, 220, 208), nz_max=0.1, fold=0.08)
save(p, 'clay_valkyrie', m, img)

p, m = (glb('nvjiang'), trimesh.load(glb('nvjiang'), force='mesh'))
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_back(m, img, 12, 84, (150, 34, 34), nz_max=0.1, fold=0.16)
img = paint_back(m, img, 84, 200, (176, 180, 186), nz_max=0.1, fold=0.05)
save(p, 'nvjiang', m, img)
print('done')
