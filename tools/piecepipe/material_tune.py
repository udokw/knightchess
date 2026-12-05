# -*- coding: utf-8 -*-
"""材质曝光校正：把 AI 生成的 metallicRoughness 拉回合理区间。

AI 3D 接口给的图集常见问题：整件都被画成半金属（B≈0.35~0.45），
在没有环境光照的预览/对局里就表现为"满脸发白、披风糊成一片亮块"。
人形棋子绝大多数是布料/皮肤/木石（非金属），只有金饰该保留金属感。

规则（只在 MR 图上改，baseColor/几何不动）：
  金饰: 暖且饱和 (r>g>b, sat>0.22, lum>0.30)  -> metallic 0.75, roughness 0.35
  其余: metallic 钳到 <=0.05，roughness 钳到 [0.55, 0.95]（保留原图相对变化）
同时显式写 metallicFactor/roughnessFactor=1，避免 glTF 默认值把贴图放大。

用法：
  python material_tune.py --id diwang
  python material_tune.py --all
  python material_tune.py --all --dry-run
"""
import argparse
import io
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lift_albedo import parse_glb, write_glb  # noqa: E402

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


def read_png(js, bn, idx):
    bv = js['bufferViews'][js['images'][idx]['bufferView']]
    o = bv.get('byteOffset', 0)
    raw = bn[o:o + bv['byteLength']]
    return np.asarray(Image.open(io.BytesIO(raw)).convert('RGB'), np.float32) / 255.0


def png_bytes(arr):
    buf = io.BytesIO()
    Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).save(
        buf, format='PNG', compress_level=6)
    b = buf.getvalue()
    return b + b'\x00' * (-len(b) % 4)


def write_image(path, arr, img_index):
    js, bn = parse_glb(path)
    new = png_bytes(arr)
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


def tune(path, dry=False):
    js, bn = parse_glb(path)
    mat = js['materials'][0]['pbrMetallicRoughness']
    if 'metallicRoughnessTexture' not in mat:
        return None
    ti = mat['metallicRoughnessTexture']['index']
    mi = js['textures'][ti]['source']
    bi = next((i for i, im in enumerate(js['images']) if im.get('mimeType') == 'image/png'
               and i != mi), 0)
    base = read_png(js, bn, bi if bi != mi else 0)
    mr = read_png(js, bn, mi)
    lum = base @ np.array([0.299, 0.587, 0.114], np.float32)
    sat = base.max(2) - base.min(2)
    gold = (sat > 0.32) & (lum > 0.42) & ((base[..., 0] - base[..., 2]) > 0.20) & (base[..., 2] < 0.45)
    metal = mr[..., 2].copy()
    rough = mr[..., 1].copy()
    before_m = float(metal.mean())
    metal = np.where(gold, np.minimum(np.maximum(metal, 0.55), 0.80), np.minimum(metal, 0.05))
    rough = np.where(gold, 0.38, np.clip(rough, 0.55, 0.95))
    out = mr.copy()
    out[..., 1] = rough
    out[..., 2] = metal
    if dry:
        return before_m, float(metal.mean()), int(gold.sum())
    mat['metallicFactor'] = 1.0
    mat['roughnessFactor'] = 1.0
    write_glb(path, js, bn)
    write_image(path, out, mi)
    return before_m, float(metal.mean()), int(gold.sum())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id', action='append', default=[])
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--dry-run', action='store_true')
    args = ap.parse_args()
    targets = SLUGS if args.all else args.id
    for slug in targets:
        p = chosen_glb(slug)
        if not p:
            print('MISSING      ', slug)
            continue
        r = tune(p, args.dry_run)
        if r is None:
            print('NO-MR        ', slug)
            continue
        print('%-14s metal %.2f -> %.2f  gold_texels=%d%s' % (
            slug, r[0], r[1], r[2], '  (dry)' if args.dry_run else ''))


if __name__ == '__main__':
    main()
