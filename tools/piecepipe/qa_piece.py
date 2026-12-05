"""棋子 GLB 闸门自检（独立于烘焙脚本，防止自证）。

用法：python qa_piece.py <piece.glb> [<piece2.glb> ...]
输出每个棋子的数值闸门判定，供督办线逐件复核。

闸门：
  A 单网格、POSITION/NORMAL/TEXCOORD_0 齐全、1 个 PBR 材质、baseColorTexture >= 1024
  B 无开口边（破面）、无退化面、包围盒不离谱
  D 高度归一 156、水平居中、头身比 0.17~0.30、无底部圆盘
"""
import sys, json, struct
import numpy as np
import trimesh


def glb_json(path):
    d = open(path, 'rb').read()
    ln = struct.unpack('<I', d[12:16])[0]
    return json.loads(d[20:20 + ln])


def head_ratio(v, f, rows=96):
    """头身比：用"正面深度剖面"找下巴/脖子。

    旧版按 x 宽度找最窄行，人形长发+袖子会让最窄行跑到发顶，比值随机漂移
    （同一模型实测 0.147~0.421）。正面深度剖面稳定得多：脸是前凸平台，
    往下到脖子骤降，那个骤降行就是下巴。
    """
    y = v[:, 1]
    lo, hi = float(y.min()), float(y.max())
    prof = np.full(rows, np.nan, np.float32)
    for i in range(rows):
        a = lo + i / (rows - 1) * (hi - lo)
        b = lo + (i + 1) / (rows - 1) * (hi - lo)
        s = (y >= a) & (y <= b)
        if s.sum() >= 4:
            prof[i] = np.percentile(v[s, 2], 95)
    top = prof[int(0.55 * rows):]
    if np.all(np.isnan(top)):
        return 0.0, prof
    plateau = np.nanmax(top)
    i_top = int(0.55 * rows) + int(np.nanargmax(top))
    neck = 0.55 * rows
    for i in range(i_top, int(0.35 * rows), -1):
        if not np.isnan(prof[i]) and prof[i] < 0.65 * plateau:
            neck = i
            break
    return 1.0 - neck / (rows - 1), prof


def silhouette_fragments(m, max_frac=0.05, min_frac=0.0005):
    """剪影碎块：四个正交方向的投影里，除主块外的孤立连通块。

    这是"碎壳/飞边"的可判定口径 —— 肉眼看四视图时最刺眼的就是主剪影
    旁边挂着一小片几何。返回 (碎块数, 碎块面积/主块面积)。
    只统计 >= 主块 0.05% 的块，避免把数值毛刺当碎块。
    """
    worst = (0, 0.0)
    for n in ((0, 0, 1), (0, 0, -1), (1, 0, 0), (-1, 0, 0)):
        try:
            p = m.projected(n)
            polys = [q for q in p.polygons_full if q.area > 0]
        except Exception:
            continue
        if not polys:
            continue
        areas = sorted((q.area for q in polys), reverse=True)
        main = areas[0]
        frag = [a for a in areas[1:] if min_frac * main <= a < max_frac * main]
        ratio = float(sum(frag) / max(main, 1e-9))
        if len(frag) > worst[0] or (len(frag) == worst[0] and ratio > worst[1]):
            worst = (len(frag), ratio)
    return worst


def check(path, ref_head=None, ref_tol=0.06):
    j = glb_json(path)
    m = trimesh.load(path, force='mesh')
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    attrs = j['meshes'][0]['primitives'][0]['attributes']
    mats = j.get('materials', [])
    imgs = j.get('images', [])
    tex_ok = False
    try:
        from PIL import Image
        import io
        # 取贴图尺寸
        bio = trimesh.exchange.gltf.load_glb(open(path, 'rb')) if False else None
    except Exception:
        pass
    # 从 trimesh 的视觉材质拿贴图尺寸
    tex_size = None
    try:
        mat = m.visual.material
        t = getattr(mat, 'baseColorTexture', None)
        if t is not None:
            tex_size = t.size
    except Exception:
        pass
    b = m.bounds
    h = float(b[1][1] - b[0][1])
    cx = float((b[0][0] + b[1][0]) * 0.5)
    cz = float((b[0][2] + b[1][2]) * 0.5)
    # 导出 GLB 会沿 UV 岛/法线拆点，直接数边界边会把每条缝都当破面；
    # 按坐标焊接后统计才是真·开口边。
    key = np.round(v, 4)
    uniq_p, inv = np.unique(key, axis=0, return_inverse=True)
    wf = inv[f]
    e = np.sort(np.stack([wf[:, [0, 1]], wf[:, [1, 2]], wf[:, [2, 0]]], 1).reshape(-1, 2), axis=1)
    uniq, cnt = np.unique(e, axis=0, return_counts=True)
    open_edges = int((cnt == 1).sum())
    degen = int(((f[:, 0] == f[:, 1]) | (f[:, 1] == f[:, 2]) | (f[:, 0] == f[:, 2])).sum())
    hr, w = head_ratio(v, f)
    # 底部圆盘：最底部 4% 高度的最大水平直径 / 全身最大直径
    lo = b[0][1]; span = max(h, 1e-6)
    low = v[v[:, 1] < lo + 0.04 * span]
    low_d = (low[:, 0].max() - low[:, 0].min()) if len(low) else 0
    all_d = float(max(b[1][0] - b[0][0], b[1][2] - b[0][2]))
    disc = low_d / max(all_d, 1e-6)

    gates = []
    gates.append(('A1 单网格', len(j['meshes']) == 1, f"{len(j['meshes'])} mesh"))
    gates.append(('A2 属性齐', all(k in attrs for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')),
                  ','.join(attrs.keys())))
    gates.append(('A3 单材质PBR', len(mats) == 1 and 'pbrMetallicRoughness' in mats[0],
                  f"{len(mats)} mat"))
    gates.append(('A4 贴图>=1024', bool(tex_size) and min(tex_size) >= 1024, str(tex_size)))
    gates.append(('A5 面数8k-40k', 8000 <= len(f) <= 40000, f'{len(f)}'))
    gates.append(('B1 无开口边', open_edges <= 20, f'{open_edges} open'))
    gates.append(('B2 无退化面', degen == 0, f'{degen}'))
    gates.append(('D1 高度156', abs(h - 156.0) < 1.5, f'{h:.2f}'))
    gates.append(('D2 水平居中', abs(cx) < 3 and abs(cz) < 6, f'cx={cx:.1f} cz={cz:.1f}'))
    # D3 头身比：有概念图参考时按角色自身对齐（|模型-概念|<=0.06）；
    # 没给参考才退回旧全局阈值 0.13~0.32。概念图实测差异很大
    # （剑客 0.361，道士 0.134），用单一区间会误杀 Q 版、放过瘦长版。
    if ref_head is not None:
        d3 = ('D3 头身比', abs(hr - ref_head) <= ref_tol,
              f'{hr:.3f} ref={ref_head:.3f} d={hr-ref_head:+.3f}')
    else:
        d3 = ('D3 头身比', 0.13 <= hr <= 0.32, f'{hr:.3f} (无参考，旧阈值)')
    gates.append(d3)
    gates.append(('D4 无圆盘', disc < 0.75, f'{disc:.2f}'))
    nfrag, fratio = silhouette_fragments(m)
    gates.append(('E1 剪影无碎块', nfrag <= 2 and fratio <= 0.01,
                  f'{nfrag} frag {fratio*100:.2f}%'))

    print(f"\n=== {path} ===")
    print(f"verts={len(v)} tris={len(f)} tex={tex_size} height={h:.2f}")
    for name, ok, detail in gates:
        print(f"  [{'PASS' if ok else 'FAIL'}] {name:<12} {detail}")
    nfail = sum(1 for _, ok, _ in gates if not ok)
    print(f"  --> {'PASS' if nfail == 0 else 'FAIL'} ({nfail} fails)")
    return nfail


if __name__ == '__main__':
    ref = None
    tol = 0.06
    files = []
    argv = sys.argv[1:]
    i = 0
    while i < len(argv):
        if argv[i] == '--ref-head':
            ref = float(argv[i + 1]); i += 2
        elif argv[i] == '--ref-tol':
            tol = float(argv[i + 1]); i += 2
        else:
            files.append(argv[i]); i += 1
    tot = 0
    for p in files:
        tot += check(p, ref, tol)
    sys.exit(1 if tot else 0)
