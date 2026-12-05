# -*- coding: utf-8 -*-
"""24 件统一去底座（模型自带的石座/圆盘），批量一次跑完。

分级策略：
  T1  底座是独立连通块            -> 整块删面（不产生洞）
  T2  底座与腿/身焊在同一连通块    -> 删"底面水平薄片"的面（底部开口不可见，登记）
  T3  判不出底座                  -> 不动
删完统一：脚底落到 y=0，整体高度归一到 156（原高度标准）。

用法：
  python strip_bases_all.py --dry-run
  python strip_bases_all.py --apply
"""
import argparse
import os
import shutil
import sys

import numpy as np
import trimesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PIECES = os.path.join(ROOT, 'assets', 'pieces')
BACKUP = r'G:\AI\piece_backup_pre_fix\strip_base'
TARGET_H = 156.0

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


def subset_mesh(mesh, keep_faces):
    """按面掩码取子网格并保留 UV/材质（手动重映射，避免 trimesh 缓存错位）。"""
    f = np.asarray(mesh.faces)[keep_faces]
    if len(f) == 0:
        return mesh
    v = np.asarray(mesh.vertices, np.float64)
    vid = np.unique(f)
    remap = -np.ones(len(v), np.int64)
    remap[vid] = np.arange(len(vid))
    nv = v[vid]
    nf = remap[f]
    vis = None
    try:
        uv = np.asarray(mesh.visual.uv)[vid]
        from trimesh.visual.texture import TextureVisuals
        vis = TextureVisuals(uv=uv, material=mesh.visual.material)
    except Exception:
        vis = None
    return trimesh.Trimesh(vertices=nv, faces=nf, visual=vis, process=False)


def open_edges(mesh):
    try:
        if len(mesh.faces) == 0:
            return 0
        e = np.unique(mesh.edges_sorted, axis=0, return_counts=True)[1]
        return int((e == 1).sum())
    except Exception:
        return -1


def components(mesh):
    """按顶点连通性切连通块（不依赖 networkx）：返回 [(face_ids, verts_array)]。"""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    f = np.asarray(mesh.faces)
    v = np.asarray(mesh.vertices, np.float64)
    n = len(v)
    e = np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    g = coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), shape=(n, n))
    ncomp, lab = connected_components(g, directed=False)
    out = []
    for c in range(ncomp):
        fid = np.nonzero(lab[f[:, 0]] == c)[0]
        if len(fid) == 0:
            continue
        out.append((fid, v))
    return out, lab


def strip(mesh):
    """返回 (新mesh, 说明, 是否底部开口)。"""
    v = np.asarray(mesh.vertices, np.float64)
    lo, hi = float(v[:, 1].min()), float(v[:, 1].max())
    H = max(hi - lo, 1e-6)
    # 身体 XY 尺度（去掉最底 12% 后统计，避免被大底盘带偏）
    body = v[v[:, 1] > lo + 0.12 * H]
    bw = max(body[:, 0].max() - body[:, 0].min(), 1e-6)
    bd = max(body[:, 2].max() - body[:, 2].min(), 1e-6)

    comps, lab = components(mesh)
    notes = []
    cur = mesh
    if len(comps) > 1:
        drop = []
        for fid, _vv in comps:
            fsel = np.asarray(mesh.faces)[fid]
            pts = v[np.unique(fsel)]
            cb_min, cb_max = pts.min(0), pts.max(0)
            ch = cb_max[1] - cb_min[1]
            cw = cb_max[0] - cb_min[0]
            cd = cb_max[2] - cb_min[2]
            # 独立底座：整体高度很低、位于最底部、横向铺得比身体宽
            at_bottom = cb_max[1] <= lo + 0.22 * H
            if at_bottom and ch < 0.16 * H and (cw > 0.55 * bw or cd > 0.55 * bd):
                drop.append(fid)
        if drop:
            keep = np.ones(len(mesh.faces), bool)
            for fid in drop:
                keep[fid] = False
            nm = subset_mesh(mesh, keep)
            area = float(mesh.area_faces[np.concatenate(drop)].sum())
            notes.append('T1 删独立底座 %d 块(面积 %.0f)' % (len(drop), area))
            cur = nm
            v = np.asarray(cur.vertices, np.float64)
            lo, hi = float(v[:, 1].min()), float(v[:, 1].max())
            H = max(hi - lo, 1e-6)

    # T4：焊接式石座 —— 底部 22% 高度内找"水平面积尖峰"（座面），从座面整体上切
    v = np.asarray(cur.vertices, np.float64)
    f = np.asarray(cur.faces)
    fn = np.asarray(cur.face_normals)
    fc = v[f].mean(axis=1)
    harea = cur.area_faces.copy()
    band_hi = lo + 0.24 * H
    nb = 24
    edges = np.linspace(lo, band_hi, nb + 1)
    hsum = np.zeros(nb)
    horiz = np.abs(fn[:, 1]) > 0.72
    idx = np.clip(np.digitize(fc[:, 1], edges) - 1, 0, nb - 1)
    for i in range(nb):
        m = horiz & (idx == i)
        if m.any():
            hsum[i] = harea[m].sum()
    if hsum.max() > 0.045 * float(cur.area):
        bi = int(np.argmax(hsum))
        y_top = float((edges[bi] + edges[bi + 1]) * 0.5)
        rsel = np.hypot(fc[horiz & (idx == bi), 0], fc[horiz & (idx == bi), 2])
        wide = (np.percentile(rsel, 90) > 0.55 * bw) if len(rsel) else False
        if wide and y_top < lo + 0.18 * H:
            keepf = fc[:, 1] > y_top + 0.6
            nm = subset_mesh(cur, keepf)
            notes.append('T4 座面尖峰 y=%.1f 整体上切 %d 面' % (y_top, int((~keepf).sum())))
            cur = nm
            v = np.asarray(cur.vertices, np.float64)
            lo, hi = float(v[:, 1].min()), float(v[:, 1].max())
            H = max(hi - lo, 1e-6)

    # T5：鼓形/岩台石座 —— 底部半径剖面里找"比腿粗一圈"的层，整体上切
    vv = np.asarray(cur.vertices, np.float64)
    lo, hi = float(vv[:, 1].min()), float(vv[:, 1].max())
    H = max(hi - lo, 1e-6)
    rr = np.hypot(vv[:, 0], vv[:, 2])
    nb2 = 28
    ed = np.linspace(lo, lo + 0.16 * H, nb2 + 1)
    bi_idx = np.clip(np.digitize(vv[:, 1], ed) - 1, 0, nb2 - 1)
    rmax = np.zeros(nb2)
    for i in range(nb2):
        sel = bi_idx == i
        if sel.sum() >= 8:
            rmax[i] = np.percentile(rr[sel], 95)
    legs = rmax[int(nb2 * 0.55):]
    r_leg = float(np.median(legs[legs > 0])) if np.any(legs > 0) else 0.0
    if r_leg > 0:
        wide_bins = np.nonzero(rmax > 1.45 * r_leg)[0]
        if len(wide_bins):
            y_top = float(ed[wide_bins.max() + 1])
            if y_top > lo + 0.008 * H and y_top < lo + 0.13 * H:
                f2 = np.asarray(cur.faces)
                fc2 = np.asarray(cur.vertices, np.float64)[f2].mean(axis=1)
                keep2 = fc2 > y_top + 0.5
                if keep2.sum() > 0.5 * len(keep2):
                    nm = subset_mesh(cur, keep2)
                    holes = open_edges(nm) > open_edges(cur)
                    notes.append('T5 切鼓形底座 y<%.1f (%d 面)%s' % (
                        y_top, int((~keep2).sum()), '(底部开口)' if holes else ''))
                    cur = nm
                    vv = np.asarray(cur.vertices, np.float64)
                    lo, hi = float(vv[:, 1].min()), float(vv[:, 1].max())
                    H = max(hi - lo, 1e-6)

    # T2：残留的底部水平薄片
    v = np.asarray(cur.vertices, np.float64)
    f = np.asarray(cur.faces)
    fn = np.asarray(cur.face_normals)
    fc = v[f].mean(axis=1)
    cut = lo + 0.045 * H
    slab = (np.abs(fn[:, 1]) > 0.70) & (fc[:, 1] < cut)
    rad = np.hypot(fc[:, 0], fc[:, 2])
    vr = np.hypot(v[:, 0], v[:, 2])
    up = v[:, 1] > lo + 0.05 * H
    foot_r = np.percentile(vr[up], 88) if up.any() else 0.0
    slab = slab & (rad > max(foot_r * 0.75, 1e-6))
    if slab.sum() >= 30:
        nm = subset_mesh(cur, ~slab)
        holes = open_edges(nm) > open_edges(cur)
        notes.append('T2 删底部薄片 %d 面%s' % (int(slab.sum()),
                                            '(底部开口,朝下不可见)' if holes else ''))
        cur = nm
        return cur, ' + '.join(notes), holes

    if notes:
        return cur, ' + '.join(notes), False
    return cur, 'T0 无底座', False


def renormalize(mesh):
    v = np.asarray(mesh.vertices, np.float64)
    lo, hi = float(v[:, 1].min()), float(v[:, 1].max())
    H = max(hi - lo, 1e-6)
    s = TARGET_H / H
    mesh.apply_scale(s)
    v = np.asarray(mesh.vertices, np.float64)
    c = (v.min(0) + v.max(0)) * 0.5
    mesh.apply_translation([-c[0], -v[:, 1].min(), -c[2]])
    return mesh


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--dry-run', action='store_true')
    args = ap.parse_args()
    rows = []
    for slug in SLUGS:
        p = chosen_glb(slug)
        if not p:
            rows.append((slug, '缺模型', '', '', ''))
            continue
        m = trimesh.load(p, force='mesh')
        h0 = float(m.bounds[1][1] - m.bounds[0][1])
        oe0 = open_edges(m)
        nm, note, holes = strip(m)
        oe1 = open_edges(nm)
        nm = renormalize(nm)
        h1 = float(nm.bounds[1][1] - nm.bounds[0][1])
        nv = len(nm.vertices)
        rows.append((slug, note, '%.1f->%.1f' % (h0, h1),
                     'faces=%d open %d->%d' % (len(nm.faces), oe0, oe1),
                     'verts=%d' % nv))
        if args.apply:
            os.makedirs(BACKUP, exist_ok=True)
            dst = os.path.join(BACKUP, os.path.basename(p))
            if not os.path.exists(dst):
                shutil.copy2(p, dst)
            raw = nm.export(file_type='glb')
            with open(p, 'wb') as fh:
                fh.write(raw)
    print('%-14s %-46s %-14s %-26s %s' % ('slug', '结论', '高度', '面/开口边', '顶点'))
    for r in rows:
        print('%-14s %-46s %-14s %-26s %s' % r)
    if args.apply:
        print('\n已写回 %d 件，备份目录 %s' % (len(rows), BACKUP))
        print('下一步：godot --headless --import 后再出图')


if __name__ == '__main__':
    main()
