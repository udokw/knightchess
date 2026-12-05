# -*- coding: utf-8 -*-
"""把连通分量涂成调色板颜色并导出 GLB，用于肉眼定位某块几何。

用法: py -3.12 tools/piecepipe/viz_components.py <glb> <out.glb> [topN]
输出还会打印 颜色 -> 分量索引/面数/包围盒 的图例。
"""
import sys
import numpy as np
import trimesh
from PIL import Image

PALETTE = [
    (255, 0, 0), (0, 255, 0), (0, 128, 255), (255, 255, 0),
    (255, 0, 255), (0, 255, 255), (255, 128, 0), (128, 0, 255),
    (0, 200, 120), (200, 0, 90), (120, 120, 0), (0, 90, 200),
    (255, 180, 180), (180, 255, 180), (180, 180, 255), (240, 240, 240),
]


def main():
    src, dst = sys.argv[1], sys.argv[2]
    topn = int(sys.argv[3]) if len(sys.argv) > 3 else 16
    sc = trimesh.load(src, force='scene')
    mesh = list(sc.geometry.values())[0]
    m = mesh.copy()
    m.merge_vertices()
    comps = trimesh.graph.connected_components(
        edges=m.face_adjacency, nodes=np.arange(len(m.faces)), min_len=1)
    comps = sorted(comps, key=lambda c: -len(c))

    cell = 64
    n = min(topn, len(PALETTE))
    img = Image.new('RGB', (cell * n, cell), (40, 40, 40))
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    for i in range(n):
        d.rectangle([i * cell, 0, (i + 1) * cell - 1, cell - 1], fill=PALETTE[i])

    tri = mesh.faces
    verts = mesh.vertices[tri].reshape(-1, 3)
    faces = np.arange(len(verts)).reshape(-1, 3)
    uvs = np.zeros((len(verts), 2), dtype=np.float64)
    face_color_idx = np.full(len(tri), -1, dtype=np.int32)
    for i, c in enumerate(comps[:n]):
        face_color_idx[np.asarray(c)] = i
    print('legend:')
    for i, c in enumerate(comps[:n]):
        vids = np.unique(mesh.faces[np.asarray(c)].reshape(-1))
        vv = mesh.vertices[vids]
        mn, mx = vv.min(axis=0), vv.max(axis=0)
        print('  %-18s comp#%02d faces=%4d  y[%5.1f,%5.1f] x[%5.1f,%5.1f] z[%5.1f,%5.1f]'
              % (str(PALETTE[i]), i, len(c), mn[1], mx[1], mn[0], mx[0], mn[2], mx[2]))
    for fi in range(len(tri)):
        ci = face_color_idx[fi]
        if ci < 0:
            u = 0.5 / (cell * n)
            v = 0.5
        else:
            u = (ci * cell + cell * 0.5) / (cell * n)
            v = 0.5
        uvs[fi * 3:fi * 3 + 3, 0] = u
        uvs[fi * 3:fi * 3 + 3, 1] = v

    out = trimesh.Trimesh(vertices=verts, faces=faces, process=False)
    mat = trimesh.visual.material.PBRMaterial(
        name='pal', baseColorTexture=img, metallicFactor=0.0, roughnessFactor=1.0)
    out.visual = trimesh.visual.TextureVisuals(uv=uvs, material=mat)
    sc2 = trimesh.Scene()
    sc2.add_geometry(out, geom_name='palette')
    sc2.export(dst)
    print('saved', dst)


if __name__ == '__main__':
    main()
