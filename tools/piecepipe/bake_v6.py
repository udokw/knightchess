"""棋子 3D 资产统一工序 v9（权威版，唯一入口）。

产出：带真 UV 贴图的单个 GLB（NORMAL + TEXCOORD_0 + baseColorTexture），
      棋子自身不含底座，供 Arena 统一提供底座。

为什么不逐法线选视图：法线朝 ±X 的 texel 对 front/back 权重都为 0，
      会掉进兜底通道产生斑块。投影烘焙的正确做法是按"点在哪个半空间"分派：
      前半球用正视投影，后半球用背视投影，中间按深度线性过渡。

为什么不用圆柱展开：人形双臂下垂时手臂与躯干在方位角重叠，
      圆柱 UV 会让两者抢同一 texel -> 贴图互相污染（实测横条、双影、白斑）。

工序：
  1. 载入 HY3D 网格 -> 去碎块/尖刺 -> 归一 156u -> 减面 -> 法线统一
  2. xatlas 展开真 UV（无重叠），逐岛外扩填色抑制双线性溢色
  3. UV 光栅化得到每 texel 的三维位置与法线
  4. 前/后视投影：逐高度把模型剪影宽度归一化对齐到图内剪影宽度
  5. 补洞 + 三维距离感知的保边平滑
  6. 导出 PBR GLB（metallic 0、roughness 0.9）

用法（24 角色统一口径，改动须经督办线）：
  python bake_v6.py --mesh in.glb --front f.png --back b.png --left l.png --right r.png
                    --out assets/pieces/<id>/gen/final_<id>.glb
                    --tex 2048 --tri 30000 --face-z 1 --row-norm --mirror --fill
                    --head 1.25 --strip-base

朝向约定（全角色一视同仁，不要单角色特判）：
  实测 HY3D 输出网格的正面朝 +Z（脚趾/鼻尖/前襟都朝 +Z），因此 front 相机
  取 +Z、face-z 取 +1；引擎默认相机也在 +Z，PIECE_YAW_FIX=0 不需要额外旋转。
  早期误设 --face-z -1 会把正视贴到后脑，正面只剩低分辨率背视图 —— 白板脸。
  若某批源网格朝向不同，先量脚趾方向，再改这一个参数与 Arena 常量。
"""
import argparse, os, time
import numpy as np
import trimesh
import xatlas
from PIL import Image


# ---------------------------------------------------------------- 基础 IO

def load_rgb(path):
    return np.asarray(Image.open(path).convert('RGB'), np.float32) / 255.0


def load_view(path, thresh=0.10):
    """载入环绕图：有 alpha 就用 alpha 当前景，否则按背景色差值推断。

    黑发与深色底色的色差很小，用颜色阈值会把头发挖掉，逐行宽度随之塌缩。
    """
    im = Image.open(path)
    arr = np.asarray(im.convert('RGB'), np.float32) / 255.0
    if im.mode in ('RGBA', 'LA') or 'transparency' in im.info:
        fg = np.asarray(im.convert('RGBA'), np.uint8)[..., 3] > 127
    else:
        h, w, _ = arr.shape
        bg = np.median(np.concatenate([arr[0], arr[-1], arr[:, 0], arr[:, -1]]), axis=0)
        fg = np.linalg.norm(arr - bg, axis=-1) > thresh
    rows = np.where(fg.any(axis=1))[0]
    cols = np.where(fg.any(axis=0))[0]
    if len(rows) == 0 or len(cols) == 0:
        vb = (0.0, 1.0, 0.0, 1.0)
    else:
        h, w = fg.shape
        vb = (cols[0] / (w - 1), cols[-1] / (w - 1),
              rows[0] / (h - 1), rows[-1] / (h - 1))
    # 剪影一圈白边来自源图的抗锯齿过渡像素（半透明、RGB 偏白）。
    # 先把前景内缩 3px 得到"实心区"，颜色只从实心区取，再用最近邻把整张图回填，
    # 等价于"腐蚀后 3px 颜色外扩"：剪影 texel 采到的是内部颜色，不会镶白边。
    from scipy import ndimage as ndi
    # 只修"近白像素"，整体不位移：剪影抗锯齿白边/发丝白高光都是近白，
    # 把它们换成内缩 3px 实心区里最近的颜色；裙摆等本来就是白的区域换完仍是白，
    # 靴子/绑带这些深色细节完全不受影响（整张图做腐蚀会把它们的颜色采错）。
    # BAKE_LEGACY_EDGE=1 关闭"近白替换"，回到 fix8 的边缘处理（用于保全备胎版本）
    legacy = os.environ.get('BAKE_LEGACY_EDGE') == '1'
    core = fg
    if not legacy and fg.any():
        core = ndi.binary_erosion(fg, iterations=3)
        if not core.any():
            core = fg
    if not core.all():
        ind = ndi.distance_transform_edt(~core, return_distances=False,
                                         return_indices=True)
        soft = arr[tuple(ind)]
        if legacy:
            arr = soft            # fix8：整张回填，不做近白判定
        else:
            lum = arr[..., 0] * 0.30 + arr[..., 1] * 0.59 + arr[..., 2] * 0.11
            near_white = (lum > 0.80)[..., None]
            arr = np.where(near_white, soft, arr)
    return arr, fg, vb


def view_bbox(arr, thresh=0.10):
    h, w, _ = arr.shape
    bg = np.median(np.concatenate([arr[0], arr[-1], arr[:, 0], arr[:, -1]]), axis=0)
    fg = np.linalg.norm(arr - bg, axis=-1) > thresh
    rows = np.where(fg.any(axis=1))[0]
    cols = np.where(fg.any(axis=0))[0]
    if len(rows) == 0 or len(cols) == 0:
        return fg, (0.0, 1.0, 0.0, 1.0)
    return fg, (cols[0] / (w - 1), cols[-1] / (w - 1),
                rows[0] / (h - 1), rows[-1] / (h - 1))


def mask_rows(fg, v0, v1, n=96):
    """按行统计前景中心与半宽（图像宽度归一化），行范围限定在角色包围盒内。

    中心和半宽都做跨行平滑：剑/马尾会让某几行的剪影突然外扩，
    不平滑的话逐行归一会在躯干上拉出横向花斑。
    """
    h, w = fg.shape
    uc = np.zeros(n, np.float32); uh = np.zeros(n, np.float32)
    for i in range(n):
        y = int(round((v0 + i / max(n - 1, 1) * (v1 - v0)) * (h - 1)))
        y = min(max(y, 0), h - 1)
        xs = np.where(fg[y])[0]
        if len(xs) == 0:
            uc[i], uh[i] = 0.5, 1e-4
        else:
            # 中位数抗离群（剑刃）比 min/max 中点稳
            uc[i] = float(np.median(xs)) / (w - 1)
            uh[i] = max(0.5 * float(np.percentile(xs, 90) - np.percentile(xs, 10)) / (w - 1), 1e-4)
    k = np.array([1, 2, 3, 2, 1], np.float32); k /= k.sum()
    for a in (uc, uh):
        pad = np.pad(a, 2, mode='edge')
        a[:] = np.convolve(pad, k, mode='valid')
    return uc, uh


# ---------------------------------------------------------------- 网格清理

def orient_upright(m):
    b = m.bounds; s = b[1] - b[0]
    if s[2] > s[1] * 1.8:
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi * 0.5, [1, 0, 0]))
    return m


def drop_debris(m, min_area_frac=0.02, min_height_frac=0.22):
    try:
        comps = m.split(only_watertight=False)
    except Exception:
        return m
    if len(comps) <= 1:
        return m
    H = float(m.bounds[1][1] - m.bounds[0][1])
    total = float(np.sum([c.area for c in comps]))
    keep = []
    for c in comps:
        h = float(c.bounds[1][1] - c.bounds[0][1])
        if c.area / max(total, 1e-9) >= min_area_frac or h >= min_height_frac * H:
            keep.append(c)
    if not keep:
        return m
    return keep[0] if len(keep) == 1 else trimesh.util.concatenate(keep)


def clamp_outliers(m, lo=2, hi=98, pad=0.16):
    v = np.asarray(m.vertices)
    fc = v[np.asarray(m.faces)].mean(axis=1)
    keep = np.ones(len(fc), bool)
    for ax in range(3):
        a, b = np.percentile(fc[:, ax], lo), np.percentile(fc[:, ax], hi)
        p = pad * max(b - a, 1e-6)
        keep &= (fc[:, ax] > a - p) & (fc[:, ax] < b + p)
    if keep.sum() < 200:
        return m
    nm = m.copy(); nm.update_faces(keep); nm.remove_unreferenced_vertices()
    return drop_debris(nm)


def strip_base(m):
    """去掉脚下残留的圆盘/石座。

    HY3D 有时把概念图的底座一起重建出来，表现为最底部一段突然很宽。
    判据：底部 3% 的行宽 > 2.2 倍"脚踝带"行宽，且 > 全身最大宽度的 45%。
    """
    v = np.asarray(m.vertices, np.float64)
    y = v[:, 1]
    lo, hi = float(y.min()), float(y.max())
    H = max(hi - lo, 1e-6)
    n = 40
    w = np.zeros(n, np.float32)
    for i in range(n):
        a = lo + i / (n - 1) * H; b = lo + (i + 1) / (n - 1) * H
        s = (y >= a) & (y < b)
        if s.sum() >= 3:
            w[i] = np.percentile(v[s, 0], 98) - np.percentile(v[s, 0], 2)
    if w.max() <= 0:
        return m
    w_bot = float(np.median(w[:2]))
    w_ankle = float(np.median(w[3:8])) if w[3:8].max() > 0 else float(w.max())
    if w_bot < 2.2 * max(w_ankle, 1e-6) or w_bot < 0.45 * float(w.max()):
        return m
    # 找到宽度回落到脚踝量级的第一行，作为切割高度
    cut = None
    for i in range(2, n):
        if w[i] < 1.6 * max(w_ankle, 1e-6):
            cut = lo + i / (n - 1) * H
            break
    if cut is None:
        return m
    fc = v[np.asarray(m.faces)].mean(axis=1)
    keep = fc[:, 1] > cut
    if keep.sum() < len(keep) * 0.5:
        return m
    nm = m.copy(); nm.update_faces(keep); nm.remove_unreferenced_vertices()
    print(f'[v9] strip_base cut={cut:.1f} (w_bot={w_bot:.1f} ankle={w_ankle:.1f})', flush=True)
    return drop_debris(nm)


def auto_neck(m, n=96):
    """按顶点行宽自动找脖子高度（0..1），避免每个角色手填。"""
    v = np.asarray(m.vertices, np.float64)
    y = v[:, 1]
    lo, hi = float(y.min()), float(y.max())
    hw = np.zeros(n, np.float32)
    for i in range(n):
        a = lo + i / (n - 1) * (hi - lo); b = lo + (i + 1) / (n - 1) * (hi - lo)
        s = (y >= a) & (y <= b)
        if s.sum() >= 4:
            hw[i] = np.percentile(v[s, 0], 98) - np.percentile(v[s, 0], 2)
    return neck_model(hw)


def head_scale(m, neck, k, band=0.06):
    """把头部整体放大到 k 倍（以脖子为基准，跨 band 平滑过渡）。

    单图重建的头偏小，概念图是 Q 版大头；不放大时头身比只有 0.15，
    与概念图 0.25 差太远。
    """
    v = np.asarray(m.vertices, np.float64)
    H = float(v[:, 1].max() - v[:, 1].min())
    yn = float(v[:, 1].min()) + neck * H
    t = np.clip((v[:, 1] - (yn - band * H)) / (2.0 * band * H), 0, 1)
    t = t * t * (3 - 2 * t)
    s = 1.0 + (k - 1.0) * t
    zc = float(np.median(v[v[:, 1] > yn, 2])) if np.any(v[:, 1] > yn) else 0.0
    c = np.array([0.0, yn, zc])
    v = c + (v - c) * s[:, None]
    m.vertices = v
    return m


def squeeze_head_z(m, neck, k=0.87, ramp=0.30):
    """把整头沿 z 向收窄，不动高度、不动头身比。

    从脖子往上按 ramp*头高 平滑过渡到 k 倍，避免脖子处出现台阶。
    """
    v = np.asarray(m.vertices, np.float64).copy()
    y0, y1 = float(v[:, 1].min()), float(v[:, 1].max())
    H = max(y1 - y0, 1e-6)
    yn = y0 + neck * H
    head_h = max(y1 - yn, 1e-6)
    sel = v[:, 1] > yn
    zc = float(v[sel, 2].mean()) if sel.any() else 0.0
    t = np.clip((v[:, 1] - yn) / (ramp * head_h), 0, 1)
    s = 1.0 + (k - 1.0) * t
    v[:, 2] = zc + (v[:, 2] - zc) * s
    m.vertices = v
    return m


def normalize(m, target_h=156.0):
    b = m.bounds; s = target_h / max(b[1][1] - b[0][1], 1e-6)
    m.apply_scale(s); b = m.bounds
    c = (b[0] + b[1]) * 0.5
    m.apply_translation([-c[0], -b[0][1], -c[2]])
    return m


def close_holes(m, passes=3, maxhole=5000):
    """pymeshlab 封洞：比 trimesh.fill_holes 能处理非简单环，减面后的小洞也能补。"""
    import pymeshlab as ml
    import tempfile
    p = os.path.join(tempfile.gettempdir(), '_bake_close.ply')
    for _ in range(passes):
        m.export(p)
        ms = ml.MeshSet()
        ms.load_new_mesh(p)
        try:
            ms.meshing_close_holes(maxholesize=maxhole)
        except Exception:
            # 有非流形边时 pymeshlab 直接拒绝；退回当前网格，交给外层兜底
            break
        ms.save_current_mesh(p)
        m = trimesh.load(p, force='mesh')
        m.merge_vertices()
        e = np.unique(m.edges_sorted, axis=0, return_counts=True)[1]
        if int((e == 1).sum()) <= 3:
            break
    return m


def clean_shells(m, thin=0.0045, opp=-0.55, tiny_frac=0.004, height_frac=0.03):
    """几何清理：删"两片面几乎重合"的鳍片 + 极小连通块，保住真实衣摆薄边。

    单图重建的薄壳（披风/袖口/发绺）在 30k 抽面后常坍成零厚度的双层片：
    两层几乎贴合、法线相反，渲染出来就是剪影上的碎白薄片和侧视重影。
    判据刻意收得很窄——只有"法线相反 + 间距 < 0.45% 身高 + 沿法线几乎无偏移"
    才算鳍片（真实衣摆有实厚，≥1.5 单位，不会被判中）。
    每对只删朝内的一片，保留朝外的一片；删出来的开口交给后面的封洞处理。
    """
    if len(m.faces) == 0:
        return m
    from scipy.spatial import cKDTree
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces)
    H = float(v[:, 1].max() - v[:, 1].min())
    r = max(thin * H, 1e-4)
    c = v[f].mean(axis=1)
    n = np.asarray(m.face_normals if m.face_normals is not None else
                   np.zeros_like(c), np.float64)
    com = v.mean(axis=0)

    tree = cKDTree(c)
    pairs = tree.query_pairs(r, output_type='ndarray')
    drop = np.zeros(len(f), bool)
    if len(pairs):
        i, j = pairs[:, 0], pairs[:, 1]
        ni, nj = n[i], n[j]
        d = c[j] - c[i]
        co = (ni * nj).sum(1)
        off_i = np.abs((d * ni).sum(1))
        off_j = np.abs((d * nj).sum(1))
        fin = (co < opp) & (off_i < 0.35 * r) & (off_j < 0.35 * r)
        # 头部（上 25%）一律不删：脸/刘海本身就是贴合的双层壳，
        # 删掉它会让"最前表面"翻到后脑，脸直接长到后脑勺上。
        y_lim = float(v[:, 1].min()) + 0.75 * H
        fin &= (c[i][:, 1] < y_lim) & (c[j][:, 1] < y_lim)
        # 只清"碎壳"：两片都得是小面，成片的真衣摆/袖口不动
        fa = np.asarray(m.area_faces, np.float64)
        small = fa < 0.0025 * float(fa.sum())
        fin &= small[i] & small[j]
        i, j = i[fin], j[fin]
        # 朝外程度：法线与"片心指向模型质心"的夹角越大越朝外
        oi = ((c[i] - com) * n[i]).sum(1)
        oj = ((c[j] - com) * n[j]).sum(1)
        drop[np.where(oi < oj, i, j)] = True
    n_fin = int(drop.sum())

    keep = ~drop
    m2 = trimesh.Trimesh(vertices=v, faces=f[keep], process=False)
    m2.remove_unreferenced_vertices()
    # 极小连通块（碎壳/断发）直接删：按共享顶点求连通分量
    n_tiny = 0
    if len(m2.faces):
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import connected_components
        fv = np.asarray(m2.faces)
        nv = len(m2.vertices)
        rr = np.concatenate([fv[:, 0], fv[:, 1], fv[:, 2]])
        cc = np.concatenate([fv[:, 1], fv[:, 2], fv[:, 0]])
        g = coo_matrix((np.ones(len(rr), np.float32), (rr, cc)), shape=(nv, nv))
        _, lab_v = connected_components(g, directed=False)
        lab_f = lab_v[fv[:, 0]]
        tot = float(len(fv))
        dead = np.zeros(len(fv), bool)
        for cl in np.unique(lab_f):
            sel = lab_f == cl
            if sel.sum() >= tiny_frac * tot:
                continue
            yy = m2.vertices[fv[sel], 1]
            if float(yy.max() - yy.min()) < height_frac * H:
                dead |= sel
                n_tiny += int(sel.sum())
        if n_tiny:
            m2 = trimesh.Trimesh(vertices=np.asarray(m2.vertices),
                                 faces=fv[~dead], process=False)
            m2.remove_unreferenced_vertices()
    if n_fin or n_tiny:
        print(f'[v9] clean_shells fin={n_fin} tiny={n_tiny} '
              f'faces {len(f)}->{len(m2.faces)}', flush=True)
    return m2


def fan_fill_holes(m, min_loop=3):
    """把网格所有边界环用"质心扇形"封死（比 trimesh.fill_holes 稳）。

    删鳍/抽面后留下的小洞多为非简单环，pymeshlab 在这种网格上会直接崩，
    trimesh 也只处理简单环。这里按边界边逐环走一圈、加一个质心顶点扇接，
    任何环都能收口，代价是极小洞的法线略糙——156 高的棋子上看不出来。
    """
    v = np.asarray(m.vertices, np.float64)
    f = np.asarray(m.faces, np.int64)
    if len(f) == 0:
        return m
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    uniq, cnt = np.unique(e, axis=0, return_counts=True)
    bnd = uniq[cnt == 1]
    if len(bnd) == 0:
        return m
    # 邻接：顶点 -> 边界边索引
    from collections import defaultdict
    adj = defaultdict(list)
    for i, (a, b) in enumerate(bnd):
        adj[int(a)].append(i); adj[int(b)].append(i)
    used = np.zeros(len(bnd), bool)
    new_v = [v]
    new_f = [f]
    nv = len(v)
    for i in range(len(bnd)):
        if used[i]:
            continue
        a, b = int(bnd[i][0]), int(bnd[i][1])
        used[i] = True
        loop = [a, b]
        cur = b
        ok = True
        while cur != a:
            nxt = None
            for j in adj[cur]:
                if used[j]:
                    continue
                p, q = int(bnd[j][0]), int(bnd[j][1])
                nxt = q if p == cur else p
                used[j] = True
                break
            if nxt is None:
                ok = False
                break
            loop.append(nxt)
            cur = nxt
        if not ok or len(loop) < min_loop:
            continue
        c = v[np.asarray(loop)].mean(axis=0)
        new_v.append(c[None, :])
        ci = nv; nv += 1
        for k in range(len(loop)):
            new_f.append(np.array([[loop[k], loop[(k + 1) % len(loop)], ci]], np.int64))
    if nv == len(v):
        return m
    out = trimesh.Trimesh(vertices=np.vstack(new_v), faces=np.vstack(new_f), process=False)
    out.remove_unreferenced_vertices()
    return out


def decimate(m, target):
    if len(m.faces) <= target:
        return m
    import open3d as o3d
    om = o3d.geometry.TriangleMesh(
        o3d.utility.Vector3dVector(np.asarray(m.vertices)),
        o3d.utility.Vector3iVector(np.asarray(m.faces)))
    om.compute_vertex_normals()
    d = om.simplify_quadric_decimation(target_number_of_triangles=int(target))
    d.remove_degenerate_triangles(); d.remove_duplicated_vertices()
    d.remove_duplicated_triangles(); d.remove_unreferenced_vertices()
    return trimesh.Trimesh(vertices=np.asarray(d.vertices), faces=np.asarray(d.triangles),
                           process=False)


# ---------------------------------------------------------------- UV 光栅化

def rasterize_uv(vertices, vnormals, uvs, faces, tex):
    pos = np.zeros((tex, tex, 3), np.float32)
    nrm = np.zeros((tex, tex, 3), np.float32)
    mask = np.zeros((tex, tex), np.uint8)
    v = np.asarray(vertices, np.float64)
    vn = np.asarray(vnormals, np.float64)
    uv = np.asarray(uvs, np.float64) * (tex - 1)
    f = np.asarray(faces, np.int64)
    tri_p = v[f]; tri_n = vn[f]; tri_uv = uv[f]

    for i in range(len(f)):
        a, b, c = tri_uv[i]
        x0 = max(int(np.floor(min(a[0], b[0], c[0]))), 0)
        x1 = min(int(np.ceil(max(a[0], b[0], c[0]))), tex - 1)
        y0 = max(int(np.floor(min(a[1], b[1], c[1]))), 0)
        y1 = min(int(np.ceil(max(a[1], b[1], c[1]))), tex - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs = np.arange(x0, x1 + 1) + 0.5; ys = np.arange(y0, y1 + 1) + 0.5
        gx, gy = np.meshgrid(xs, ys); px = gx.ravel(); py = gy.ravel()
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / d
        w1 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / d
        w2 = 1.0 - w0 - w1
        eps = 0.02
        ins = (w0 >= -eps) & (w1 >= -eps) & (w2 >= -eps)
        if not ins.any():
            continue
        ix = px[ins].astype(np.int32); iy = py[ins].astype(np.int32)
        ok = (ix >= 0) & (ix < tex) & (iy >= 0) & (iy < tex)
        if not ok.any():
            continue
        ix, iy = ix[ok], iy[ok]
        W = np.stack([w0[ins][ok], w1[ins][ok], w2[ins][ok]], axis=1)
        pos[iy, ix] = W @ tri_p[i]
        nrm[iy, ix] = W @ tri_n[i]
        mask[iy, ix] = 1
    return pos, nrm, mask


# ---------------------------------------------------------------- 采样工具

def sample(arr, u, v):
    h, w, _ = arr.shape
    x = np.clip(u, 0, 1) * (w - 1); y = np.clip(v, 0, 1) * (h - 1)
    x0 = np.floor(x).astype(np.int32); y0 = np.floor(y).astype(np.int32)
    x1 = np.clip(x0 + 1, 0, w - 1); y1 = np.clip(y0 + 1, 0, h - 1)
    fx = (x - x0)[..., None]; fy = (y - y0)[..., None]
    return (arr[y0, x0] * (1 - fx) * (1 - fy) + arr[y0, x1] * fx * (1 - fy)
            + arr[y1, x0] * (1 - fx) * fy + arr[y1, x1] * fx * fy)


def sample_mask(m2, u, v):
    h, w = m2.shape
    x = np.clip(u, 0, 1) * (w - 1); y = np.clip(v, 0, 1) * (h - 1)
    return m2[np.round(y).astype(np.int32), np.round(x).astype(np.int32)]


def grow_fill(col, valid, fill, rounds=48, eight=True):
    c = col.copy(); filled = fill.copy()
    steps = ((0, 1), (0, -1), (1, 0), (-1, 0)) if not eight else \
            ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1))
    for _ in range(rounds):
        if filled.all():
            break
        acc = np.zeros_like(c); cnt = np.zeros(c.shape[:2], np.float32)
        for dy, dx in steps:
            sc = np.roll(np.roll(c, dy, 0), dx, 1)
            sf = np.roll(np.roll(filled, dy, 0), dx, 1)
            acc += sc * sf[..., None]; cnt += sf
        grow = valid & (~filled) & (cnt > 0)
        c[grow] = acc[grow] / cnt[grow][..., None]
        filled |= grow
    return c, filled


def nearest_fill(col, valid):
    """用"最近的已填 texel"填满整张图（不是邻域平均）。

    xatlas 会把模型切成数百个小岛，平均式补洞会在岛间缝里调出灰泥色，
    贴图缩小到 60px 时这些灰泥被 mipmap 混进表面 —— 就是"碎白片/脏"的来源。
    最近邻复制能让每条缝都延续它所属岛的颜色。
    """
    from scipy import ndimage as ndi
    if valid.all():
        return col
    ind = ndi.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    return col[tuple(ind)]


def fix_small_islands(col, mask, pos, frac=0.008):
    """小 UV 岛（碎鳍/碎壳）改为从三维最近的大岛取色。

    抽面后的薄壳碎片在 xatlas 里是小岛，投影时采到相邻白布/白底，
    渲染就成了"撕开的纸边"。小岛本身没有可靠纹理，直接继承最近的大面积
    表面颜色，视觉上等于并进了外衣/头发。
    """
    from scipy import ndimage as ndi
    from scipy.spatial import cKDTree
    lab, n = ndi.label(mask)
    if n <= 1:
        return col
    sizes = np.bincount(lab.ravel()).astype(np.float64); sizes[0] = 0
    big = sizes >= frac * max(float(mask.sum()), 1.0)
    if not big.any():
        return col
    bigmask = big[lab] & mask
    small = mask & ~bigmask
    if not small.any():
        return col
    tree = cKDTree(pos[bigmask])
    _, gi = tree.query(pos[small], k=1)
    out = col.copy()
    out[small] = col[bigmask][gi]
    return out


def smooth_uv(col, pos, valid, iters=2, tol=0.9):
    c = col.copy()
    for _ in range(iters):
        acc = np.zeros_like(c); cnt = np.zeros(c.shape[:2], np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sc = np.roll(np.roll(c, dy, 0), dx, 1)
            sp = np.roll(np.roll(pos, dy, 0), dx, 1)
            sv = np.roll(np.roll(valid, dy, 0), dx, 1)
            wgt = sv & (np.linalg.norm(sp - pos, axis=-1) < tol)
            acc += sc * wgt[..., None]; cnt += wgt
        upd = valid & (cnt > 0)
        c[upd] = c[upd] * 0.60 + acc[upd] / cnt[upd][..., None] * 0.40
    return c


# ---------------------------------------------------------------- 逐行轮廓归一化

def model_row_extent(pos, mask, ext, axis, n=96):
    mv = mask.astype(bool)
    y0, y1 = ext[0], ext[1]
    a = pos[..., axis][mv]; y = pos[..., 1][mv]
    lo = np.full(n, np.nan, np.float32); hi = np.full(n, np.nan, np.float32)
    for i in range(n):
        ya = y0 + i / max(n - 1, 1) * (y1 - y0)
        yb = y0 + (i + 1) / max(n - 1, 1) * (y1 - y0)
        s = (y >= ya) & (y <= yb)
        if s.sum() < 4:
            continue
        lo[i] = np.percentile(a[s], 2); hi[i] = np.percentile(a[s], 98)
    ok = np.where(~np.isnan(lo))[0]
    if ok.size:
        for i in range(n):
            if np.isnan(lo[i]):
                lo[i], hi[i] = lo[ok[0]], hi[ok[0]]
                d = np.abs(ok - i)
                k = ok[int(np.argmin(d))]
                lo[i], hi[i] = lo[k], hi[k]
    return 0.5 * (lo + hi), np.maximum(0.5 * (hi - lo), 1e-4)


def interp(t, vals):
    n = len(vals)
    x = np.clip(t, 0, 1) * (n - 1)
    a = np.floor(x).astype(np.int32); b = np.clip(a + 1, 0, n - 1)
    f = x - a
    return vals[a] * (1 - f) + vals[b] * f


# ---------------------------------------------------------------- 前后投影

VIEW_ORDER = ('front', 'back', 'left', 'right')
# 侧视逐行归一时，z 正向与图像 u 正向是否同侧；实测需取反
FLIP_LR = True


def view_cams(face_z):
    """四张环绕图对应的相机位置（模型坐标系）与水平轴。

    屏幕右向量 r = (-c) × Y，u 随之增大；face_z 决定角色正脸朝 +Z 还是 -Z。
    """
    z = float(face_z)
    return {
        'front': np.array([0.0, 0.0, z], np.float32),
        'back': np.array([0.0, 0.0, -z], np.float32),
        'left': np.array([-z, 0.0, 0.0], np.float32),
        'right': np.array([z, 0.0, 0.0], np.float32),
    }


def anchor_from_profile(hw_bottom_to_top):
    """半宽剖面（index 0 = 底端）里找"头部最宽行"，返回高度 0..1（0=底端）。

    上下都从最宽行对齐，能把五官钉在正确高度；比"第一个局部极大值"稳，
    后者会误抓发髻/马尾的凸起。
    """
    w = np.asarray(hw_bottom_to_top, np.float32)[::-1]
    n = len(w)
    top = max(int(0.45 * n), 4)
    k = int(np.argmax(w[:top]))
    return 1.0 - k / max(n - 1, 1)


def face_crop_px(arr, fg, v0, v1, up=0.55, down=0.02, side=0.06):
    """定位脸部裁剪框（像素）：取角色上段里位置最高、面积足够的肤色连通块。

    手也是肤色且面积更大，所以按"重心最高"而不是"面积最大"来挑。
    裁剪框要往上带一段刘海：概念图里额头是被黑发盖住的，只裁皮肤会把
    额头拉成一片白，看起来像戴了白兜帽。
    """
    from scipy import ndimage as ndi
    h, w, _ = arr.shape
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    skin = (r > 0.70) & (g > 0.45) & (b > 0.28) & (r > g) & ((r - b) > 0.08)
    band = np.zeros_like(skin)
    band[int(v0 * (h - 1)):int((v0 + 0.45 * (v1 - v0)) * (h - 1)), :] = True
    skin = skin & fg & band
    lab, n = ndi.label(skin)
    if n == 0:
        return None
    sizes = ndi.sum(skin, lab, range(1, n + 1))
    big = sizes.max()
    best, best_y = None, 1e9
    for i in range(1, n + 1):
        if sizes[i - 1] < max(0.25 * big, 400):
            continue
        ys, xs = np.where(lab == i)
        if ys.mean() < best_y:
            best, best_y = (xs, ys), ys.mean()
    if best is None:
        return None
    xs, ys = best
    bid = int(lab[int(ys[0]), int(xs[0])])
    blob = (lab == bid)
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    cw, ch = x1 - x0, y1 - y0

    # 下巴裁切：肤色连通块常把 V 领露出的胸口并进来（下巴线被拖到胸口），
    # 直接取 bbox 会把"脸+胸口"当脸，贴上去下脸就是一团黑影。
    # 按行宽找"脸宽 -> 脖子宽"的骤降行，那里就是下巴。
    prof = blob[y0:y1 + 1].sum(axis=1).astype(np.float32)
    if prof.size > 8 and prof.max() > 0:
        # 脸在下巴以上是宽区，往下先收成脖子（窄谷），再铺开成胸口。
        # 从顶部起找第一处达到 75% 最大宽的行，再往下取局部最小行当下巴。
        wide = np.where(prof >= 0.75 * float(prof.max()))[0]
        face_row = int(wide[0]) if wide.size else 0
        tail = prof[face_row:]
        if tail.size > 6:
            k = face_row + int(np.argmin(tail))
            if prof[k] < 0.80 * float(prof[face_row]) and k > face_row:
                y1 = int(min(y1, y0 + k + max(int(0.03 * cw), 2)))
                ch = y1 - y0

    x0 = max(int(x0 - side * cw), 0); x1 = min(int(x1 + side * cw), w - 1)
    y0 = max(int(y0 - up * ch), 0); y1 = min(int(y1 + down * ch), h - 1)
    return (x0, x1, y0, y1)


def model_box_from_image(rect, view, views, ext, anchors, face_z):
    """把图像像素框反算回模型空间（x/z 与高度 y），与投影映射严格一致。"""
    y0, y1, bx0, bx1, bz0, bz1 = ext
    arr, fg, (u0, u1, v0, v1) = views[view]
    h, w, _ = arr.shape
    x0, x1, iy0, iy1 = rect
    ua = x0 / (w - 1); ub = x1 / (w - 1)
    va = iy0 / (h - 1); vb = iy1 / (h - 1)

    xs, vc = anchors[view] if anchors and view in anchors else \
             (np.linspace(0, 1, 96), np.linspace(v1, v0, 96))
    vn_a = float(np.interp(va, vc[::-1], xs[::-1]))
    vn_b = float(np.interp(vb, vc[::-1], xs[::-1]))

    cam = view_cams(face_z)[view]
    axis = 0 if view in ('front', 'back') else 2
    lo, hi = (bx0, bx1) if axis == 0 else (bz0, bz1)
    r = np.cross(-cam, np.array([0.0, 1.0, 0.0], np.float32))
    u_sign = float(np.sign(r[axis])) or 1.0

    def u2a(u):
        t = (u - u0) / max(u1 - u0, 1e-6)
        t = 1.0 - t if u_sign < 0 else t
        return lo + t * (hi - lo)

    hx0, hx1 = u2a(ua), u2a(ub)
    if hx1 < hx0:
        hx0, hx1 = hx1, hx0
    return (hx0, hx1, y0 + vn_b * (y1 - y0), y0 + vn_a * (y1 - y0))


def head_box_model(pos, mask, ext, mh_x, rows=96):
    """模型头部正面脸部框（模型坐标）：下巴到发际线、横向占头宽的大部。"""
    H = ext[1] - ext[0]
    neck = neck_model(mh_x, 0.50, 0.85)
    head_h = max((1.0 - neck) * H, 1e-3)
    head_hw = float(np.max(mh_x[int(min(neck, 0.99) * (rows - 1)):]))
    y_bot = ext[0] + (neck - 0.01) * H
    y_top = ext[1] - 0.26 * head_h
    x_half = 0.55 * head_hw
    return (-x_half, x_half, y_bot, y_top)


def face_box_model(ext, mh_x, rows, crop):
    """脸框（模型坐标）：下巴锚在脖子线上，宽度取头宽一段，高度按裁剪长宽比还原。"""
    H = ext[1] - ext[0]
    neck = neck_model(mh_x)
    head_hw = float(np.max(mh_x[int(min(neck, 0.99) * (rows - 1)):]))
    x_half = 0.72 * head_hw
    ya = ext[0] + neck * H
    # 高度直接铺满"下巴到头顶"这一段，不按裁剪长宽比还原：
    # 原图是 Q 版大头、模型头比原图窄，按比例还原会被上限截断，
    # 把眼睛压成两条细缝（整张脸变白板）。
    head_h = max((1.0 - neck) * H, 1e-3)
    yb = min(ya + 0.94 * head_h, ext[1] - 0.01 * H)
    return (-x_half, x_half, ya, yb)


def paint_face(col, pos, nrm, mask, views, ext, anchors, face_z, crop, mh_x, rows=96):
    """把脸部裁剪框按"正视投影坐标"直贴到头部最前表面。

    选区判据：该 texel 在正视投影下的图像坐标落在脸部裁剪框内。
    这比反算模型空间的立方框稳 —— 反算要经过 image v→模型高度的锚点插值，
    一旦锚点有偏差整张脸就贴到额头上（实测贴成一条白带）。
    再叠"每列最靠前表面"筛选，避免把后脑/内层也涂上脸。
    """
    if crop is None or 'front' not in views:
        return col
    arr, fg, _ = views['front']
    h, w, _ = arr.shape
    H = ext[1] - ext[0]
    mv = mask.astype(bool)
    u_f, v_f, _ = screen_uv(pos, 'front', views, ext, rows, *model_row_extent(pos, mask, ext, 0, rows),
                            *model_row_extent(pos, mask, ext, 2, rows), face_z, anchors)
    px_img = u_f * (w - 1); py_img = v_f * (h - 1)
    x0, x1, iy0, iy1 = crop
    inb = mv & (px_img >= x0) & (px_img <= x1) & (py_img >= iy0) & (py_img <= iy1)
    if not inb.any():
        return col

    # 每列（模型 x,y 网格）最靠前表面：face_z 方向即正面法线方向。
    zs = pos[..., 2] * float(face_z)
    N = 96
    xs = pos[..., 0][inb]; ys = pos[..., 1][inb]
    xa, xb = float(np.percentile(xs, 1)), float(np.percentile(xs, 99))
    ya, yb = float(np.percentile(ys, 1)), float(np.percentile(ys, 99))
    gx = np.clip(((pos[..., 0] - xa) / max(xb - xa, 1e-6) * (N - 1)), 0, N - 1).astype(np.int32)
    gy = np.clip(((yb - pos[..., 1]) / max(yb - ya, 1e-6) * (N - 1)), 0, N - 1).astype(np.int32)
    zmax = np.full((N, N), -np.inf, np.float32)
    np.maximum.at(zmax, (gy[inb], gx[inb]), zs[inb])
    vi = inb & (zmax[gy, gx] - zs < 0.11 * H)

    sub, alpha = face_patch_image(arr, fg, crop)
    px = (px_img - x0) / max(float(x1 - x0), 1.0)
    py = (py_img - iy0) / max(float(iy1 - iy0), 1.0)
    rgb = sample(sub, px, py)
    # 满框铺：不再按皮肤掩膜裁剪 alpha（裁了会把整张脸挡在贴片之外，只剩投影的死白）
    wg = vi.astype(np.float32)
    return (col * (1 - wg[..., None]) + rgb * wg[..., None]).astype(np.float32)


def face_patch_image(arr, fg, crop):
    """脸部贴片用的子图：只留皮肤，压掉横在脸上的发丝，并把嘴/下巴的明暗带出来。

    返回 (rgb, alpha)。alpha 是羽化后的皮肤掩膜，贴片只往皮肤上铺；
    皮肤掩膜以内若有发丝/描边像素，用最近的肤色像素替换掉，
    否则那几缕横穿额头的头发会被原样贴到脸上。
    """
    from scipy import ndimage as ndi
    x0, x1, y0, y1 = crop
    sub = arr[y0:y1 + 1, x0:x1 + 1].astype(np.float32).copy()
    fsub = fg[y0:y1 + 1, x0:x1 + 1]
    hh, ww, _ = sub.shape
    r, g, b = sub[..., 0], sub[..., 1], sub[..., 2]
    skin = (r > 0.70) & (g > 0.45) & (b > 0.28) & (r > g) & ((r - b) > 0.08) & fsub
    if not skin.any():
        return sub, fsub.astype(np.float32)

    # 非肤色像素分三类：贴边的刘海/背景（不铺）、细长发丝（压掉）、
    # 五官（眼睛/眉毛/嘴，必须保留——它们正是要把明暗带出来的部分）。
    dark = (~skin) & fsub
    strand = np.zeros_like(dark)
    edge = np.zeros_like(dark)
    if dark.any():
        lab, n = ndi.label(dark)
        for i in range(1, n + 1):
            sel = lab == i
            ys, xs = np.where(sel)
            if ys.min() == 0 or xs.min() == 0 or ys.max() == hh - 1 or xs.max() == ww - 1:
                edge |= sel                   # 贴边的刘海/背景：alpha=0，不铺
                continue
            wdt = int(xs.max() - xs.min() + 1); hgt = int(ys.max() - ys.min() + 1)
            if max(wdt, hgt) > 3 * max(min(wdt, hgt), 1) and min(wdt, hgt) < 0.10 * ww:
                strand |= sel                 # 细长发丝：压掉
    if strand.any():
        src = skin | (np.zeros_like(skin))
        ind = ndi.distance_transform_edt(~src, return_distances=False,
                                         return_indices=True)
        sub[strand] = sub[tuple(ind)][strand]

    blur = ndi.gaussian_filter(sub, (1.1, 1.1, 0))
    sub = np.clip(sub + 0.75 * (sub - blur), 0, 1)          # 锐化：把嘴线/下巴明暗带出来
    sub = np.clip(0.5 + (sub - 0.5) * 1.30, 0, 1)           # 提对比
    sub = np.clip(sub * 0.86, 0, 1)                          # 压亮度，避免打光后一片死白
    alpha = skin | (dark & ~strand & ~edge)
    alpha = ndi.gaussian_filter(alpha.astype(np.float32), 1.4)
    return sub, np.clip(alpha * 1.7, 0, 1)


def skin_chin_v(arr, fg, v0, v1):
    """在角色上半身找肤色带（脸），返回脸部底端（下巴）的 v 坐标。

    必须和 face_crop_px 用同一套"按行宽骤降找下巴"的判据：
    直接用肤色带底部会把 V 领露出的胸口当脸，整套纵向锚点会整体下移。
    """
    h, w, _ = arr.shape
    rect = face_crop_px(arr, fg, v0, v1, up=0.0, down=0.0, side=0.0)
    if rect is not None:
        return rect[3] / max(h - 1, 1)
    return v0 + 0.30 * (v1 - v0)


def neck_model(hw, lo=0.50, hi=0.85):
    """模型脖子高度：该区间内最窄的一行（0..1，0=脚底）。"""
    w = np.asarray(hw, np.float32)
    n = len(w)
    a, b = int(lo * n), max(int(hi * n), int(lo * n) + 2)
    k = a + int(np.argmin(w[a:b]))
    return k / max(n - 1, 1)


def belt_v(arr, fg, v0, v1, lo=0.30, hi=0.72):
    """腰带（最强红色带）的图像 v 坐标。

    四视图共用"脚底-腰带-下巴-头顶"四点对齐；只对齐头颈时，
    腰部的云纹会上下漂移到胸口。
    """
    h, w, _ = arr.shape
    rb = arr[..., 0] - np.maximum(arr[..., 1], arr[..., 2])
    a = int((v0 + lo * (v1 - v0)) * (h - 1)); b = int((v0 + hi * (v1 - v0)) * (h - 1))
    score = np.zeros(h, np.float32)
    for y in range(max(a, 0), min(b, h - 1) + 1):
        m = fg[y]
        if m.sum() < 6:
            continue
        score[y] = float(np.clip(rb[y][m], 0, None).mean())
    k = np.array([1, 2, 3, 2, 1], np.float32); k /= k.sum()
    score = np.convolve(np.pad(score, 2, mode='edge'), k, 'valid')
    return int(np.argmax(score)) / max(h - 1, 1)


def build_anchors(views, mh_x, mh_z, rows=96, neck_hint=None):
    """四点分段对齐：脚底↔脚底、腰带↔腰带、下巴↔下巴、头顶↔头顶。

    头肩/腰线比例在各角色间差异大，靠语义锚点才能把五官和衣纹钉住。
    neck_hint 由最终网格的顶点剖面给出：texel 剖面按面积加权，长发/袖子会把
    "最窄行"顶到发顶，脖子误判成 0.84，整张脸就被压到额头上。
    """
    a_neck_x = float(neck_hint) if neck_hint else neck_model(mh_x)
    a_neck_z = float(neck_hint) if neck_hint else neck_model(mh_z, 0.50, 0.88)
    fa, ff, (_, _, fv0, fv1) = views['front']
    v_chin_f = float(skin_chin_v(fa, ff, fv0, fv1))
    rel_chin = (v_chin_f - fv0) / max(fv1 - fv0, 1e-6)
    belt_f = float(belt_v(fa, ff, fv0, fv1))
    rel_belt = (belt_f - fv0) / max(fv1 - fv0, 1e-6)
    dn = (belt_f - v_chin_f) / max(fv1 - v_chin_f, 1e-6)
    a_belt = float(np.clip(a_neck_x * (1.0 - dn), 0.05, a_neck_x - 0.05))
    xs = np.linspace(0.0, 1.0, rows, dtype=np.float32)
    out = {}
    for name, (arr, fg, (u0, u1, v0, v1)) in views.items():
        neck = a_neck_x if name in ('front', 'back') else a_neck_z
        v_chin = v0 + rel_chin * (v1 - v0)
        if name == 'front':
            v_belt = belt_f
        else:
            v_belt = float(belt_v(arr, fg, v0, v1))
            guess = v0 + rel_belt * (v1 - v0)
            if abs(v_belt - guess) > 0.08:      # 检测不可信就回退到正视比例
                v_belt = guess
        pts = [0.0, a_belt, neck, 1.0]
        vals = [v1, v_belt, v_chin, v0]
        out[name] = (xs, np.interp(xs, pts, vals).astype(np.float32))
    return out


def v_segmented(vn, a_mdl, a_img, v0, v1):
    """模型高度 vn（0=脚底）→ 图像 v 坐标；锚点 a 为中间锚点，分段线性。"""
    hi = np.clip((vn - a_mdl) / max(1.0 - a_mdl, 1e-6), 0, 1)   # 锚点以上 0..1 到头顶
    lo = np.clip(vn / max(a_mdl, 1e-6), 0, 1)                   # 锚点以下 0..1 到脚底
    return np.where(vn >= a_mdl, a_img - hi * (a_img - v0),
                    a_img + (1.0 - lo) * (v1 - a_img))


def screen_uv(pos, view, views, ext, rows, mx_x, mh_x, mx_z, mh_z, face_z=1.0, anchors=None,
              else_row_norm=False):
    """把三维点映射到某视图的图像坐标 (u, v) 与该视图的深度（越大越靠近相机）。

    纵向：宽度剖面 DTW 曲线（自动对齐头/肩/腰/下摆）。
    横向：正视平面投影（与生成环绕图时的相机一致）。
    """
    y0, y1, bx0, bx1, bz0, bz1 = ext
    arr, fg, (u0, u1, v0, v1) = views[view]
    vn = np.clip((pos[..., 1] - y0) / max(y1 - y0, 1e-6), 0, 1)
    if anchors and view in anchors:
        xs, vc = anchors[view]
        vimg = np.clip(np.interp(vn, xs, vc), 0, 1)
    else:
        vimg = np.clip(v1 - vn * (v1 - v0), 0, 1)
    cam = view_cams(face_z)[view]
    axis = 0 if view in ('front', 'back') else 2
    r = np.cross(-cam, np.array([0.0, 1.0, 0.0], np.float32))
    u_sign = float(np.sign(r[axis])) or 1.0
    if else_row_norm:
        uc, uh = mask_rows(fg, v0, v1, rows)
        ti = np.clip((vimg - v0) / max(v1 - v0, 1e-6), 0, 1)
        mc, mh = (interp(vn, mx_x), interp(vn, mh_x)) if axis == 0 else \
                 (interp(vn, mx_z), interp(vn, mh_z))
        s = np.clip((pos[..., axis] - mc) / np.maximum(mh, 1e-6), -1, 1) * u_sign
        if FLIP_LR and view in ('left', 'right'):
            s = -s
        u = np.clip(interp(ti, uc) + interp(ti, uh) * s, 0, 1)
    else:
        lo, hi = (bx0, bx1) if view in ('front', 'back') else (bz0, bz1)
        t = np.clip((pos[..., axis] - lo) / max(hi - lo, 1e-6), 0, 1)
        if u_sign < 0:
            t = 1.0 - t
        u = u0 + t * (u1 - u0)
    depth = (pos * cam).sum(-1)
    return u, vimg, depth


def depth_buffer(pos2d, depth2d, faces, res):
    """把已投影到图像坐标的三角形光栅化成深度缓冲。pos2d=(N,2) 像素坐标，depth=(N,)。"""
    g = np.full((res, res), -np.inf, np.float32)
    f = np.asarray(faces, np.int64)
    for i in range(len(f)):
        a, b, c = pos2d[f[i]]
        x0 = max(int(np.floor(min(a[0], b[0], c[0]))), 0)
        x1 = min(int(np.ceil(max(a[0], b[0], c[0]))), res - 1)
        y0 = max(int(np.floor(min(a[1], b[1], c[1]))), 0)
        y1 = min(int(np.ceil(max(a[1], b[1], c[1]))), res - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs = np.arange(x0, x1 + 1) + 0.5; ys = np.arange(y0, y1 + 1) + 0.5
        gx, gy = np.meshgrid(xs, ys); px = gx.ravel(); py = gy.ravel()
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / d
        w1 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / d
        w2 = 1.0 - w0 - w1
        ins = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not ins.any():
            continue
        ix = px[ins].astype(np.int32); iy = py[ins].astype(np.int32)
        ok = (ix >= 0) & (ix < res) & (iy >= 0) & (iy < res)
        if not ok.any():
            continue
        ix, iy = ix[ok], iy[ok]
        W = np.stack([w0[ins][ok], w1[ins][ok], w2[ins][ok]], axis=1)
        dep = W @ depth2d[f[i]]
        np.maximum.at(g, (iy, ix), dep)
    return g


def head_uv(pos, name, views, ext, rows, mx_x, mh_x, mx_z, mh_z, face_z, anchors,
            is_head):
    """头部 texel 用逐行剪影归一的 u，其余用平面 u。

    头壳比概念图里的脸宽得多，平面 u 会把头两侧采到旁边的剑刃/背景；
    逐行归一把模型每一行的轮廓贴到图里同一行的轮廓上。
    """
    u_p, v, dep = screen_uv(pos, name, views, ext, rows, mx_x, mh_x, mx_z, mh_z,
                            face_z, anchors, else_row_norm=False)
    u_r, _, _ = screen_uv(pos, name, views, ext, rows, mx_x, mh_x, mx_z, mh_z,
                          face_z, anchors, else_row_norm=True)
    return np.where(is_head, u_r, u_p), v, dep


def build_gbufs(vertices, faces, views, ext, face_z, rows, mx_x, mh_x, mx_z, mh_z,
                res=1024, anchors=None, row_norm=False):
    """为每个视图在图像空间光栅化深度缓冲（存该视方向上的最大深度）。"""
    out = {}
    vpos = np.asarray(vertices, np.float32)
    y0, y1 = ext[0], ext[1]
    ish = (np.clip((vpos[:, 1] - y0) / max(y1 - y0, 1e-6), 0, 1)
           >= neck_model(mh_x) - 0.02)[None, :]
    allv = np.ones_like(ish)
    for name in VIEW_ORDER:
        if name not in views:
            continue
        if row_norm:
            # 侧视必须全程逐行归一：马尾把 z 包围盒拉长，平面 u 会把身体
            # 压进马尾的像素区，整片错位。
            hm = allv if name in ('left', 'right') else ish
            u, v, dep = head_uv(vpos[None, ...], name, views, ext, rows, mx_x, mh_x,
                                mx_z, mh_z, face_z, anchors, hm)
        else:
            u, v, dep = screen_uv(vpos[None, ...], name, views, ext, rows, mx_x, mh_x,
                                  mx_z, mh_z, face_z, anchors)
        px = np.stack([u[0] * (res - 1), v[0] * (res - 1)], axis=1)
        out[name] = depth_buffer(px, dep[0], faces, res)
    return out


def hair_row_color(arr, fg, v0, v1, bins=256, dark=0.30):
    """逐行取"暗色像素"的中位色，得到干净的头发基色剖面。

    头壳是整块光滑体，四视图投影会把邻近的脸/剑/背景采进来形成白晕；
    直接按行给发色可保证 0/90/180/270 都是黑发，脸再由贴片单独写入。
    """
    h, w, _ = arr.shape
    luma = arr[..., 0] * 0.30 + arr[..., 1] * 0.59 + arr[..., 2] * 0.11
    hair = (luma < dark) & fg
    prof = np.zeros((bins, 3), np.float32)
    glob = np.median(arr[hair], axis=0) if hair.any() else np.array([0.12, 0.12, 0.14], np.float32)
    for i in range(bins):
        t = i / max(bins - 1, 1)
        y = int((v0 + t * (v1 - v0)) * (h - 1))
        y = min(max(y, 0), h - 1)
        band = hair[max(0, y - 2):min(h, y + 3)]
        if band.sum() >= 24:
            prof[i] = np.median(arr[max(0, y - 2):min(h, y + 3)][band], axis=0)
        else:
            prof[i] = glob
    return prof


def hair_color_at(prof, v):
    n = len(prof)
    x = np.clip(v, 0, 1) * (n - 1)
    a = np.floor(x).astype(np.int32); b = np.clip(a + 1, 0, n - 1)
    f = (x - a)[..., None]
    return prof[a] * (1 - f) + prof[b] * f


def project(pos, nrm, mask, verts, faces, views, ext, face_z=1.0, rows=96, res=1024,
            no_face=False, row_norm=False, neck_hint=None):
    """四视图投影：视空间深度缓冲判定可见性，不依赖法线绕序。"""
    mv = mask.astype(bool)
    y0, y1 = ext[0], ext[1]
    mx_x, mh_x = model_row_extent(pos, mask, ext, 0, rows)
    mx_z, mh_z = model_row_extent(pos, mask, ext, 2, rows)
    anchors = build_anchors(views, mh_x, mh_z, rows, neck_hint)
    for k, (xs, vc) in anchors.items():
        print(f'[v9] anchor {k}: v@feet={vc[0]:.3f} v@head={vc[-1]:.3f}', flush=True)
    gbufs = build_gbufs(verts, faces, views, ext, face_z, rows,
                        mx_x, mh_x, mx_z, mh_z, res, anchors, row_norm)
    tol = 0.035 * max(y1 - y0, 1.0)
    # 前景掩膜腐蚀 2px：概念图剪影边界是抗锯齿过渡（多为白底混色），
    # 直接采样会在头发外缘/袖口贴出一圈"碎白纸边"。边界像素改走 3D 最近邻。
    from scipy import ndimage as _ndi
    fg_in = {}
    for _n, (_a, _f, _b) in views.items():
        fg_in[_n] = _ndi.binary_erosion(_f, iterations=2)

    acc = np.zeros_like(pos, np.float32)
    wsum = np.zeros(pos.shape[:2], np.float32)
    best_fw = np.zeros(pos.shape[:2], np.float32)
    best_col = np.zeros_like(pos, np.float32)
    nn = nrm / np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-6)
    is_head = (np.clip((pos[..., 1] - y0) / max(y1 - y0, 1e-6), 0, 1)
               >= neck_model(mh_x) - 0.02)
    for name in VIEW_ORDER:
        if name not in views or name not in gbufs:
            continue
        if row_norm:
            hm = np.ones_like(is_head) if name in ('left', 'right') else is_head
            u, v, dep = head_uv(pos, name, views, ext, rows, mx_x, mh_x, mx_z, mh_z,
                                face_z, anchors, hm)
        else:
            u, v, dep = screen_uv(pos, name, views, ext, rows, mx_x, mh_x, mx_z, mh_z,
                                  face_z, anchors)
        gx = np.clip(np.round(u * (res - 1)), 0, res - 1).astype(np.int32)
        gy = np.clip(np.round(v * (res - 1)), 0, res - 1).astype(np.int32)
        gd = gbufs[name][gy, gx]
        vis = np.isfinite(gd) & (np.abs(gd - dep) < tol)
        inside = sample_mask(fg_in[name], u, v)
        # 关键：按法线朝向加权。等权平均会让正面 texel 被背面/侧面图污染
        #（HY3D 生成的是开口壳，正面点从背面看没有遮挡也会判可见）。
        fw = np.clip((nn * view_cams(face_z)[name]).sum(-1), 0, 1)
        sc = sample(views[name][0], u, v)
        w = (vis & inside).astype(np.float32) * (fw * fw * fw * fw)
        acc += sc * w[..., None]
        wsum += w
        # 兜底：被遮挡/落在剪影外的 texel，用"朝向最正"的视图补，而不是硬套正面
        upd = (fw > best_fw) & inside
        best_fw = np.where(upd, fw, best_fw)
        best_col = np.where(upd[..., None], sc, best_col)

    col = acc / np.maximum(wsum, 1e-6)[..., None]
    miss = mv & (wsum <= 1e-6)
    if miss.any():
        col[miss] = best_col[miss]
    # 顶面/底面（法线朝 ±Y）在四个水平视角里 fw 全为 0，拿不到任何视图颜色；
    # 旧兜底把它们硬套正视投影，于是肩线/裙摆/披风的朝上窄边被涂成白纸边。
    # 正确做法：按三维距离最近的"有正常权重 texel"取色 —— 边沿颜色必然与
    # 相邻表面一致，不会跳成背景白。
    low = mv & (wsum <= 1e-6)
    if low.any():
        good = mv & (wsum > 1e-6)
        if good.any():
            from scipy.spatial import cKDTree
            tree = cKDTree(pos[good])
            _, gi = tree.query(pos[low], k=1)
            col[low] = col[good][gi]
    crop = face_crop_px(views['front'][0], views['front'][1],
                        views['front'][2][2], views['front'][2][3])
    if crop is not None and not no_face:
        fb = face_box_model(ext, mh_x, rows, crop)
        in_face = ((pos[..., 0] >= fb[0]) & (pos[..., 0] <= fb[1])
                   & (pos[..., 1] >= fb[2]) & (pos[..., 1] <= fb[3]))
        prof = hair_row_color(views['front'][0], views['front'][1],
                              views['front'][2][2], views['front'][2][3])
        u_f, v_f, _ = screen_uv(pos, 'front', views, ext, rows, mx_x, mh_x, mx_z, mh_z,
                                face_z, anchors)
        # 发色只铺在脸框之外，避免黑发从贴片边缘透出来糊住下脸
        hm = mv & (pos[..., 1] >= fb[2]) & ~in_face
        # 发色压暗一档：平滑头壳上的发丝被灯一打就泛白
        col[hm] = hair_color_at(prof, v_f[hm]) * (0.84 if os.environ.get('BAKE_LEGACY_HAIR') == '1' else 0.55)
        # 头发区近白碎点（四视图投影把背景白/高光采进来）用邻域发色中值替换；
        # 放在脸贴片之前，脸不会被这段改到。
        hpix = mv & (pos[..., 1] >= fb[2])
        lum = col[..., 0] * 0.30 + col[..., 1] * 0.59 + col[..., 2] * 0.11
        bad = hpix & (lum > 0.55)
        if bad.any():
            col[bad] = hair_color_at(prof, v_f[bad]) * (0.84 if os.environ.get('BAKE_LEGACY_HAIR') == '1' else 0.55)
    col = paint_face(col, pos, nrm, mask, views, ext, anchors, float(face_z),
                     crop, mh_x, rows) if not no_face else col
    return np.clip(col, 0, 1).astype(np.float32)


# ---------------------------------------------------------------- 主流程

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--mesh', required=True)
    ap.add_argument('--front', required=True)
    ap.add_argument('--back', required=True)
    ap.add_argument('--left', default='')
    ap.add_argument('--right', default='')
    ap.add_argument('--out', required=True)
    ap.add_argument('--tri', type=int, default=24000)
    ap.add_argument('--tex', type=int, default=2048)
    ap.add_argument('--dump-tex', default='')
    ap.add_argument('--dump-coords', default='')
    ap.add_argument('--dump-uvmap', default='')
    ap.add_argument('--face-z', type=int, default=1, help='模型正面朝向 +Z 填 1，-Z 填 -1')
    ap.add_argument('--no-face', action='store_true', help='诊断：跳过脸部贴片')
    ap.add_argument('--row-norm', action='store_true', help='头部用逐行剪影归一 u')
    ap.add_argument('--mirror', action='store_true', help='X 轴镜像（HY3D 输出与概念图左右相反时）')
    ap.add_argument('--fill', action='store_true', help='封洞（薄壳披风开口）')
    ap.add_argument('--head', type=float, default=0.0, help='头部放大倍数（0=不放大）')
    ap.add_argument('--neck', type=float, default=0.0, help='脖子高度 0..1（0=自动）')
    ap.add_argument('--head-z', dest='head_z', type=float, default=1.0,
                    help='整头 z 向收窄倍数（1=不动，0.87=收 13%）')
    ap.add_argument('--strip-base', action='store_true', help='去掉脚下残留底座圆盘')
    a = ap.parse_args()

    t0 = time.time()
    views = {}
    for name, path in (('front', a.front), ('back', a.back),
                       ('left', a.left), ('right', a.right)):
        if not path:
            continue
        arr, fg, vb = load_view(path)
        views[name] = (arr, fg, vb)
        print(f'[v9] view {name} bbox={np.round(vb, 3).tolist()} fg={fg.mean():.3f}',
              flush=True)

    m = trimesh.load(a.mesh, force='mesh')
    m = orient_upright(m)
    m = drop_debris(m)
    m = normalize(m, 156.0)
    if a.mirror:
        m.apply_transform(np.diag(np.array([-1.0, 1.0, 1.0, 1.0])))
    m = clamp_outliers(m)
    if a.strip_base:
        m = strip_base(m)
        m = normalize(m, 156.0)
    if a.fill:
        # clamp 会删掉离群面并留下小洞；先补，补不干净就退回未裁剪版，
        # 保证交付的网格是封闭的（四视图看不到破洞）。
        before = m.copy()
        try:
            trimesh.repair.fill_holes(m)
            trimesh.repair.fix_normals(m)
        except Exception as e:
            print('fill_holes failed', e)
        e2 = np.unique(m.edges_sorted, axis=0, return_counts=True)[1]
        if int((e2 == 1).sum()) > 0:
            print('[v9] fill 未闭合，退回未裁剪网格', int((e2 == 1).sum()), flush=True)
            m = before
    if a.head > 0:
        nk = a.neck if a.neck > 0 else auto_neck(m)
        m = head_scale(m, nk, a.head)
        m = normalize(m, 156.0)
    if a.head_z < 1.0:
        nk2 = a.neck if a.neck > 0 else auto_neck(m)
        m = squeeze_head_z(m, nk2, a.head_z)
        m = normalize(m, 156.0)
    m = decimate(m, a.tri)
    # 顺序很重要：先在完整网格上 pymeshlab 封洞（它处理非流形边会崩），
    # 再删鳍片，最后只用 trimesh 做轻量收口。
    if a.fill:
        m = close_holes(m, passes=6, maxhole=12000)
        m.fix_normals()
    if os.environ.get('BAKE_CLEAN') == '1':
        # 默认关闭：实测删鳍只会在闭合网格上开洞（open_edges 2->59），
        # 而剪影与灰模逐像素一致，碎白边实际来自贴图小岛。需要时再开。
        m = clean_shells(m)
    m.fix_normals()
    if a.fill:
        m = fan_fill_holes(m)
        m.fix_normals()
        eo = np.unique(m.edges_sorted, axis=0, return_counts=True)[1]
        if int((eo == 1).sum()) > 20:
            try:
                trimesh.repair.fill_holes(m)
                m.fix_normals()
            except Exception as e:
                print('[v9] trimesh fill skip', e, flush=True)
        # 扇形补洞会带出零面积面，最后统一清掉
        try:
            m.update_faces(m.nondegenerate_faces())
            m.remove_unreferenced_vertices()
            m.fix_normals()
        except Exception as e:
            print('[v9] degenerate clean skip', e, flush=True)
        eo = np.unique(m.edges_sorted, axis=0, return_counts=True)[1]
        print(f'[v9] open_edges={int((eo == 1).sum())}', flush=True)
    print(f'[v9] tris={len(m.faces)} faces_in={len(m.faces)}', flush=True)

    v = np.asarray(m.vertices, np.float32)
    f = np.asarray(m.faces, np.uint32)
    vnrm = np.asarray(m.vertex_normals, np.float32)

    vm, idx, uv = xatlas.parametrize(v, f)
    nv, nn = v[vm], vnrm[vm]
    uv = np.asarray(uv, np.float64)

    ext = (float(nv[:, 1].min()), float(nv[:, 1].max()),
           float(nv[:, 0].min()), float(nv[:, 0].max()),
           float(nv[:, 2].min()), float(nv[:, 2].max()))

    pos, nrm, mask = rasterize_uv(nv, nn, uv, idx, a.tex)
    mv = mask.astype(bool)
    print(f'[v9] coverage={mask.mean():.3f}', flush=True)

    nk_final = float(a.neck) if a.neck > 0 else auto_neck(m)
    col = project(pos, nrm, mask, nv, idx, views, ext, face_z=float(a.face_z),
                  no_face=bool(a.no_face), row_norm=bool(a.row_norm), neck_hint=nk_final)
    if a.dump_uvmap:
        mx_x, mh_x = model_row_extent(pos, mask, ext, 0, 96)
        mx_z, mh_z = model_row_extent(pos, mask, ext, 2, 96)
        u, v, _ = screen_uv(pos, 'front', views, ext, 96, mx_x, mh_x, mx_z, mh_z,
                            float(a.face_z))
        dbg = np.stack([u, v, np.zeros_like(u)], axis=-1)
        Image.fromarray((np.clip(dbg, 0, 1) * 255).astype(np.uint8)).save(a.dump_uvmap)
    if a.dump_coords:
        dbg = np.stack([(pos[..., 0] + 60) / 120, pos[..., 1] / 156.0,
                        (pos[..., 2] + 60) / 120], axis=-1)
        Image.fromarray((np.clip(dbg, 0, 1) * 255).astype(np.uint8)).save(a.dump_coords)

    # tol 必须远小于薄壳厚度：0.9 会让薄壳正反两面的 texel 互相平均，
    # 侧视/背面就是一片"碎白 + 重影"。0.30 只在本面内平滑。
    col = smooth_uv(col, pos, mv, iters=2, tol=0.30)
    col = nearest_fill(col, mv)
    col = fix_small_islands(col, mv, pos)
    col = smooth_uv(col, pos, mv, iters=1, tol=0.30)

    tex = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
    if a.dump_tex:
        tex.save(a.dump_tex)
    tex = tex.transpose(Image.FLIP_TOP_BOTTOM)      # glTF v 轴
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    tex.save(os.path.splitext(a.out)[0] + '_albedo.png')

    tm = trimesh.Trimesh(vertices=nv, faces=idx, process=False)
    tm.vertex_normals = nn
    mat = trimesh.visual.material.PBRMaterial(
        name='piece_albedo', baseColorTexture=tex,
        baseColorFactor=[255, 255, 255, 255], metallicFactor=0.0, roughnessFactor=0.9)
    # 披风/袖口在单图重建里是薄壳，背面会直接看穿成黑洞；双面渲染才能遮住。
    try:
        mat.doubleSided = True
    except Exception:
        pass
    tm.visual = trimesh.visual.TextureVisuals(uv=np.asarray(uv, np.float64), material=mat)
    tm.export(a.out)
    print(f'[v9] saved {a.out} {time.time()-t0:.1f}s tris={len(idx)}', flush=True)


if __name__ == '__main__':
    main()
