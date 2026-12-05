# -*- coding: utf-8 -*-
"""04:00 验收问题批处理（一）：几何残留。

clay_archer/clay_assassin 脚下整圈石座、clay_king 细环、yulong 脚边石屑、
jiguan 腰后蓝色硬带、yingwei 双脚（从去底座前原模型重建，按半径区分靴子与石座）。
"""
import shutil

import numpy as np
import trimesh
from trimesh.graph import connected_components
from trimesh.visual.texture import TextureVisuals

ROOT = r'g:\AI\app逆向\KnightChessGodot\assets\pieces'
TARGET_H = 156.0


def load(slug):
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = '%s/%s/gen/%s' % (ROOT, slug, n)
        try:
            return p, trimesh.load(p, force='mesh')
        except Exception:
            pass
    raise SystemExit('missing ' + slug)


def renormalize(m):
    v = np.asarray(m.vertices, np.float64)
    m.apply_scale(TARGET_H / (v[:, 1].max() - v[:, 1].min()))
    v = np.asarray(m.vertices, np.float64)
    c = (v.min(0) + v.max(0)) * 0.5
    m.apply_translation([-c[0], -v[:, 1].min(), -c[2]])
    return m


def cut(m, kill):
    f = np.asarray(m.faces)
    v = np.asarray(m.vertices, np.float64)
    ff = f[~kill]
    vid = np.unique(ff)
    remap = -np.ones(len(v), np.int64)
    remap[vid] = np.arange(len(vid))
    uv = None
    try:
        uv = np.asarray(m.visual.uv)[vid]
    except Exception:
        pass
    vis = TextureVisuals(uv=uv, material=m.visual.material) if uv is not None else None
    return trimesh.Trimesh(vertices=v[vid], faces=remap[ff], visual=vis, process=False)


def comp_kill(m, rule):
    v = np.asarray(m.vertices)
    f = np.asarray(m.faces)
    cc = connected_components(edges=m.face_adjacency, nodes=np.arange(len(f)), min_len=1)
    kill = np.zeros(len(f), bool)
    for ci in cc:
        vv = v[np.unique(f[ci])]
        lo, hi = vv.min(0), vv.max(0)
        c = (lo + hi) * 0.5
        rad = float(np.sqrt((c[0] ** 2 + c[2] ** 2)))
        if rule(len(ci), lo, hi, c, rad):
            kill[ci] = True
    return kill


def run(slug, rule, label):
    p, m = load(slug)
    kill = comp_kill(m, rule)
    if kill.sum() == 0:
        print('[--] %-15s %s: 未命中' % (slug, label))
        return
    nm = renormalize(cut(m, kill))
    with open(p, 'wb') as fh:
        fh.write(nm.export(file_type='glb'))
    b = nm.bounds
    print('[OK] %-15s %s: 删 %d 面 h=%.1f' % (slug, label, int(kill.sum()), b[1][1] - b[0][1]))


# clay_archer / clay_assassin：石座是低矮、横向 >28 的独立分量
plate = lambda n, lo, hi, c, r: hi[1] < 12 and (hi[0] - lo[0] >= 28 or hi[2] - lo[2] >= 28)
run('clay_archer', plate, '石座盘')
run('clay_assassin', plate, '石座盘')

# clay_king：低矮薄环条，离中轴 >25
run('clay_king', lambda n, lo, hi, c, r: hi[1] < 11 and r > 25 and (hi[1] - lo[1]) < 7, '细环残边')

# yulong：脚边白色石屑（低矮小碎块）
run('yulong', lambda n, lo, hi, c, r: hi[1] < 13 and n < 100, '脚边石屑')

# jiguan：腰后蓝色硬带（极薄、竖直、贴地）
run('jiguan', lambda n, lo, hi, c, r: hi[1] < 72 and (hi[2] - lo[2]) < 2.5 and (hi[1] - lo[1]) > 25, '腰后蓝带')

# yingwei：从原始模型重建，石座=低区且平均半径>33 或宽薄座面；脚边白片=低区半径>26
SRC = r'G:\AI\piece_backup_pre_fix\cut_extra\final_yingwei_ai3d.glb'
DST = ROOT + '/yingwei/gen/final_yingwei_ai3d.glb'
m = trimesh.load(SRC, force='mesh')
v = np.asarray(m.vertices)
f = np.asarray(m.faces)
cc = connected_components(edges=m.face_adjacency, nodes=np.arange(len(f)), min_len=1)
kill = np.zeros(len(f), bool)
for ci in cc:
    vv = v[np.unique(f[ci])]
    lo, hi = vv.min(0), vv.max(0)
    rad = float(np.sqrt(vv[:, 0] ** 2 + vv[:, 2] ** 2).mean())
    W, D = hi[0] - lo[0], hi[2] - lo[2]
    if (hi[1] < 50 and rad > 33) or (hi[1] < 20 and (W > 40 or D > 40)) \
       or (hi[1] < 13 and rad > 26):
        kill[ci] = True
nm = renormalize(cut(m, kill))
shutil.copy2(DST, r'G:\AI\piece_backup_pre_fix\cut_extra\yingwei_v2_old.glb')
with open(DST, 'wb') as fh:
    fh.write(nm.export(file_type='glb'))
print('[OK] yingwei         双脚重建: 删 %d 面 h=%.1f' % (int(kill.sum()), nm.bounds[1][1] - nm.bounds[0][1]))
