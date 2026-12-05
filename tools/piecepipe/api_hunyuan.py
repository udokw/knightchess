"""商业接口主线（腾讯混元生3D / TokenHub）：提交 -> 轮询 -> 下载 -> 归一化 -> qa_piece_v3。

鉴权：Authorization: Bearer <API Key>（不是 TC3 SecretId/SecretKey 签名）。
接口：
  POST https://tokenhub.tencentmaas.com/v1/api/3d/submit
  POST https://tokenhub.tencentmaas.com/v1/api/3d/query

输入：
  image_base64  主图（必填其一），<=6MB 原图
  multi_view_images  [{view_type, view_image_url}] —— 只收公网 URL，不收 base64；
                     无公网图床时只用主图。
参数：
  model=hy-3d-3.1  enable_pbr=true  face_count=30000  generate_type=Normal

key 来源（优先级）：环境变量 HUNYUAN_API_KEY > G:\\AI\\hunyuan.local（仓库外，勿提交）。
用法：
  python tools\\piecepipe\\api_hunyuan.py --id swordsman --src G:\\TraeProfiles\\tmp\\flat
  python tools\\piecepipe\\api_hunyuan.py --id swordsman --query <task_id>
  python tools\\piecepipe\\api_hunyuan.py --selftest <已有.glb>
"""
import argparse, base64, json, os, subprocess, sys, time

import numpy as np
import trimesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bake_v6 import normalize, orient_upright, strip_base  # noqa: E402

ROOT = r'g:\AI\app逆向\KnightChessGodot'
BASE = 'https://tokenhub.tencentmaas.com/v1/api/3d'
MODEL = 'hy-3d-3.1'
FACE_COUNT = 30000
KEY_FILE = r'G:\AI\hunyuan.local'
QA = os.path.join(ROOT, 'tools', 'piecepipe', 'qa_piece_v3.py')
FLAT = r'G:\TraeProfiles\tmp\flat'
# 校正后的概念图参考（从 design-demos/pieces/art 的 cn_*.jpg 抠像去座），优先于旧的 flat 平涂图
NEWREF = os.path.join(ROOT, '_staging', 'refs_cn')
PIECES = os.path.join(ROOT, 'assets', 'pieces')
# 24 件 = 12 国风 + 12 黏土；剑客已由单件流程产出
IDS = ['daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi', 'jiguan',
       'nvjiang', 'danshi', 'yueshi', 'yingwei', 'yulong',
       'clay_knight', 'clay_mage', 'clay_archer', 'clay_king', 'clay_assassin',
       'clay_guard', 'clay_valkyrie', 'clay_mech', 'clay_alchemist',
       'clay_bard', 'clay_ninja', 'clay_dragoon']


def key():
    k = os.environ.get('HUNYUAN_API_KEY', '').strip()
    if k:
        return k
    if os.path.exists(KEY_FILE):
        for line in open(KEY_FILE, encoding='utf-8'):
            line = line.strip()
            if line.startswith('HUNYUAN_API_KEY='):
                return line.split('=', 1)[1].strip()
    print('缺少 HUNYUAN_API_KEY（环境变量或 %s）' % KEY_FILE, flush=True)
    sys.exit(2)


def post(path, payload, timeout=180, tries=3):
    import requests
    last = None
    for i in range(tries):
        try:
            r = requests.post(BASE + path, json=payload, timeout=timeout,
                              headers={'Authorization': 'Bearer ' + key()})
            break
        except requests.exceptions.RequestException as e:
            last = e
            print(f'  [net] {path} 失败 {i + 1}/{tries}: {type(e).__name__}', flush=True)
            time.sleep(5 * (i + 1))
    else:
        raise last
    try:
        js = r.json()
    except Exception:
        js = {'raw': r.text[:400]}
    if r.status_code >= 400:
        raise RuntimeError(f'{path} -> HTTP {r.status_code} {json.dumps(js, ensure_ascii=False)[:600]}')
    if js.get('error'):
        raise RuntimeError(f'{path} -> {json.dumps(js, ensure_ascii=False)[:600]}')
    return js


def submit(front_png, views=None):
    payload = {
        'model': MODEL,
        'image_base64': base64.b64encode(open(front_png, 'rb').read()).decode(),
        'enable_pbr': True,
        'face_count': FACE_COUNT,
        'generate_type': 'Normal',
    }
    if views:
        payload['multi_view_images'] = views
    js = post('/submit', payload)
    print('[submit]', json.dumps({k: v for k, v in js.items() if k != 'image_base64'},
                                 ensure_ascii=False)[:400], flush=True)
    return js.get('id'), payload


def query(task_id):
    js = post('/query', {'model': MODEL, 'id': str(task_id)})
    st = js.get('status')
    print(f'  [{task_id}] {st}', flush=True)
    return js


def poll(task_id, timeout=2400, interval=15):
    t0 = time.time()
    last = None
    while time.time() - t0 < timeout:
        try:
            js = query(task_id)
        except Exception as e:
            print(f'  [net] query 失败，10s 后重试: {type(e).__name__}', flush=True)
            time.sleep(10)
            continue
        st = js.get('status')
        if st == 'completed':
            data = js.get('data') or []
            for it in data:
                if it.get('type') == 'glb' and it.get('url'):
                    print('[result]', json.dumps(data, ensure_ascii=False)[:600], flush=True)
                    return it['url']
            raise RuntimeError('completed 但没有 glb: ' + json.dumps(js, ensure_ascii=False)[:400])
        if st == 'failed':
            raise RuntimeError('任务失败: ' + json.dumps(js, ensure_ascii=False)[:600])
        if st != last:
            last = st
        time.sleep(interval)
    raise TimeoutError(task_id)


def download(url, dst, tries=3):
    import requests
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    for i in range(tries):
        try:
            with requests.get(url, stream=True, timeout=600) as r:
                r.raise_for_status()
                with open(dst, 'wb') as f:
                    for chunk in r.iter_content(1 << 20):
                        f.write(chunk)
            break
        except requests.exceptions.RequestException as e:
            print(f'  [net] download 失败 {i + 1}/{tries}: {type(e).__name__}', flush=True)
            time.sleep(5 * (i + 1))
    else:
        raise RuntimeError('download failed: ' + url[:120])
    print('[dl]', dst, os.path.getsize(dst), 'bytes', flush=True)
    return dst


def normalize_piece(src, out, target_h=156.0):
    """朝上、去底座、156 高、水平居中、脚底 y=0；不做本地减面（会丢 UV）。"""
    m = trimesh.load(src, force='mesh')
    m.merge_vertices()
    m = orient_upright(m)
    if len(m.faces) > 45000:
        raise RuntimeError(f'面数 {len(m.faces)} 超出 45000，请用更低 face_count 重提')
    m = strip_base(m)
    m = normalize(m, target_h)
    m.vertex_normals
    os.makedirs(os.path.dirname(out), exist_ok=True)
    m.export(out)
    tex = None
    try:
        tex = getattr(m.visual.material, 'baseColorTexture', None)
    except Exception:
        pass
    if tex is not None:
        tex.save(os.path.splitext(out)[0] + '_albedo.png')
    print(f'[norm] {os.path.basename(out)} tris={len(m.faces)} '
          f'tex={"yes" if tex is not None else "NO"}', flush=True)
    return out


def refresh_godot(glb):
    """强制 Godot 重新导入刚覆盖的 GLB。

    坑：Godot 的 glTF 导入会把内嵌贴图抽成同目录的 <stem>_0/1/2.png；
    这些文件若留着，重新导入时会被当成"已存在"而跳过重抽，
    结果新模型渲染成无贴图的白模。必须连同 .import 与导入缓存一并清掉再导。
    """
    import glob
    import subprocess
    stem = os.path.splitext(os.path.basename(glb))[0]
    d = os.path.dirname(glb)
    for p in [glb + '.import'] + glob.glob(os.path.join(d, stem + '_[0-9]*.png')) \
            + glob.glob(os.path.join(d, stem + '_[0-9]*.png.import')):
        try:
            os.remove(p)
        except OSError:
            pass
    cache = os.path.join(ROOT, '.godot', 'imported')
    for p in glob.glob(os.path.join(cache, stem + '*')) + glob.glob(os.path.join(cache, stem + '.glb-*')):
        try:
            os.remove(p)
        except OSError:
            pass
    g = r'G:\AI\tools\godot43\Godot_v4.3-stable_win64.exe'
    if os.path.exists(g):
        subprocess.run([g, '--headless', '--path', ROOT, '--import'],
                       capture_output=True, text=True, encoding='utf-8', errors='replace')


def qa(out, ref_head=None):
    cmd = [sys.executable, QA, out]
    if ref_head is not None:
        cmd += ['--ref-head', '%.4f' % ref_head]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    print(r.stdout.strip(), flush=True)
    return r.returncode == 0


def concept_head_ratio_file(img_path):
    import bake_v6 as B
    arr, fg, vb = B.load_view(img_path)
    v0, v1 = float(vb[2]), float(vb[3])
    return (float(B.skin_chin_v(arr, fg, v0, v1)) - v0) / max(v1 - v0, 1e-9)


def main_image(pid):
    """主图：优先用校正后的概念图参考，其次四视图套用 front.png，否则 idle.png。"""
    p = os.path.join(NEWREF, pid, 'front.png')
    if os.path.exists(p):
        return p
    p = os.path.join(FLAT, pid, 'front.png')
    if os.path.exists(p):
        return p
    p = os.path.join(PIECES, pid, 'idle.png')
    return p if os.path.exists(p) else None


def ref_source(pid):
    """D3 参考图：优先校正后的概念图；flat 正面直接用；idle.png 带底座，裁掉底部 15% 再算头身比。"""
    p = os.path.join(NEWREF, pid, 'front.png')
    if os.path.exists(p):
        return p
    p = os.path.join(FLAT, pid, 'front.png')
    if os.path.exists(p):
        return p
    src = os.path.join(PIECES, pid, 'idle.png')
    if not os.path.exists(src):
        return None
    from PIL import Image
    tmp = os.path.join(ROOT, '_staging', 'api', f'{pid}_ref.png')
    os.makedirs(os.path.dirname(tmp), exist_ok=True)
    im = Image.open(src).convert('RGBA')
    w, h = im.size
    im.crop((0, 0, w, int(h * 0.85))).save(tmp)
    return tmp


def run_one(pid):
    img = main_image(pid)
    if not img:
        print(f'[skip] {pid}: 无主图', flush=True)
        return False
    print(f'[start] {pid} img={img}', flush=True)
    task, _ = submit(img)
    if not task:
        print(f'[fail] {pid}: 提交无 task id', flush=True)
        return False
    url = poll(task)
    raw = os.path.join(ROOT, '_staging', 'api', f'{pid}_hy3d_raw.glb')
    download(url, raw)
    out = os.path.join(PIECES, pid, 'gen', f'final_{pid}_hy3d.glb')
    normalize_piece(raw, out)
    rp = ref_source(pid)
    ref = concept_head_ratio_file(rp) if rp else None
    ok = qa(out, ref)
    print(f'[done] {pid} ' + ('PASS' if ok else 'FAIL'), flush=True)
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--src', default=r'G:\TraeProfiles\tmp\flat')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--query', help='只查询已有 task id')
    ap.add_argument('--selftest', help='只跑归一化+闸门（不联网）')
    a = ap.parse_args()

    if a.selftest:
        dst = os.path.join(ROOT, '_staging', 'api', 'hy_selftest.glb')
        normalize_piece(a.selftest, dst)
        rp = ref_source(a.id or 'swordsman')
        ref = concept_head_ratio_file(rp) if rp else None
        sys.exit(0 if qa(dst, ref) else 1)

    if a.query:
        url = poll(a.query)
        pid = a.id or 'swordsman'
        raw = os.path.join(ROOT, '_staging', 'api', f'{pid}_hy3d_raw.glb')
        download(url, raw)
        out = os.path.join(PIECES, pid, 'gen', f'final_{pid}_hy3d.glb')
        normalize_piece(raw, out)
        rp = ref_source(pid)
        ref = concept_head_ratio_file(rp) if rp else None
        sys.exit(0 if qa(out, ref) else 1)

    ids = IDS if a.all else ([a.id] if a.id else [])
    skip = {s.strip() for s in os.environ.get('HUNYUAN_SKIP', '').split(',') if s.strip()}
    ids = [i for i in ids if i not in skip]
    if not ids:
        ap.error('需要 --id 或 --all')

    if len(ids) == 1:
        sys.exit(0 if run_one(ids[0]) else 1)

    from concurrent.futures import ThreadPoolExecutor, as_completed
    bad = 0
    with ThreadPoolExecutor(max_workers=max(1, a.jobs)) as ex:
        futs = {ex.submit(run_one, p): p for p in ids}
        for fu in as_completed(futs):
            p = futs[fu]
            try:
                if not fu.result():
                    bad += 1
            except Exception as e:
                bad += 1
                print(f'[fail] {p}: {e}', flush=True)
    print(f'[batch] {len(ids) - bad}/{len(ids)} PASS', flush=True)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
