# -*- coding: utf-8 -*-
"""批量去除脸部/头部贴图上的白斑（AI 图集常见：脸上一块块死白）。

只处理"头部"纹素，并且只替换比邻域中位亮度明显偏亮的像素，
眼睛/眉毛/嘴这类暗部完全不受影响。

用法：
  python despeckle_faces.py --all --dry-run
  python despeckle_faces.py --all
"""
import argparse
import io
import os
import sys

import numpy as np
import trimesh
from PIL import Image
from scipy import ndimage as ndi

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__))))
from lift_albedo import parse_glb, write_glb  # noqa: E402
import repaint_piece as rp  # noqa: E402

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


def write_image(path, arr, img_index):
    js, bn = parse_glb(path)
    buf = io.BytesIO()
    Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).save(buf, format='PNG', compress_level=6)
    new = buf.getvalue()
    new += b'\x00' * (-len(new) % 4)
    im = js['images'][img_index]
    bv_i = im['bufferView']
    bv = js['bufferViews'][bv_i]
    off = bv.get('byteOffset', 0)
    ln = bv['byteLength']
    delta = len(new) - ln
    bn2 = bn[:off] + new + bn[off + ln:]
    bv['byteLength'] = len(new)
    for i, b in enumerate(js['bufferViews']):
        if i != bv_i and b.get('byteOffset', 0) > off:
            b['byteOffset'] = b.get('byteOffset', 0) + delta
    js['buffers'][0]['byteLength'] = len(bn2)
    write_glb(path, js, bn2)


def run(path, dry=False, size=9, thresh=0.10):
    m = trimesh.load(path, force='mesh')
    arr = np.asarray(m.visual.material.baseColorTexture.convert('RGB'), np.float32) / 255.0
    W = arr.shape[0]
    pos = rp.texel_positions(m, W)
    cov = np.isfinite(pos[..., 0])
    Y = np.where(cov, pos[..., 1], -1e9)
    H = float(np.nanmax(Y[cov])) if cov.any() else 156.0
    head = cov & (Y > 0.70 * H)
    if head.sum() < 500:
        return 0, 0
    lum = arr @ np.array([0.299, 0.587, 0.114], np.float32)
    med = ndi.median_filter(arr, size=(size, size, 1))
    med_lum = med @ np.array([0.299, 0.587, 0.114], np.float32)
    hot = head & (lum > med_lum + thresh) & (lum > 0.55)
    out = arr.copy()
    out[hot] = med[hot]
    if not dry and hot.any():
        write_image(path, out, 0)
    return int(hot.sum()), int(head.sum())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id', action='append', default=[])
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--dry-run', action='store_true')
    a = ap.parse_args()
    for slug in (SLUGS if a.all else a.id):
        p = chosen_glb(slug)
        if not p:
            print('MISSING', slug)
            continue
        hot, head = run(p, a.dry_run)
        print('%-14s head=%8d speck=%7d (%.2f%%)' % (slug, head, hot, 100.0 * hot / max(head, 1)))


if __name__ == '__main__':
    main()
