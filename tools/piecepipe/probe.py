# -*- coding: utf-8 -*-
"""按几何/颜色筛选连通分量，辅助定位漂浮手、细长飘带、披风暗斑等。

用法: py -3.12 tools/piecepipe/probe.py <glb> <mode>
 mode: tall | skin | dark | feet | all
"""
import sys
import numpy as np
import trimesh


def tex_of(mesh):
    mat = getattr(mesh.visual, 'material', None)
    t = getattr(mat, 'baseColorTexture', None) or getattr(mat, 'image', None)
    return None if t is None else np.asarray(t.convert('RGB'))


def sample(img, uv):
    h, w = img.shape[:2]
    x = (np.clip(uv[:, 0], 0, 0.999999) * w).astype(np.int32)
    y = ((1.0 - np.clip(uv[:, 1], 0, 0.999999)) * h).astype(np.int32)
    return img[y, x].astype(np.float64).mean(axis=0)


def main():
    path, mode = sys.argv[1], sys.argv[2]
    sc = trimesh.load(path, force='scene')
    mesh = list(sc.geometry.values())[0]
    m = mesh.copy()
    m.merge_vertices()
    comps = trimesh.graph.connected_components(
        edges=m.face_adjacency, nodes=np.arange(len(m.faces)), min_len=1)
    img = tex_of(mesh)
    uv = mesh.visual.uv
    H = mesh.extents[1]
    rows = []
    for c in comps:
        f = np.asarray(c)
        vids = np.unique(mesh.faces[f].reshape(-1))
        vv = mesh.vertices[vids]
        mn, mx = vv.min(axis=0), vv.max(axis=0)
        ext = mx - mn
        cen = (mn + mx) / 2.0
        rgb = sample(img, uv[mesh.faces[f]].mean(axis=1)) if (uv is not None and img is not None) else None
        rows.append((len(f), mn, mx, ext, cen, rgb))
    print('H=%.1f bbox=%s' % (H, np.round(mesh.extents, 1)))

    def hit(r):
        n, mn, mx, ext, cen, rgb = r
        if mode == 'tall':
            return ext[1] > 0.30 * H and max(ext[0], ext[2]) < 0.10 * H
        if mode == 'skin':
            return (rgb is not None and rgb[0] > 90 and rgb[0] - rgb[2] > 18
                    and rgb[0] > rgb[1] + 5)
        if mode == 'dark':
            return (rgb is not None and rgb.mean() < 55 and cen[1] < 0.45 * H
                    and cen[2] < -0.05 * H)
        if mode == 'feet':
            return mx[1] < 0.13 * H
        return True

    if mode == 'island':
        from scipy.spatial import cKDTree
        tree = cKDTree(mesh.vertices)
        out = []
        for c in comps:
            f = np.asarray(c)
            vids = np.unique(mesh.faces[f].reshape(-1))
            others = np.setdiff1d(np.arange(len(mesh.vertices)), vids)
            if len(others) == 0:
                continue
            d, _ = tree.query(mesh.vertices[vids], k=1)
            # 每个顶点到最近“非本分量”顶点的距离：用逐点排除法代价高，改为整体树 + 剔除同分量
            dd, ii = tree.query(mesh.vertices[vids], k=12)
            best = np.full(len(vids), 1e9)
            for k in range(dd.shape[1]):
                ok = ~np.isin(ii[:, k], vids)
                best = np.where(ok, np.minimum(best, dd[:, k]), best)
            gap = best.min()
            vv = mesh.vertices[vids]
            mn, mx = vv.min(axis=0), vv.max(axis=0)
            rgb = sample(img, uv[mesh.faces[f]].mean(axis=1)) if (uv is not None and img is not None) else None
            out.append((gap, len(f), mn, mx, (mn + mx) / 2, rgb, vids))
        out.sort(key=lambda r: -r[0])
        print('islands gap>1.2 :')
        for gap, n, mn, mx, cen, rgb, vids in out[:80]:
            if gap < 1.2:
                break
            rs = '   -   -   -' if rgb is None else '%3d %3d %3d' % tuple(rgb.astype(int))
            print('gap=%5.2f faces=%4d  y[%5.1f,%5.1f] x[%5.1f,%5.1f] z[%5.1f,%5.1f] cen(%5.1f,%5.1f,%5.1f) %s'
                  % (gap, n, mn[1], mx[1], mn[0], mx[0], mn[2], mx[2], cen[0], cen[1], cen[2], rs))
        return

    sel = [r for r in rows if hit(r)]
    sel.sort(key=lambda r: -r[0])
    print('matched=%d of %d' % (len(sel), len(rows)))
    print(' faces     ymin   ymax   xmin   xmax   zmin   zmax    cen(x,y,z)      rgb')
    for n, mn, mx, ext, cen, rgb in sel[:60]:
        rs = '   -   -   -' if rgb is None else '%3d %3d %3d' % tuple(rgb.astype(int))
        print('%6d  %6.1f %6.1f %6.1f %6.1f %6.1f %6.1f  (%6.1f,%6.1f,%6.1f)  %s'
              % (n, mn[1], mx[1], mn[0], mx[0], mn[2], mx[2], cen[0], cen[1], cen[2], rs))


if __name__ == '__main__':
    main()
