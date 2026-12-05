"""24 角色验收汇总：四视图 / 60px / 24 总览 / 双闸门表 / 整盘图。

出图（Godot）与拼图（PIL）分开走，闸门直接复用 qa_piece_v3，不自证。

用法：
  python tools\\piecepipe\\make_showcase.py --views            # 只出四视图 + 60px
  python tools\\piecepipe\\make_showcase.py --all              # 四视图 + 60px + 总览 + 闸门表 + 整盘图

产出（screenshots/pieces24/）：
  views/<id>_sheet.png   1000×1000 四正交视图
  views/<id>_front.png   单张正视（60px 缩略图来源）
  thumb60/<id>_60.png    高 60px 的棋盘尺寸剪影
  overview_24.png        4×6 总览（每格四视图 + 名称）
  gates.md               双闸门表
  board_overview.png     整盘图（Godot --showcase）
"""
import argparse
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw

ROOT = r'g:\AI\app逆向\KnightChessGodot'
GODOT = r'G:\AI\tools\godot43\Godot_v4.3-stable_win64.exe'
OUT = os.path.join(ROOT, 'screenshots', 'pieces24')
FONT = os.path.join(ROOT, 'assets', 'fonts', 'NotoSansSC-Regular.otf')

IDS = [
    'swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
    'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong',
    'clay_knight', 'clay_mage', 'clay_archer', 'clay_king', 'clay_assassin',
    'clay_guard', 'clay_valkyrie', 'clay_mech', 'clay_alchemist',
    'clay_bard', 'clay_ninja', 'clay_dragoon',
]
CN = {
    'swordsman': '剑客', 'daoshi': '道士', 'gongshou': '弓手', 'diwang': '帝王',
    'anqi': '暗器', 'biaoshi': '镖师', 'nvjiang': '女将', 'jiguan': '机关师',
    'danshi': '丹士', 'yueshi': '乐师', 'yingwei': '影卫', 'yulong': '御龙',
    'clay_knight': '骑士', 'clay_mage': '法师', 'clay_archer': '弓手',
    'clay_king': '国王', 'clay_assassin': '刺客', 'clay_guard': '守卫',
    'clay_valkyrie': '女武神', 'clay_mech': '机械兵', 'clay_alchemist': '炼金术士',
    'clay_bard': '吟游诗人', 'clay_ninja': '忍者', 'clay_dragoon': '龙骑士',
}


def model_path(pid):
    """与游戏内 Arena.default_piece_asset_path 完全一致：
    人工偏好(swordsman=hy3d) > final_<slug> > final_<slug>_hy3d > final_<slug>_ai3d。
    出图必须用游戏真正加载的那一份，否则验收的是别的模型。"""
    base = os.path.join(ROOT, 'assets', 'pieces', pid, 'gen')
    prefer = {'swordsman': 'final_swordsman_hy3d.glb'}
    if pid in prefer:
        p = os.path.join(base, prefer[pid])
        if os.path.exists(p):
            return p
    for name in ('final_%s.glb' % pid, 'final_%s_hy3d.glb' % pid,
                 'final_%s_ai3d.glb' % pid):
        p = os.path.join(base, name)
        if os.path.exists(p):
            return p
    return None


def godot_shot(res_path, view, shot_abs, res=1000, extra=None):
    cmd = [GODOT, '--path', ROOT, '--resolution', '%dx%d' % (res, res),
           'swordsman_preview.tscn', '--',
           '--model=%s' % res_path, '--view=%s' % view, '--shot=%s' % shot_abs,
           '--nostage', '--light=soft']
    if extra:
        cmd += extra
    r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    return r.returncode == 0 and os.path.exists(shot_abs)


def render_views(pid):
    mp = model_path(pid)
    if not mp:
        print('[skip] %s: 无模型' % pid, flush=True)
        return False
    rel = 'res://' + os.path.relpath(mp, ROOT).replace('\\', '/')
    vd = os.path.join(OUT, 'views')
    os.makedirs(vd, exist_ok=True)
    sheet = os.path.join(vd, '%s_sheet.png' % pid)
    front = os.path.join(vd, '%s_front.png' % pid)
    back = os.path.join(vd, '%s_back.png' % pid)
    ok1 = godot_shot(rel, 'sheet', sheet, extra=['--angles=0,90,180,270'])
    ok2 = godot_shot(rel, 'hero', front, extra=['--yaw=0', '--bg=alpha'])
    ok3 = godot_shot(rel, 'hero', back, extra=['--yaw=180', '--bg=alpha'])
    print('[view] %s sheet=%s front=%s back=%s' % (pid, ok1, ok2, ok3), flush=True)
    return ok1 and ok2 and ok3


def thumb60(pid):
    src = os.path.join(OUT, 'views', '%s_front.png' % pid)
    if not os.path.exists(src):
        return False
    im = Image.open(src).convert('RGBA')
    box = im.split()[3].getbbox()
    if not box:
        return False
    im = im.crop(box)
    tw = max(1, int(round(im.width * 60.0 / max(im.height, 1))))
    im = im.resize((tw, 60), Image.LANCZOS)
    td = os.path.join(OUT, 'thumb60')
    os.makedirs(td, exist_ok=True)
    im.save(os.path.join(td, '%s_60.png' % pid))
    return True


def overview():
    cell = 360
    pad = 18
    lab = 34
    cols, rows = 4, 6
    W = cols * (cell + pad) + pad
    H = rows * (cell + lab + pad) + pad
    board = Image.new('RGB', (W, H), (18, 22, 30))
    d = ImageDraw.Draw(board)
    try:
        from PIL import ImageFont
        f = ImageFont.truetype(FONT, 26)
    except Exception:
        f = None
    for i in range(24):
        pid = IDS[i]
        cx = pad + (i % cols) * (cell + pad)
        cy = pad + (i // cols) * (cell + lab + pad)
        sheet = os.path.join(OUT, 'views', '%s_sheet.png' % pid)
        if os.path.exists(sheet):
            im = Image.open(sheet).convert('RGB').resize((cell, cell), Image.LANCZOS)
            board.paste(im, (cx, cy))
        else:
            d.rectangle([cx, cy, cx + cell, cy + cell], outline=(120, 60, 60), width=2)
        label = '%02d %s  %s' % (i + 1, pid, CN.get(pid, ''))
        d.text((cx + 4, cy + cell + 4), label, fill=(220, 226, 236), font=f)
    os.makedirs(OUT, exist_ok=True)
    out = os.path.join(OUT, 'overview_24.png')
    board.save(out)
    print('[overview]', out, board.size, flush=True)
    return out


def gates_table():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import qa_piece_v3 as Q
    import api_hunyuan as hy
    import importlib
    import io
    import contextlib
    rows = []
    for pid in IDS:
        mp = model_path(pid)
        if not mp:
            rows.append((pid, '缺模型', '', '', '', ''))
            continue
        buf = io.StringIO()
        try:
            rp = hy.ref_source(pid)
            ref = hy.concept_head_ratio_file(rp) if rp else None
        except Exception:
            ref = None
        with contextlib.redirect_stdout(buf):
            nfail = Q.check(mp, ref)
        lines = [ln.strip() for ln in buf.getvalue().splitlines() if ln.strip()]
        hdr = next((ln for ln in lines if ln.startswith('verts=')), '')
        g = {}
        for ln in lines:
            if ln.startswith('['):
                tag = ln.split(']')[0][1:]
                name = ln.split(']')[1].strip().split('  ')[0].split(' ')[0]
                g[name] = tag
        fails = [ln.split(']')[1].strip() for ln in lines
                 if ln.startswith('[FAIL]')]
        # 闸门2：肉眼项（四视图/60px 是否已产出）
        sheet = os.path.exists(os.path.join(OUT, 'views', '%s_sheet.png' % pid))
        t60 = os.path.exists(os.path.join(OUT, 'thumb60', '%s_60.png' % pid))
        rows.append((pid, hdr, 'PASS' if nfail == 0 else 'FAIL(%d)' % nfail,
                     '; '.join(fails), '✓' if sheet else '—', '✓' if t60 else '—'))
    md = ['# 24 角色双闸门表', '',
          '闸门 1 = `qa_piece_v3.py`（几何/贴图/头身比/圆盘/剪影，自动判定，可复算）',
          '闸门 2 = 肉眼复核（四视图 + 60px 剪影，人工判定）', '',
          '| # | 角色 | 尺寸/面数 | 闸门1 | 未过项 | 四视图 | 60px |',
          '|---|---|---|---|---|---|---|']
    for i, (pid, hdr, g1, fails, sh, t60) in enumerate(rows, 1):
        md.append('| %d | %s %s | %s | %s | %s | %s | %s |'
                  % (i, pid, CN.get(pid, ''), hdr.replace('|', ' '), g1,
                     fails.replace('|', ' ') or '—', sh, t60))
    out = os.path.join(OUT, 'gates.md')
    os.makedirs(OUT, exist_ok=True)
    open(out, 'w', encoding='utf-8').write('\n'.join(md) + '\n')
    print('[gates]', out, flush=True)
    return out


def import_assets():
    """Godot 只认已导入的 res:// 资源；新写入的 GLB 必须先 --import。"""
    r = subprocess.run([GODOT, '--headless', '--path', ROOT, '--import'],
                       capture_output=True, text=True, encoding='utf-8', errors='replace')
    print('[import] rc=%s' % r.returncode, flush=True)


def stage_pieces():
    """把 24 件定版 GLB 复制到 _staging/pieces/<id>/<id>.glb，供 main.tscn --staging 使用。"""
    for pid in IDS:
        mp = model_path(pid)
        if not mp:
            continue
        dst = os.path.join(ROOT, '_staging', 'pieces', pid, pid + '.glb')
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(mp, dst)
    print('[stage] 24 件已复制到 _staging/pieces', flush=True)


def board_overview(theme='suzhou', series='guofeng'):
    shot = os.path.join(OUT, 'board_%s.png' % series)
    cmd = [GODOT, '--path', ROOT, '--resolution', '1600x1100', 'main.tscn', '--',
           '--showcase', '--staging', '--theme=%s' % theme, '--series=%s' % series,
           '--shot-delay=3', '--shot=%s' % shot]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    print('[board] %s rc=%s exists=%s' % (series, r.returncode, os.path.exists(shot)), flush=True)
    if r.returncode != 0:
        print((r.stdout or '')[-600:], (r.stderr or '')[-600:], flush=True)
    return shot


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--views', action='store_true')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--theme', default='suzhou')
    a = ap.parse_args()
    if not a.views and not a.all:
        ap.error('需要 --views 或 --all')
    import_assets()
    for pid in IDS:
        if render_views(pid):
            thumb60(pid)
    if a.all:
        overview()
        gates_table()
        stage_pieces()
        import_assets()
        board_overview(a.theme, 'guofeng')
        board_overview(a.theme, 'clay')


if __name__ == '__main__':
    main()
