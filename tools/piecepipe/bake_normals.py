# -*- coding: utf-8 -*-
"""给棋子 GLB 补烘顶点法线（AI 导出常缺 NORMAL，引擎自算会导致整块发灰/发白）。

按"位置焊接后再平均"计算，避免 UV 缝处出现硬折线。
用法：python bake_normals.py --id jiguan [--apply]
"""
import argparse
import os
import sys

import numpy as np
import trimesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PIECES = os.path.join(ROOT, 'assets', 'pieces')
SLUGS = [
    'swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
    'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong',
    'clay_knight', 'clay_mage', 'clay_archer', 'clay_king', 'clay_assassin',
    'clay_guard', 'clay_valkyrie', 'clay_mech', 'clay_alchemist',
    'clay_bard', 'clay_ninja', 'clay_dragoon',
]


def chosen_glb(slug):
    gen = os.path.join(PIECES, slug, 'gen')
    for c in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = os.path.join(gen, c)
        if os.path.exists(p):
            return p
    return None


def smooth_normals(mesh, tol=1e-4):
    v = np.asarray(mesh.vertices, np.float64)
    f = np.asarray(mesh.faces)
    fn = np.asarray(mesh.face_normals, np.float64)
    acc = np.zeros_like(v)
    for k in range(3):
        np.add.at(acc, f[:, k], fn)
    key = np.round(v / tol).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    gacc = np.zeros((inv.max() + 1, 3))
    np.add.at(gacc, inv, acc)
    n = gacc[inv]
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(ln, 1e-9)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id', action='append', default=[])
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--apply', action='store_true')
    a = ap.parse_args()
    targets = SLUGS if a.all else a.id
    for slug in targets:
        p = chosen_glb(slug)
        if not p:
            print('MISSING', slug)
            continue
        m = trimesh.load(p, force='mesh')
        n = smooth_normals(m)
        vis = m.visual
        nm = trimesh.Trimesh(vertices=np.asarray(m.vertices), faces=np.asarray(m.faces),
                             vertex_normals=n, visual=vis, process=False)
        print('%-14s verts=%d faces=%d  normals ok=%s' % (
            slug, len(nm.vertices), len(nm.faces),
            np.allclose(np.linalg.norm(np.asarray(nm.vertex_normals), axis=1), 1, atol=1e-3)))
        if a.apply:
            raw = nm.export(file_type='glb')
            with open(p, 'wb') as fh:
                fh.write(raw)


if __name__ == '__main__':
    main()
