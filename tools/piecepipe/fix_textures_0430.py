# -*- coding: utf-8 -*-
"""04:00 验收问题批处理（二）：贴图/配色。

- swordsman：藏青披风改红、肤色转暖（按概念 cn_jianke）。
- clay_guard：银白铠甲压成深灰铁色。
- clay_mech：暖白装甲改蓝灰。
- yueshi：高光压到 0.92，去过曝。
- yingwei / clay_valkyrie / nvjiang：AI 资产背面只有肉色/纯色底，按面朝向在 UV 上
  重画背面：布纹/发色/披风折痕（带程序明暗，不是一块死色）。
"""
import os

import numpy as np
import trimesh
from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot\assets\pieces'


def glb(slug):
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = '%s/%s/gen/%s' % (ROOT, slug, n)
        if os.path.exists(p):
            return p
    raise SystemExit(slug)


def load(slug):
    p = glb(slug)
    m = trimesh.load(p, force='mesh')
    return p, m


def save(p, slug, m, img):
    if hasattr(m, 'geometry'):
        g = list(m.geometry.values())[0]
    else:
        g = m
    g.visual.material.baseColorTexture = img
    with open(p, 'wb') as fh:
        fh.write(m.export(file_type='glb'))
    img.resize((2048, 2048), Image.LANCZOS).save(
        os.path.join(r'g:\AI\app逆向\KnightChessGodot\assets', 'pieces_lod',
                     'final_%s_ai3d_albedo.png' % slug))


def hsv_arr(img):
    hsv = np.asarray(img.convert('HSV')).astype(np.float32)
    return hsv[..., 0] * 360.0 / 255.0, hsv[..., 1] / 255.0, hsv[..., 2] / 255.0


def merge(img, h, s, v, iv, tint):
    out = np.stack([h / 360.0 * 255.0, s * 255.0, v * 255.0], -1)
    res = np.asarray(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'HSV')
                     .convert('RGB'), np.float32) / 255.0
    res[iv] = np.clip(res[iv] * tint, 0, 1)
    return Image.fromarray((res * 255).astype(np.uint8), 'RGB')


def paint_back(m, img, y_lo, y_hi, color, fold=0.0, skip_skin=False):
    """把朝向背面（nz<-0.2）且 y 在区间的面，在 UV 上重画。"""
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv)
    fn = np.asarray(m.face_normals)
    fc = v[f].mean(1)
    tex = img.copy()
    W, H = tex.size
    d = ImageDraw.Draw(tex)
    n = 0
    for i in range(len(f)):
        if fn[i, 2] > -0.2 or not (y_lo <= fc[i, 1] <= y_hi):
            continue
        b = 1.0
        if fold > 0:
            b = 1.0 + fold * np.sin(fc[i, 0] * 0.35 + fc[i, 1] * 0.11)
        col = tuple(int(max(0, min(255, c * b))) for c in color)
        tri = []
        for k in f[i]:
            tri.append((float(uv[k, 0] % 1.0) * (W - 1),
                        float(uv[k, 1] % 1.0) * (H - 1)))
        d.polygon(tri, fill=col)
        n += 1
    print('   painted faces', n)
    return tex


# ---------------- swordsman
p, m = load('swordsman')
img = m.visual.material.baseColorTexture.convert('RGB')
h, s, v = hsv_arr(img)
navy = (h >= 190) & (h <= 275) & (s >= 0.22) & (v > 0.10) & (v < 0.68)
h[navy] = 356.0
s[navy] = np.clip(np.maximum(s[navy] * 1.15, 0.70), 0, 0.92)
v[navy] = np.clip(v[navy] * 0.88, 0, 1)
skin = (h >= 4) & (h <= 48) & (s >= 0.07) & (v >= 0.34) & ~navy
h[skin] = 21.0
s[skin] = np.clip(np.maximum(s[skin] * 1.45, 0.42), 0, 0.62)
v[skin] = np.clip(v[skin] * 1.02, 0, 0.94)
iv = np.zeros_like(s, bool)
save(p, 'swordsman', m, merge(img, h, s, v, iv, (1, 1, 1)))

# ---------------- clay_guard
p, m = load('clay_guard')
img = m.visual.material.baseColorTexture.convert('RGB')
h, s, v = hsv_arr(img)
metal = (s < 0.20) & (v > 0.25)
v[metal] = np.clip(v[metal] * 0.58, 0, 1)
s[metal] = np.clip(s[metal] * 0.55, 0, 1)
iv = metal
save(p, 'clay_guard', m, merge(img, h, s, v, iv, (0.92, 0.95, 1.0)))

# ---------------- clay_mech
p, m = load('clay_mech')
img = m.visual.material.baseColorTexture.convert('RGB')
h, s, v = hsv_arr(img)
neutral = (s < 0.22) & (v > 0.32)
v[neutral] = np.clip(v[neutral] * 0.96, 0, 1)
iv = neutral
save(p, 'clay_mech', m, merge(img, h, s, v, iv, (0.86, 0.93, 1.06)))

# ---------------- yueshi
p, m = load('yueshi')
img = m.visual.material.baseColorTexture.convert('RGB')
h, s, v = hsv_arr(img)
v = np.clip(v, 0, 0.92)
save(p, 'yueshi', m, merge(img, h, s, v, np.zeros_like(s, bool), (1, 1, 1)))

# ---------------- yingwei 背面
p, m = load('yingwei')
img = m.visual.material.baseColorTexture.convert('RGB')
img2 = paint_back(m, img, 55, 200, (46, 58, 74), fold=0.10)
save(p, 'yingwei', m, img2)

# ---------------- clay_valkyrie 背面：头发 + 披风
p, m = load('clay_valkyrie')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_back(m, img, 106, 200, (206, 190, 148), fold=0.06)
img = paint_back(m, img, 28, 105, (226, 220, 208), fold=0.08)
save(p, 'clay_valkyrie', m, img)

# ---------------- nvjiang 背面：披风红 + 盔壳银灰
p, m = load('nvjiang')
img = m.visual.material.baseColorTexture.convert('RGB')
img = paint_back(m, img, 12, 84, (150, 34, 34), fold=0.16)
img = paint_back(m, img, 84, 200, (176, 180, 186), fold=0.05)
save(p, 'nvjiang', m, img)
print('done')
