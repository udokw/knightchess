"""把深色职业的 baseColor 贴图做轻微提亮（gamma），原地回写 GLB。

只动 baseColor 的 PNG 字节，网格/UV/法线/金属粗糙图一律不碰。
原件备份到 _staging/albedo_backup/<name>.glb（仓库内但不参与 Godot 导入的目录）。

用法：python lift_albedo.py <piece.glb> [--gamma 0.85] [--out <path>]
"""
import argparse
import json
import os
import struct

import numpy as np
from PIL import Image

ROOT = r'g:\AI\app逆向\KnightChessGodot'
BACKUP = r'G:\AI\albedo_backup'


def parse_glb(path):
    d = open(path, 'rb').read()
    magic, ver, total = struct.unpack('<III', d[:12])
    assert magic == 0x46546C67, 'not GLB'
    off = 12
    js, bn = None, None
    while off < total:
        ln, kind = struct.unpack('<II', d[off:off + 8])
        data = d[off + 8: off + 8 + ln]
        if kind == 0x4E4F534A:
            js = json.loads(data)
        elif kind == 0x004E4942:
            bn = data
        off += 8 + ln
    return js, bn


def write_glb(path, js, bn):
    jb = json.dumps(js, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    jb += b' ' * (-len(jb) % 4)
    bp = bn + b'\x00' * (-len(bn) % 4)
    total = 12 + 8 + len(jb) + 8 + len(bp)
    out = struct.pack('<III', 0x46546C67, 2, total)
    out += struct.pack('<II', len(jb), 0x4E4F534A) + jb
    out += struct.pack('<II', len(bp), 0x004E4942) + bp
    open(path, 'wb').write(out)


def lift(path, gamma, out_path=None):
    js, bn = parse_glb(path)
    imgs = js.get('images', [])
    base = next(i for i in imgs if i.get('mimeType') == 'image/png')
    bv_i = base['bufferView']
    bv = js['bufferViews'][bv_i]
    off = bv.get('byteOffset', 0)
    ln = bv['byteLength']
    png = bn[off:off + ln]
    im = Image.open(__import__('io').BytesIO(png)).convert('RGB')
    a = np.asarray(im, np.float32) / 255.0
    lum = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
    before = float(lum.mean())
    a2 = np.power(a, gamma)
    im2 = Image.fromarray((np.clip(a2, 0, 1) * 255).astype(np.uint8), 'RGB')
    import io
    buf = io.BytesIO()
    im2.save(buf, format='PNG', compress_level=6)
    new = buf.getvalue()
    new += b'\x00' * (-len(new) % 4)
    delta = len(new) - ln
    bn2 = bn[:off] + new + bn[off + ln:]
    bv['byteLength'] = len(new)
    for i, v in enumerate(js['bufferViews']):
        if i != bv_i and v.get('byteOffset', 0) > off:
            v['byteOffset'] = v.get('byteOffset', 0) + delta
    js['buffers'][0]['byteLength'] = len(bn2)
    lum2 = float((0.299 * a2[..., 0] + 0.587 * a2[..., 1] + 0.114 * a2[..., 2]).mean())
    os.makedirs(BACKUP, exist_ok=True)
    dst = out_path or path
    if dst == path:
        bak = os.path.join(BACKUP, os.path.basename(path))
        if not os.path.exists(bak):
            open(bak, 'wb').write(open(path, 'rb').read())
    write_glb(dst, js, bn2)
    print('%s  gamma=%.2f  lum %.3f -> %.3f  %s' % (
        os.path.basename(path), gamma, before, lum2, 'OK' if os.path.exists(dst) else 'FAIL'))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('glb')
    ap.add_argument('--gamma', type=float, default=0.85)
    ap.add_argument('--out', default='')
    a = ap.parse_args()
    lift(a.glb, a.gamma, a.out or None)


if __name__ == '__main__':
    main()
