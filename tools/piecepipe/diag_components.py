# -*- coding: utf-8 -*-
"""诊断 GLB 的连通分量：数量、包围盒、面数、贴图颜色。

用法: py -3.12 tools/piecepipe/diag_components.py <glb> [topN]
"""
import sys
import numpy as np
import trimesh


def load_mesh(path):
    sc = trimesh.load(path, force='scene')
    geoms = list(sc.geometry.values())
    return sc, geoms


def tex_of(mesh):
    mat = getattr(mesh.visual, 'material', None)
    if mat is None:
        return None
    t = getattr(mat, 'baseColorTexture', None)
    if t is None:
        t = getattr(mat, 'image', None)
    if t is None:
        return None
    return np.asarray(t.convert('RGB'))


def sample(img, uv):
    if img is None:
        return None
    h, w = img.shape[:2]
    u = np.clip(uv[:, 0], 0.0, 0.999999)
    v = np.clip(uv[:, 1], 0.0, 0.999999)
    x = (u * w).astype(np.int32)
    y = ((1.0 - v) * h).astype(np.int32)
    px = img[y, x].astype(np.float64)
    return px.mean(axis=0)


def main():
    path = sys.argv[1]
    topn = int(sys.argv[2]) if len(sys.argv) > 2 else 30
    sc, geoms = load_mesh(path)
    print('scene geoms=', len(geoms))
    for gi, mesh in enumerate(geoms):
        print('--- geom %d  faces=%d verts=%d' % (gi, len(mesh.faces), len(mesh.vertices)))
        print('bbox min', np.round(mesh.bounds[0], 4), 'max', np.round(mesh.bounds[1], 4))
        print('extents', np.round(mesh.extents, 4), 'watertight', mesh.is_watertight)
        m = mesh.copy()
        m.merge_vertices()
        adj = m.face_adjacency
        comps = trimesh.graph.connected_components(
            edges=adj, nodes=np.arange(len(m.faces)), min_len=1)
        comps = sorted(comps, key=lambda c: -len(c))
        print('components=', len(comps), 'edge_open=', len(trimesh.graph.edges_unique_length(m)) if False else '')
        img = tex_of(mesh)
        uv = getattr(mesh.visual, 'uv', None)
        print('texture=', None if img is None else img.shape, 'uv=', None if uv is None else uv.shape)
        print('  idx  faces      ymin      ymax      xmin      xmax      zmin      zmax      rgb')
        for k, c in enumerate(comps[:topn]):
            f = np.asarray(c)
            vids = np.unique(mesh.faces[f].reshape(-1))
            vv = mesh.vertices[vids]
            mn = vv.min(axis=0)
            mx = vv.max(axis=0)
            rgb = None
            if uv is not None and img is not None:
                tri_uv = uv[mesh.faces[f]].mean(axis=1)
                rgb = sample(img, tri_uv)
            rs = '   -   -   -' if rgb is None else '%3d %3d %3d' % tuple(rgb.astype(int))
            print('%5d %6d  %8.2f  %8.2f  %8.2f  %8.2f  %8.2f  %8.2f   %s'
                  % (k, len(f), mn[1], mx[1], mn[0], mx[0], mn[2], mx[2], rs))
        if len(comps) > topn:
            print('... %d more components' % (len(comps) - topn))


if __name__ == '__main__':
    main()
