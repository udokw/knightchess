# -*- coding: utf-8 -*-
"""角色调色/曝光量化审计（可复跑）

输入：--calib=shots/calib 生成的 board/<slug>.png、board/_plate.png、
      preview/<slug>.png、preview/_plate.png、manifest.json
输出：report.csv、report.png（与概念图并排）、终端 PASS/FAIL 摘要

用法：
  python tools/piecepipe/color_audit.py --dir shots/calib/draft
  python tools/piecepipe/color_audit.py --dir shots/calib/new --tag 调整后
  # 与新资产落定后的目录做前后对照（终端打印每件每项的 旧→新）
  python tools/piecepipe/color_audit.py --dir shots/calib/new --before shots/calib/draft

测量口径：
  * 掩码 = 与「无棋子底板」逐像素差 > 0.10，取最大连通域（去掉粒子/招牌噪点），
    再腐蚀 1px 去掉抗锯齿边缘；所有统计只在棋子像素上做。
  * 平均亮度 mean_luma；暗部占比 dark_ratio(<0.18)；近白占比 white_ratio(>0.90)；
    硬切 clip_ratio（亮度 >=0.985，含金属细高光，只作参考）；
    死白白块 blown_flat_ratio（60px 下亮度 >=0.985 且四邻域也 >=0.985，
    = 真正糊成一片的死白，金属反光细刺会被滤掉）；
    细节量 detail（亮度梯度均值，衡量褶皱层次）。
  * 60px 列：把棋子按包围盒缩到 60px 高再算一遍，对应棋盘上实际观感
    （暗色职业不糊成剪影、浅色职业不糊成白块）。
  * 肤色：暖色相区域内 HSV 中位数（hue/sat/val），要求偏暖不发灰。
  * 职业明暗分档只看 albedo（与曝光无关）：p60<0.28 暗 / p75>=0.55 浅 / 其余中。
"""
import argparse
import csv
import json
import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DIFF_THR = 0.10
# 参考暖肤色色相：偏差列 = 实测中位数 - 这个值（负=偏冷，正=偏黄）
SKIN_HUE_REF = 26.0

# 靶值 v1（目标区间；新资产落定后可按需收紧，但口径与结构不变）
TARGETS = {
    'board': {
        'mean_luma': (0.18, 0.72),   # 整件平均亮度区间
        'dark_ratio_60': 0.50,       # 60px 下暗部占比上限：暗色职业不能糊成剪影
        'blown_flat_ratio': 0.020,   # 60px 成片死白（含邻居仍 ≥0.985）：不能糊成白块
        'detail_60': 0.030,          # 60px 细节量下限：褶皱/层次要保住
        'skin_hue': (10.0, 42.0),    # 暖肤色，不能偏黄绿/偏灰
        'skin_sat_min': 0.14,
        'skin_val': (0.30, 0.97),
    },
    'preview': {
        'mean_luma': (0.16, 0.66),
        'dark_ratio_60': 0.55,
        'blown_flat_ratio': 0.020,
        'detail_60': 0.028,
        'skin_hue': (10.0, 42.0),
        'skin_sat_min': 0.14,
        'skin_val': (0.28, 0.95),
    },
}

SLUGS = [
    'swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
    'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong',
    'clay_knight', 'clay_mage', 'clay_archer', 'clay_king', 'clay_assassin',
    'clay_guard', 'clay_valkyrie', 'clay_mech', 'clay_alchemist',
    'clay_bard', 'clay_ninja', 'clay_dragoon',
]

CSV_KEYS = ['mean_luma', 'dark_ratio', 'white_ratio', 'clip_ratio', 'detail',
            'p5', 'p50', 'p95',
            'mean_luma_60', 'dark_ratio_60', 'white_ratio_60', 'clip_ratio_60',
            'blown_flat_ratio', 'detail_60',
            'skin_hue', 'skin_hue_dev', 'skin_sat', 'skin_val', 'skin_ratio']


def load_rgb(path):
    im = Image.open(path)
    if im.mode != 'RGB':
        bg = Image.new('RGB', im.size, (16, 20, 28))
        if im.mode == 'RGBA':
            bg.paste(im, mask=im.split()[-1])
            im = bg
        else:
            im = im.convert('RGB')
    return np.asarray(im).astype(np.float32) / 255.0


def luminance(rgb):
    return 0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]


def largest_component(mask, ds=2):
    """最大连通域（降采样后 BFS，再最近邻放大回原尺寸）。"""
    h, w = mask.shape
    pad_h, pad_w = (-h) % ds, (-w) % ds
    mp = np.pad(mask, ((0, pad_h), (0, pad_w)))
    m = mp.reshape(mp.shape[0] // ds, ds, mp.shape[1] // ds, ds).any(axis=(1, 3))
    sh, sw = m.shape
    lab = np.zeros((sh, sw), np.int32)
    best, best_n, cur = 0, 0, 0
    for y in range(sh):
        row = m[y]
        for x in range(sw):
            if not row[x] or lab[y, x]:
                continue
            cur += 1
            lab[y, x] = cur
            q = deque([(y, x)])
            n = 0
            while q:
                cy, cx = q.popleft()
                n += 1
                for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                    if 0 <= ny < sh and 0 <= nx < sw and m[ny, nx] and not lab[ny, nx]:
                        lab[ny, nx] = cur
                        q.append((ny, nx))
            if n > best_n:
                best, best_n = cur, n
    if best == 0:
        return np.zeros_like(mask)
    full = np.repeat(np.repeat(lab == best, ds, axis=0), ds, axis=1)
    return full[:h, :w]


def erode1(mask):
    e = mask.copy()
    e[1:, :] &= mask[:-1, :]
    e[:-1, :] &= mask[1:, :]
    e[:, 1:] &= mask[:, :-1]
    e[:, :-1] &= mask[:, 1:]
    return e


def gradient_energy(lum):
    gx = np.abs(np.diff(lum, axis=1))
    gy = np.abs(np.diff(lum, axis=0))
    w = min(gx.shape[1], gy.shape[1])
    h = min(gx.shape[0], gy.shape[0])
    return float((gx[:h, :w].mean() + gy[:h, :w].mean()) * 0.5)


def rgb_to_hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    d = mx - mn
    s = np.where(mx > 1e-5, d / np.maximum(mx, 1e-5), 0.0)
    h = np.zeros_like(mx)
    nz = d > 1e-5
    idx = nz & (mx == r)
    h[idx] = (60.0 * ((g[idx] - b[idx]) / d[idx])) % 360.0
    idx = nz & (mx == g) & (mx != r)
    h[idx] = 60.0 * ((b[idx] - r[idx]) / d[idx]) + 120.0
    idx = nz & (mx == b) & (mx != r) & (mx != g)
    h[idx] = 60.0 * ((r[idx] - g[idx]) / d[idx]) + 240.0
    return h, s, mx


def metrics(img_path, plate_path):
    # Godot 侧若已按模型包围盒裁好（<slug>_crop.png + <slug>_crop_plate.png），优先用紧裁剪，
    # 避免场景里水面/流萤等动态元素被最大连通域误当成棋子。
    crop = img_path[:-4] + '_crop.png'
    crop_plate = img_path[:-4] + '_crop_plate.png'
    if os.path.exists(crop) and os.path.exists(crop_plate):
        img_path, plate_path = crop, crop_plate
    img = load_rgb(img_path)
    plate = load_rgb(plate_path)
    if img.shape != plate.shape:
        plate = np.asarray(Image.fromarray((plate * 255).astype(np.uint8)).resize(
            (img.shape[1], img.shape[0]))).astype(np.float32) / 255.0
    raw = np.abs(img - plate).max(axis=2) > DIFF_THR
    mask = largest_component(raw)
    if mask.sum() < 400:
        return None
    ys, xs = np.nonzero(mask)
    x0, y0 = max(0, int(xs.min()) - 2), max(0, int(ys.min()) - 2)
    x1, y1 = min(img.shape[1], int(xs.max()) + 3), min(img.shape[0], int(ys.max()) + 3)
    sub = img[y0:y1, x0:x1]
    msub = mask[y0:y1, x0:x1]
    inner = erode1(msub)
    if inner.sum() < 30:
        inner = msub
    lum = luminance(sub)
    sel = lum[inner]
    mean_luma = float(sel.mean())
    dark_ratio = float((sel < 0.18).mean())
    white_ratio = float((sel > 0.90).mean())
    clip_ratio = float((sel >= 0.985).mean())
    # 成片死白：先腐蚀去掉 1~2px 的金属/高光细刺，再看是否仍有一片纯白（= 白块）
    flat = (lum >= 0.985) & inner
    flat = erode1(erode1(flat))
    blown_flat_ratio = float(flat.sum() / max(1, inner.sum()))
    detail = gradient_energy(np.where(msub, lum, np.median(lum)))
    p5, p50, p95 = (float(np.percentile(sel, q)) for q in (5, 50, 95))
    # 缩到 60px 高再看：暗色不糊剪影 / 浅色不糊白块
    hpx = y1 - y0
    if hpx > 60:
        sc = 60.0 / hpx
        nw = max(8, int(round((x1 - x0) * sc)))
        small = np.asarray(Image.fromarray((sub * 255).astype(np.uint8)).resize(
            (nw, 60), Image.LANCZOS)).astype(np.float32) / 255.0
        small_m = np.asarray(Image.fromarray(((inner * 255).astype(np.uint8))).resize(
            (nw, 60), Image.BILINEAR)).astype(np.float32) / 255.0 > 0.5
        slum = luminance(small)
        ssel = slum[small_m]
        if ssel.size >= 10:
            mean_luma_60 = float(ssel.mean())
            dark_ratio_60 = float((ssel < 0.18).mean())
            white_ratio_60 = float((ssel > 0.90).mean())
            clip_ratio_60 = float((ssel >= 0.985).mean())
            flat60 = (slum >= 0.985) & small_m
            blown_flat_60 = float(erode1(flat60).sum() / max(1, small_m.sum()))
            detail_60 = gradient_energy(np.where(small_m, slum, np.median(slum)))
        else:
            mean_luma_60, dark_ratio_60, white_ratio_60 = mean_luma, dark_ratio, white_ratio
            clip_ratio_60 = clip_ratio
            blown_flat_60 = blown_flat_ratio
            detail_60 = detail
    else:
        mean_luma_60, dark_ratio_60, white_ratio_60 = mean_luma, dark_ratio, white_ratio
        clip_ratio_60 = clip_ratio
        blown_flat_60 = blown_flat_ratio
        detail_60 = detail
    # 肤色：只看暖色相、中等饱和且不极端的像素
    hh, ss, vv = rgb_to_hsv(sub)
    skin = inner & (hh >= 4) & (hh <= 48) & (ss >= 0.10) & (ss <= 0.70) & (vv >= 0.30) & (vv <= 0.98)
    skin_ratio = float(skin.sum() / max(1, inner.sum()))
    if skin.sum() >= 40:
        skin_hue = float(np.median(hh[skin]))
        skin_sat = float(np.median(ss[skin]))
        skin_val = float(np.median(vv[skin]))
    else:
        skin_hue = skin_sat = skin_val = None
    return {
        'img': img_path,
        'box': [x0, y0, x1, y1],
        'mean_luma': mean_luma, 'dark_ratio': dark_ratio,
        'white_ratio': white_ratio, 'clip_ratio': clip_ratio, 'detail': detail,
        'p5': p5, 'p50': p50, 'p95': p95,
        'mean_luma_60': mean_luma_60, 'dark_ratio_60': dark_ratio_60,
        'white_ratio_60': white_ratio_60, 'clip_ratio_60': clip_ratio_60,
        'blown_flat_ratio': blown_flat_60, 'detail_60': detail_60,
        'skin_hue': skin_hue,
        'skin_hue_dev': (skin_hue - SKIN_HUE_REF) if skin_hue is not None else None,
        'skin_sat': skin_sat, 'skin_val': skin_val,
        'skin_ratio': skin_ratio,
    }


def albedo_stats(slug):
    """albedo 亮度分位数：只用来给职业分「暗/中/浅」，与曝光无关。"""
    lod = os.path.join(ROOT, 'assets', 'pieces_lod', '%s_albedo.png' % slug)
    path = lod if os.path.exists(lod) else None
    if path is None:
        gen = os.path.join(ROOT, 'assets', 'pieces', slug, 'gen')
        if os.path.isdir(gen):
            cands = sorted(f for f in os.listdir(gen) if f.endswith('_albedo.png'))
            if cands:
                path = os.path.join(gen, cands[0])
    if path is None:
        return None, None, 'mid'
    im = Image.open(path).convert('RGB').resize((96, 96))
    rgb = np.asarray(im).astype(np.float32) / 255.0
    lum = luminance(rgb)
    p60 = float(np.percentile(lum, 60))
    p75 = float(np.percentile(lum, 75))
    if p60 < 0.28:
        cls = 'dark'
    elif p75 >= 0.55:
        cls = 'light'
    else:
        cls = 'mid'
    return float(lum.mean()), (p60, p75), cls


def verdict(mode, m, cls):
    """返回失败项列表（空 = PASS）。"""
    t = TARGETS[mode]
    lo, hi = t['mean_luma']
    fails = []
    if m['mean_luma'] < lo:
        fails.append('过暗')
    if m['mean_luma'] > hi:
        fails.append('过亮')
    if m['dark_ratio_60'] > t['dark_ratio_60']:
        fails.append('暗部糊成剪影' if cls == 'dark' else '暗部过重')
    if m['blown_flat_ratio'] > t['blown_flat_ratio']:
        fails.append('死白白块(%.1f%%)' % (m['blown_flat_ratio'] * 100))
    if m['detail_60'] < t['detail_60']:
        fails.append('60px细节不足')
    if m['skin_hue'] is not None and m['skin_ratio'] >= 0.005:
        if not (t['skin_hue'][0] <= m['skin_hue'] <= t['skin_hue'][1]):
            fails.append('肤色偏冷/偏灰(h=%.0f)' % m['skin_hue'])
        if m['skin_sat'] < t['skin_sat_min']:
            fails.append('肤色发灰(s=%.2f)' % m['skin_sat'])
        if not (t['skin_val'][0] <= m['skin_val'] <= t['skin_val'][1]):
            fails.append('肤色明度异常(v=%.2f)' % m['skin_val'])
    return fails


def hint(fails):
    if not fails:
        return '合格'
    if any(f in ('过亮', '近白过多') or f.startswith('死白') for f in fails):
        return '压亮'
    if any(f in ('过暗', '暗部糊成剪影', '暗部过重') for f in fails):
        return '提亮'
    return '调细节'


def find_concept(slug):
    api = os.path.join(ROOT, '_staging', 'api', '%s_ref.png' % slug)
    if os.path.exists(api):
        return api
    cn = os.path.join(ROOT, '_staging', 'refs_cn', slug, 'front.png')
    if os.path.exists(cn):
        return cn
    return None


def crop_thumb(path, box, h):
    im = Image.open(path).convert('RGBA')
    c = im.crop(box)
    sc = h / max(1, c.height)
    return c.resize((max(6, int(c.width * sc)), h), Image.LANCZOS)


def concept_thumb(path, h):
    im = Image.open(path).convert('RGBA')
    bg = Image.new('RGBA', im.size, (22, 26, 34, 255))
    bg.alpha_composite(im)
    sc = h / max(1, bg.height)
    return bg.convert('RGB').resize((max(6, int(bg.width * sc)), h), Image.LANCZOS)


def font(sz):
    for f in (r'C:\Windows\Fonts\msyh.ttc', r'C:\Windows\Fonts\simhei.ttf'):
        if os.path.exists(f):
            try:
                return ImageFont.truetype(f, sz)
            except Exception:
                pass
    return ImageFont.load_default()


def fmt_num(v, nd=2):
    if v is None:
        return '--'
    if isinstance(v, (int, float)):
        return ('%.' + str(nd) + 'f') % v
    return str(v)


def load_manifest(base):
    mp = os.path.join(base, 'manifest.json')
    if os.path.exists(mp):
        with open(mp, encoding='utf-8') as f:
            return json.load(f)
    return {}


def build_rows(base):
    plate_board = os.path.join(base, 'board', '_plate.png')
    plate_prev = os.path.join(base, 'preview', '_plate.png')
    rows = []
    for slug in SLUGS:
        b = os.path.join(base, 'board', '%s.png' % slug)
        v = os.path.join(base, 'preview', '%s.png' % slug)
        bm = metrics(b, plate_board) if os.path.exists(b) else None
        vm = metrics(v, plate_prev) if os.path.exists(v) else None
        al, pct, cls = albedo_stats(slug)
        rows.append({'slug': slug, 'albedo': al, 'pct': pct, 'cls': cls,
                     'board': bm, 'preview': vm})
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir', required=True)
    ap.add_argument('--before', default='', help='调整前的目录，用于出调整前后对照')
    ap.add_argument('--tag', default='当前')
    ap.add_argument('--concept-height', type=int, default=200)
    args = ap.parse_args()
    base = args.dir
    man = load_manifest(base)
    rows = build_rows(base)

    # CSV
    csv_path = os.path.join(base, 'report.csv')
    with open(csv_path, 'w', newline='', encoding='utf-8-sig') as f:
        w = csv.writer(f)
        w.writerow(['slug', 'class', 'albedo_luma', 'light'] + CSV_KEYS +
                   ['verdict', 'hint'])
        for r in rows:
            for mode in ('board', 'preview'):
                m = r[mode]
                if m is None:
                    w.writerow([r['slug'], r['cls'], fmt_num(r['albedo'], 3), mode] +
                               [''] * len(CSV_KEYS) + ['MISSING', '-'])
                    continue
                fails = verdict(mode, m, r['cls'])
                vals = ['' if m[k] is None else
                        ('%.4f' % m[k] if isinstance(m[k], float) else m[k])
                        for k in CSV_KEYS]
                w.writerow([r['slug'], r['cls'], fmt_num(r['albedo'], 3), mode] + vals +
                           ['PASS' if not fails else 'FAIL:' + '/'.join(fails), hint(fails)])

    # 对照表
    H = 92
    CH = args.concept_height
    row_h = CH + 34
    col_w = [CH + 26, 112, 244, 150, 496]
    width = sum(col_w) + 10
    img = Image.new('RGB', (width, row_h * len(rows) + 100), (16, 18, 24))
    d = ImageDraw.Draw(img)
    f14, f16, f12 = font(15), font(17), font(12)
    title = '%s · 角色调色/曝光（棋盘 %s · 预览 %s）' % (
        args.tag, man.get('theme', '?'),
        '2048' if man.get('tex_max') == 2048 else str(man.get('tex_max')))
    d.text((10, 10), title, font=f16, fill=(255, 220, 140))
    d.text((10, 32), '口径：最大连通域掩码、60px 缩放、肤色取 HSV 中位数', font=f12,
           fill=(140, 148, 162))
    d.text((10, 56), '靶值 棋盘：均值 .18-.72 · 暗部60 ≤50%（暗色职业不糊剪影） · '
                     '死白60 ≤2%（浅色职业不糊白块） · 细节60 ≥.030 · '
                     '肤色 h 10-42° s ≥.14', font=f12, fill=(120, 200, 230))
    d.text((10, 74), '靶值 预览：均值 .16-.66 · 暗部60 ≤55% · 死白60 ≤2% · 细节60 ≥.028 · '
                     '肤色 h 10-42° s ≥.14', font=f12, fill=(120, 200, 230))
    xb60 = col_w[0] + 6
    xbig = xb60 + col_w[1] + 2
    xprev = xbig + col_w[2] + 4
    xnum = xprev + col_w[3] + 6
    for i, r in enumerate(rows):
        y = 100 + i * row_h
        d.line([(0, y), (width, y)], fill=(40, 44, 52))
        cp = find_concept(r['slug'])
        if cp:
            th = concept_thumb(cp, CH)
            img.paste(th, (8 + (CH + 26 - th.width) // 2, y + (row_h - CH) // 2))
        else:
            d.text((18, y + CH // 2), '无概念图', font=f12, fill=(120, 124, 134))
        d.text((xb60, y + 2), r['slug'], font=f14, fill=(230, 236, 246))
        d.text((xb60, y + 21), 'albedo %s · %s' % (fmt_num(r['albedo']), r['cls']),
               font=f12, fill=(150, 158, 172))
        # 棋盘：60px 缩略 + 原尺寸裁剪
        if r['board']:
            bb = r['board']['box']
            bp = r['board'].get('img') or os.path.join(base, 'board', '%s.png' % r['slug'])
            img.paste(crop_thumb(bp, bb, H), (xb60, y + 42))
            img.paste(crop_thumb(bp, bb, CH - 6), (xbig, y + 6))
            bf = verdict('board', r['board'], r['cls'])
            d.text((xb60, y + 42 + H + 2), '棋盘 60px', font=f12, fill=(150, 158, 172))
            d.text((xbig, y + CH + 4), '棋盘 ' + ('PASS' if not bf else 'FAIL'),
                   font=f12, fill=(120, 220, 150) if not bf else (255, 140, 120))
        # 预览台
        if r['preview']:
            vb = r['preview']['box']
            vp = r['preview'].get('img') or os.path.join(base, 'preview', '%s.png' % r['slug'])
            img.paste(crop_thumb(vp, vb, CH - 6), (xprev + 4, y + 6))
            vf = verdict('preview', r['preview'], r['cls'])
            d.text((xprev + 4, y + CH + 4), '预览 ' + ('PASS' if not vf else 'FAIL'),
                   font=f12, fill=(120, 220, 150) if not vf else (255, 140, 120))
        # 数值（60px 口径为主）
        for j, mode in enumerate(('board', 'preview')):
            m = r[mode]
            yy = y + 10 + j * 70
            if m is None:
                d.text((xnum, yy), '%s: 缺失' % mode, font=f12, fill=(255, 140, 120))
                continue
            fails = verdict(mode, m, r['cls'])
            txt = 'L%s 暗%s%% 白%s%% 死白%s%% 细节%s  P5/50/95 %s/%s/%s' % (
                fmt_num(m['mean_luma_60']), fmt_num(m['dark_ratio_60'] * 100, 0),
                fmt_num(m['white_ratio_60'] * 100, 1),
                fmt_num(m['blown_flat_ratio'] * 100, 1), fmt_num(m['detail_60'], 3),
                fmt_num(m['p5']), fmt_num(m['p50']), fmt_num(m['p95']))
            d.text((xnum, yy), ('棋盘 ' if mode == 'board' else '预览 ') + txt,
                   font=f12, fill=(210, 216, 228))
            sk = '60px · 肤色 h=%s s=%s v=%s (%s%%)' % (
                fmt_num(m['skin_hue'], 0), fmt_num(m['skin_sat']), fmt_num(m['skin_val']),
                fmt_num(m['skin_ratio'] * 100, 0))
            d.text((xnum, yy + 19), sk, font=f12, fill=(160, 168, 182))
            if fails:
                d.text((xnum, yy + 38), '× ' + '/'.join(fails) + ' → ' + hint(fails),
                       font=f12, fill=(255, 150, 130))
            else:
                d.text((xnum, yy + 38), '合格', font=f12, fill=(120, 220, 150))
    out = os.path.join(base, 'report.png')
    img.save(out)
    print('REPORT ', out)
    print('CSV    ', csv_path)
    for mode in ('board', 'preview'):
        fails = [(r['slug'], verdict(mode, r[mode], r['cls'])) for r in rows
                 if r[mode] and verdict(mode, r[mode], r['cls'])]
        print('MODE %s: %d/%d PASS' % (mode, len(rows) - len(fails), len(rows)))
        for slug, fs in fails:
            print('   FAIL %-16s %s' % (slug, '/'.join(fs)))
    # 调整前后对照：数值差异 + 建议增益
    if args.before:
        diff_rows = diff_report(args.before, base, rows)
        print_diff(diff_rows, args.before, base)
    return 0


## (字段, 标签, 小数位, 是否百分比)
DIFF_METRICS = [('mean_luma_60', '亮度', 2, False), ('dark_ratio_60', '暗部', 1, True),
                ('white_ratio_60', '近白', 1, True), ('blown_flat_ratio', '死白', 1, True),
                ('detail_60', '细节', 3, False), ('skin_hue', '肤色h', 1, False)]


def diff_val(k, v, nd, pct):
    if v is None:
        return '--'
    return fmt_num(v * 100 if pct else v, nd) + ('%' if pct else '')


def diff_report(before_dir, after_dir, after_rows):
    before = {r['slug']: r for r in build_rows(before_dir)}
    out = []
    for a in after_rows:
        b = before.get(a['slug'])
        row = {'slug': a['slug'], 'cls': a['cls'], 'gain_before': None, 'gain_after': None}
        mb = load_manifest(before_dir).get('pieces', [])
        ma = load_manifest(after_dir).get('pieces', [])
        row['gain_before'] = next((p.get('gain') for p in mb if p.get('slug') == a['slug']), None)
        row['gain_after'] = next((p.get('gain') for p in ma if p.get('slug') == a['slug']), None)
        for mode in ('board', 'preview'):
            m0 = b[mode] if b else None
            m1 = a[mode]
            row[mode] = (m0, m1)
        out.append(row)
    return out


def print_diff(rows, before_dir, after_dir):
    print('\n调整前后（%s -> %s）' % (before_dir, after_dir))
    for r in rows:
        seg = []
        for mode in ('board', 'preview'):
            m0, m1 = r[mode]
            if m0 is None or m1 is None:
                seg.append('%s 缺失' % mode)
                continue
            parts = []
            for k, label, nd, pct in DIFF_METRICS:
                v0, v1 = m0.get(k), m1.get(k)
                if v0 is None or v1 is None:
                    continue
                parts.append('%s %s→%s' % (label, diff_val(k, v0, nd, pct),
                                          diff_val(k, v1, nd, pct)))
            seg.append('%s %s' % (mode, ' '.join(parts)))
        g = ''
        if r['gain_before'] is not None or r['gain_after'] is not None:
            g = ' gain %s→%s' % (fmt_num(r['gain_before'], 3), fmt_num(r['gain_after'], 3))
        print('%-16s %s  %s%s' % (r['slug'], r['cls'], ' | '.join(seg), g))


if __name__ == '__main__':
    sys.exit(main())
