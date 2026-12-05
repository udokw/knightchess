# -*- coding: utf-8 -*-
"""第三轮：删掉切底座后残留的“薄地贴”——贴在 y≈0 的独立片状网格。

cut_extra_bases.py 按高度切掉了座体，但底座顶面/外圈常以孤立片状网格
留在脚边（yulong 的花纹扇面、clay_mage 的褐色垫片、clay_king 的白圈、
danshi 的薄椭圆、clay_alchemist 的窄边条等），侧面看就是“还带底座”。

判据：连通分量整体贴近地面（ymin<6）、自身很扁（h<8）、且横向尺寸
超过 25（宽或深）。这些分量不是靴子/衣摆（后两者高度远超 8），删掉后
只把最低点平移到 y=0，不缩放、不重算高度。

用法：
  python tools\\piecepipe\\strip_flat_ground.py            # 只报告
  python tools\\piecepipe\\strip_flat_ground.py --apply
"""
import argparse
import os
import shutil

import numpy as np
import trimesh
from trimesh.graph import connected_components
from trimesh.visual.texture import TextureVisuals

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PIECES = os.path.join(ROOT, 'assets', 'pieces')
BACKUP = r'G:\AI\piece_backup_pre_fix\flat_ground'

IDS = ['yulong', 'clay_mage', 'clay_king', 'danshi', 'clay_alchemist',
       'clay_valkyrie']


def load(slug):
    base = os.path.join(PIECES, slug, 'gen')
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = os.path.join(base, n)
        if os.path.exists(p):
            return p, trimesh.load(p, force='mesh')
    return None, None


def flat_ground_faces(mesh):
    v = np.asarray(mesh.vertices, np.float64)
    f = np.asarray(mesh.faces)
    comps = connected_components(edges=mesh.face_adjacency,
                                 nodes=np.arange(len(f)), min_len=1)
    kill = np.zeros(len(f), bool)
    report = []
    for ci in comps:
        vv = v[np.unique(f[ci])]
        lo, hi = vv.min(0), vv.max(0)
        h = hi[1] - lo[1]
        W, D = hi[0] - lo[0], hi[2] - lo[2]
        if lo[1] < 6 and h < 8 and (W > 25 or D > 25):
            kill[ci] = True
            report.append((len(ci), h, lo[1], W, D))
    return kill, report


def subset(mesh, keep):
    f = np.asarray(mesh.faces)[keep]
    v = np.asarray(mesh.vertices, np.float64)
    vid = np.unique(f)
    remap = -np.ones(len(v), np.int64)
    remap[vid] = np.arange(len(vid))
    uv = None
    try:
        uv = np.asarray(mesh.visual.uv)[vid]
    except Exception:
        uv = None
    vis = None
    if uv is not None:
        vis = TextureVisuals(uv=uv, material=mesh.visual.material)
    return trimesh.Trimesh(vertices=v[vid], faces=remap[f], visual=vis,
                           process=False)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--apply', action='store_true')
    args = ap.parse_args()
    for slug in IDS:
        p, m = load(slug)
        if m is None:
            print('[skip] %s 缺模型' % slug)
            continue
        kill, rep = flat_ground_faces(m)
        if kill.sum() == 0:
            print('[ok] %-16s 无平地贴片' % slug)
            continue
        nm = subset(m, ~kill)
        v = np.asarray(nm.vertices, np.float64)
        dy = v[:, 1].min()
        nm.apply_translation([0, -dy, 0])
        b = nm.bounds
        print('[cut] %-16s 删 %d 面 / %d 片  shift=%.2f  h=%.1f' %
              (slug, int(kill.sum()), len(rep), dy, b[1][1] - b[0][1]))
        for r in rep:
            print('        faces=%d h=%.1f y=%.1f W=%.1f D=%.1f' % r)
        if args.apply:
            os.makedirs(BACKUP, exist_ok=True)
            d = os.path.join(BACKUP, os.path.basename(p))
            if not os.path.exists(d):
                shutil.copy2(p, d)
            with open(p, 'wb') as fh:
                fh.write(nm.export(file_type='glb'))


if __name__ == '__main__':
    main()
