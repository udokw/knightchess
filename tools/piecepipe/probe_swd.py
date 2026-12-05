# -*- coding: utf-8 -*-
"""定位剑客黑色眼窝：打印头部正面暗面簇的三维范围。"""
import numpy as np
import trimesh

P = r'g:\AI\app逆向\KnightChessGodot\assets\pieces\swordsman\gen\final_swordsman_hy3d.glb'
sc = trimesh.load(P, force='scene')
mesh = list(sc.geometry.values())[0]
img = np.asarray(mesh.visual.material.baseColorTexture.convert('RGB'))
uv = mesh.visual.uv
h, w = img.shape[:2]
tri = mesh.faces
uvc = uv[tri].mean(axis=1)
x = (np.clip(uvc[:, 0], 0, 0.999999) * w).astype(int)
y = ((1 - np.clip(uvc[:, 1], 0, 0.999999)) * h).astype(int)
col = img[y, x].astype(np.int32)
cen = mesh.vertices[tri].mean(axis=1)
black = (col.max(axis=1) < 48)
head = (cen[:, 1] > 95)
front = (cen[:, 2] > 0)
sel = black & head & front
print('total faces', len(tri), 'black+head+front', int(sel.sum()))
p = cen[sel]
print('bbox min', p.min(axis=0).round(1), 'max', p.max(axis=0).round(1))
print('mean', p.mean(axis=0).round(1))
for lo, hi in [(95, 115), (115, 130), (130, 145), (145, 160)]:
    q = p[(p[:, 1] >= lo) & (p[:, 1] < hi)]
    if len(q):
        print('y[%d,%d) n=%4d x[%6.1f,%6.1f] z[%6.1f,%6.1f]'
              % (lo, hi, len(q), q[:, 0].min(), q[:, 0].max(), q[:, 2].min(), q[:, 2].max()))
# 以 x 中位数分成左右眼
med = np.median(p[:, 0])
for name, q in [('left', p[p[:, 0] < med]), ('right', p[p[:, 0] >= med])]:
    if len(q):
        print('%s n=%d cen=%s x[%.1f,%.1f] y[%.1f,%.1f] z[%.1f,%.1f]'
              % (name, len(q), q.mean(axis=0).round(1), q[:, 0].min(), q[:, 0].max(),
                 q[:, 1].min(), q[:, 1].max(), q[:, 2].min(), q[:, 2].max()))
