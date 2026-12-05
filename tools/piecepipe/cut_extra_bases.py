# -*- coding: utf-8 -*-
"""第二批去底座：按实测剖面把剩余石台/薄底盘整体切掉。

上一轮 strip_bases_all.py 的 T1/T2 只删掉了底座底部的水平薄片，侧壁和
"脚下薄圆盘"仍在，出图能看到座子。这里改为：对每件手工确认过的 y_cut
（占全高比例，从正视图+半径剖面定），把所有"接触 y_cut 以下"的面全部删掉，
再把脚底落到 y=0、整体高度归一到 156。

y_cut 表来自实拍剖面（见 tmp/profile.py 输出）与底部特写人工确认：
  nvjiang 0-16% 为雕花石鼓   danshi 0-13% 石座   yueshi 0-8% 石鼓
  yingwei 0-11% 石座         yulong 0-18% 石座   clay_mage 0-10% 石座
  clay_mech 0-8% 残座        clay_alchemist 0-6% 石座  clay_dragoon 0-3% 薄盘
  clay_king/clay_valkyrie 0-3% 脚下薄圆盘  diwang 0-2% 地台薄盘
  daoshi 0-2% 脚下薄金盘；gongshou 无底座，不动。

用法：
  python tools\\piecepipe\\cut_extra_bases.py --apply
"""
import argparse
import os
import shutil

import numpy as np
import trimesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PIECES = os.path.join(ROOT, 'assets', 'pieces')
BACKUP = r'G:\AI\piece_backup_pre_fix\cut_extra'
TARGET_H = 156.0

CUT = {
    'diwang': 0.022,
    'nvjiang': 0.170,
    'danshi': 0.140,
    'yueshi': 0.098,
    'yingwei': 0.128,
    'yulong': 0.188,
    'clay_mage': 0.118,
    # 以下三件为第二轮补切：第一刀后脚下仍留一圈水平台面
    'clay_king': 0.048,
    'clay_valkyrie': 0.052,
    'clay_mech': 0.092,
    'clay_alchemist': 0.068,
    'clay_dragoon': 0.022,
    'daoshi': 0.020,
}
NAMES = {
    'diwang': '帝王', 'nvjiang': '女将', 'danshi': '丹士', 'yueshi': '乐师',
    'yingwei': '影卫', 'yulong': '御龙', 'clay_mage': '法师',
    'clay_king': '国王', 'clay_valkyrie': '女武神', 'clay_mech': '机械兵',
    'clay_alchemist': '炼金术士', 'clay_dragoon': '龙骑士',
}


def load_mesh(slug):
    base = os.path.join(PIECES, slug, 'gen')
    for n in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
              'final_%s_ai3d.glb' % slug):
        p = os.path.join(base, n)
        if os.path.exists(p):
            return p, trimesh.load(p, force='mesh')
    return None, None


def subset_mesh(mesh, keep_faces):
    f = np.asarray(mesh.faces)[keep_faces]
    v = np.asarray(mesh.vertices, np.float64)
    vid = np.unique(f)
    remap = -np.ones(len(v), np.int64)
    remap[vid] = np.arange(len(vid))
    vis = None
    try:
        uv = np.asarray(mesh.visual.uv)[vid]
        from trimesh.visual.texture import TextureVisuals
        vis = TextureVisuals(uv=uv, material=mesh.visual.material)
    except Exception:
        vis = None
    return trimesh.Trimesh(vertices=v[vid], faces=remap[f], visual=vis, process=False)


def renormalize(mesh):
    v = np.asarray(mesh.vertices, np.float64)
    H = max(float(v[:, 1].max() - v[:, 1].min()), 1e-6)
    mesh.apply_scale(TARGET_H / H)
    v = np.asarray(mesh.vertices, np.float64)
    c = (v.min(0) + v.max(0)) * 0.5
    mesh.apply_translation([-c[0], -v[:, 1].min(), -c[2]])
    return mesh


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--only', default='')
    ap.add_argument('--factor', type=float, default=1.0)
    args = ap.parse_args()
    only = set(x for x in args.only.split(',') if x)
    rows = []
    for slug, frac in CUT.items():
        if only and slug not in only:
            continue
        p, m = load_mesh(slug)
        if m is None:
            rows.append((slug, NAMES.get(slug, ''), '缺模型', '', ''))
            continue
        v = np.asarray(m.vertices, np.float64)
        lo, hi = float(v[:, 1].min()), float(v[:, 1].max())
        H = hi - lo
        yc = lo + frac * H * args.factor
        f = np.asarray(m.faces)
        fc = v[f].mean(axis=1)
        fmin = v[f][:, :, 1].min(axis=1)
        cut = (fc[:, 1] < yc) | (fmin < yc - 1.2)
        if cut.sum() == 0:
            rows.append((slug, NAMES.get(slug, ''), 'y_cut 下无面', '', ''))
            continue
        nm = subset_mesh(m, ~cut)
        if len(nm.faces) == 0:
            rows.append((slug, NAMES.get(slug, ''), '切空了，跳过', '', ''))
            continue
        nm = renormalize(nm)
        b = nm.bounds
        rows.append((slug, NAMES.get(slug, ''),
                     'y_cut=%.1f(%.1f%%) 删%d面' % (yc - lo, frac * 100, int(cut.sum())),
                     'h=%.0f y=[%.1f,%.1f]' % (b[1][1] - b[0][1], b[0][1], b[1][1]),
                     'f=%d v=%d' % (len(nm.faces), len(nm.vertices))))
        if args.apply:
            os.makedirs(BACKUP, exist_ok=True)
            dst = os.path.join(BACKUP, os.path.basename(p))
            if not os.path.exists(dst):
                shutil.copy2(p, dst)
            with open(p, 'wb') as fh:
                fh.write(nm.export(file_type='glb'))
        else:
            nm.export(os.path.join(r'G:\TraeProfiles\tmp', 'cut_%s.glb' % slug))
    print('%-16s %-8s %-30s %-28s %s' % ('slug', '名称', '切割', '尺寸', '面/点'))
    for r in rows:
        print('%-16s %-8s %-30s %-28s %s' % r)
    if args.apply:
        print('\n已写回，备份 %s' % BACKUP)


if __name__ == '__main__':
    main()
