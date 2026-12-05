# -*- coding: utf-8 -*-
"""画质分级资产流水线（换模型后可一键重跑）

做两件事，仓库里的 4096 母版一个字节都不动：
  1) 给所有棋子 GLB 的导入设置打上 gltf/embedded_image_handling=0，
     这样运行时只加载我们自己的 albedo，不再加载 GLB 内嵌的 3 张大图；
  2) 为每个正式棋子生成 2048 albedo 母版到 assets/pieces_lod/，
     标准发布包只带这些 2048 图，PC 满血包继续用 assets/pieces 下的 4096 原图。

用法（模型线交付后）：
  python tools/piecepipe/make_lod_albedo.py
  "C:/.../Godot_v4.3-stable_win64.exe" --headless --editor --quit --path .
  # 然后再执行 export，不要直接手改 assets/pieces 下的 png / glb

可选：--size 2048 / --no-discard / --prune / --dry-run
"""
import argparse
import os
import re
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PIECES = os.path.join(ROOT, 'assets', 'pieces')
OUT = os.path.join(ROOT, 'assets', 'pieces_lod')

SLUGS = [
    'swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
    'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong',
    'clay_knight', 'clay_mage', 'clay_archer', 'clay_king', 'clay_assassin',
    'clay_guard', 'clay_valkyrie', 'clay_mech', 'clay_alchemist',
    'clay_bard', 'clay_ninja', 'clay_dragoon',
]
## 模型线正在重做的六件：先不产出 2048，等新模型落定后加 --include-pending 一次补齐
PENDING_REBUILD = {'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi', 'jiguan'}
# 与 Arena.default_piece_asset_path 的优先顺序保持一致
PREFER = {'swordsman': 'final_swordsman_hy3d.glb'}


def candidate_glbs(slug):
    gen = os.path.join(PIECES, slug, 'gen')
    if slug in PREFER:
        yield PREFER[slug]
    for cand in ('final_%s.glb' % slug, 'final_%s_hy3d.glb' % slug,
                 'final_%s_ai3d.glb' % slug):
        yield cand


def chosen_glb(slug):
    gen = os.path.join(PIECES, slug, 'gen')
    for cand in candidate_glbs(slug):
        if os.path.exists(os.path.join(gen, cand)):
            return cand
    return None


def albedo_for(slug, glb):
    """取与正式 GLB 同一份的 albedo。

    优先用同名且不比 GLB 旧的 _albedo.png；否则直接从 GLB 内嵌 baseColor 抽一张，
    避免旧模型留下的同名 albedo（或别的模型的 albedo）串档。
    """
    gen = os.path.join(PIECES, slug, 'gen')
    glb_path = os.path.join(gen, glb)
    base = os.path.splitext(glb)[0]
    exact = os.path.join(gen, base + '_albedo.png')
    if os.path.exists(exact) and os.path.getmtime(exact) >= os.path.getmtime(glb_path):
        return exact
    got = extract_albedo(glb_path, exact)
    if got:
        return got
    if os.path.exists(exact):
        return exact
    found = sorted(
        [os.path.join(gen, f) for f in os.listdir(gen) if f.endswith('_albedo.png')],
        key=lambda p: os.path.getmtime(p), reverse=True)
    return found[0] if found else None


def extract_albedo(glb_path, dst):
    """把 GLB 内嵌的第一张 PNG（baseColor）导出成同名 _albedo.png。"""
    import io
    import json
    import struct
    d = open(glb_path, 'rb').read()
    magic, _ver, total = struct.unpack('<III', d[:12])
    if magic != 0x46546C67:
        return None
    off, js, bn = 12, None, None
    while off < total:
        ln, kind = struct.unpack('<II', d[off:off + 8])
        chunk = d[off + 8: off + 8 + ln]
        if kind == 0x4E4F534A:
            js = json.loads(chunk)
        elif kind == 0x004E4942:
            bn = chunk
        off += 8 + ln
    for img in (js or {}).get('images', []):
        if img.get('mimeType') == 'image/png':
            bv = js['bufferViews'][img['bufferView']]
            o = bv.get('byteOffset', 0)
            raw = bn[o:o + bv['byteLength']]
            im = Image.open(io.BytesIO(raw)).convert('RGB')
            im.save(dst, format='PNG', optimize=True)
            print('EXTRACT      %s -> %s' % (os.path.basename(glb_path),
                                             os.path.basename(dst)))
            return dst
    return None


def set_discard(dry_run):
    changed = 0
    missing = 0
    for dp, _, fs in os.walk(PIECES):
        for f in fs:
            if not f.endswith('.glb.import'):
                continue
            p = os.path.join(dp, f)
            s = open(p, encoding='utf-8').read()
            if 'gltf/embedded_image_handling=0' in s:
                continue
            if 'gltf/embedded_image_handling=' in s:
                s2 = re.sub(r'gltf/embedded_image_handling=\d+',
                            'gltf/embedded_image_handling=0', s)
            else:
                s2 = s.rstrip('\n') + '\ngltf/embedded_image_handling=0\n'
            if not dry_run:
                open(p, 'w', encoding='utf-8', newline='\n').write(s2)
            changed += 1
    for slug in SLUGS:
        gen = os.path.join(PIECES, slug, 'gen')
        if not os.path.isdir(gen):
            continue
        for f in os.listdir(gen):
            if f.endswith('.glb') and not os.path.exists(os.path.join(gen, f + '.import')):
                missing += 1
    print('DISCARD updated=%d%s' % (changed, ' (dry-run)' if dry_run else ''))
    if missing:
        print('WARN %d 个 GLB 还没有 .import（先让 Godot 导入一次，再重跑本脚本）' % missing)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--size', type=int, default=2048)
    ap.add_argument('--no-discard', action='store_true')
    ap.add_argument('--prune', action='store_true', help='删除当前棋子集合之外的旧 LOD 文件')
    ap.add_argument('--include-pending', action='store_true',
                    help='把待重做的六件也一起生成（新模型落定后用）')
    ap.add_argument('--dry-run', action='store_true')
    args = ap.parse_args()

    os.makedirs(OUT, exist_ok=True)
    done, total_in, total_out, keep = 0, 0, 0, set()
    for slug in SLUGS:
        if slug in PENDING_REBUILD and not args.include_pending:
            print('PENDING      %s（等新模型）' % slug)
            continue
        glb = chosen_glb(slug)
        if glb is None:
            print('MISSING GLB  ', slug)
            continue
        src = albedo_for(slug, glb)
        if src is None:
            print('MISSING ALBEDO', slug)
            continue
        base = os.path.splitext(glb)[0]
        dst = os.path.join(OUT, base + '_albedo.png')
        keep.add(os.path.basename(dst))
        if args.dry_run:
            print('%s -> %s' % (os.path.relpath(src, ROOT), os.path.relpath(dst, ROOT)))
            continue
        im = Image.open(src)
        if im.mode not in ('RGB', 'RGBA'):
            im = im.convert('RGBA')
        if im.size == (args.size, args.size):
            im2 = im
        else:
            im2 = im.resize((args.size, args.size), Image.LANCZOS)
        im2.save(dst, format='PNG', optimize=True)
        total_in += os.path.getsize(src)
        total_out += os.path.getsize(dst)
        done += 1
        print('%-16s %dx%d -> %d  %6.2fMB -> %5.2fMB' % (
            slug, im.size[0], im.size[1], args.size,
            os.path.getsize(src) / 1048576.0, os.path.getsize(dst) / 1048576.0))

    if args.prune and not args.dry_run:
        removed = 0
        for f in os.listdir(OUT):
            if f.endswith('.png') and f not in keep:
                os.remove(os.path.join(OUT, f))
                imp = os.path.join(OUT, f + '.import')
                if os.path.exists(imp):
                    os.remove(imp)
                removed += 1
        print('PRUNE removed=%d' % removed)

    if not args.no_discard:
        set_discard(args.dry_run)

    if not args.dry_run:
        print('DONE %d/%d  albedo %.1fMB -> %.1fMB  (LOD dir %s)' % (
            done, len(SLUGS), total_in / 1048576.0, total_out / 1048576.0,
            os.path.relpath(OUT, ROOT)))
        print('NEXT: godot --headless --editor --quit --path . 然后重新导出')
    return 0


if __name__ == '__main__':
    sys.exit(main())
