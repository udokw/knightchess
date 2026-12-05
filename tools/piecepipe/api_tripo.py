"""商业接口主线：Tripo P2 多视图 -> 下载 -> 归一化 -> 过 qa_piece 闸门。

为什么选 Tripo P2（对比腾讯混元生3D，2026-12 接口与价目）：
  - 四视图输入：Tripo /generation/multiview-to-model 直接吃 [front,left,back,right]，
    腾讯 hy-3d-3.1 的主图 + multi_view_images 也支持，但视角槽位是
    left/right/back/top/bottom/left_front/right_front，没有独立 front（主图代 front）。
  - 面数控制：Tripo P2 三角面 48~50,000，正好覆盖我们 30k；腾讯 face_count
    3000~1,500,000 也能控，但加减面要额外 10 积分。
  - 贴图：两家都返回带 UV 的 PBR GLB（Tripo pbr=true 强制 texture=true）。
  - 并发：两家默认都是 3 并发（腾讯明确 3；Tripo 同样按账号并发限额），
    24 件约 8 轮，可接受。
  - 单价：Tripo 多视图+标准贴图 ¥2.10/件；腾讯 专业版 Normal(20)+多视图(10)
    +PBR(10)+面数(10)=50 积分 = ¥6.00/件（按 0.12 元/积分）。Tripo 约为 1/3。
  结论：默认 Tripo P2-20260801；若 P2 五官/衣纹不达标，把 MODEL 换成
  v3.5-20261108（H3.5）即可，脚本其余不变。

用法：
  set TRIPO_API_KEY=tsk_xxx
  python tools\\piecepipe\\api_tripo.py --id swordsman --src G:\\TraeProfiles\\tmp\\flat
  python tools\\piecepipe\\api_tripo.py --all --src G:\\TraeProfiles\\tmp\\flat --jobs 3
  python tools\\piecepipe\\api_tripo.py --dry-run --id swordsman --src ...
  python tools\\piecepipe\\api_tripo.py --selftest <已有.glb>   # 只验证归一化+闸门

目录约定：<src>/<id>/{front,left,back,right}.png
产出：assets/pieces/<id>/gen/final_<id>.glb + final_<id>_albedo.png
"""
import argparse, json, os, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor, as_completed

import numpy as np
import trimesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bake_v6 import normalize, orient_upright, strip_base  # noqa: E402

ROOT = r'g:\AI\app逆向\KnightChessGodot'
BASE = 'https://openapi.tripo3d.com/v3'
MODEL = 'P2-20260801'          # H3.5 备选：v3.5-20261108
FACE_LIMIT = 30000
QA = os.path.join(ROOT, 'tools', 'piecepipe', 'qa_piece_v3.py')
IDS = ['swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
       'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong']


def _key():
    k = os.environ.get('TRIPO_API_KEY', '').strip()
    if not k:
        print('缺少 TRIPO_API_KEY。用法：set TRIPO_API_KEY=tsk_xxx', flush=True)
        sys.exit(2)
    return k


def _req(method, path, key, **kw):
    import requests
    kw.setdefault('timeout', 120)
    r = requests.request(method, BASE + path,
                         headers={'Authorization': 'Bearer ' + key}, **kw)
    if r.status_code >= 400:
        raise RuntimeError(f'{method} {path} -> {r.status_code} {r.text[:400]}')
    js = r.json()
    if js.get('code', 0) != 0:
        raise RuntimeError(f'{path} code={js.get("code")} {js.get("message")}')
    return js.get('data', js)


def upload(path, key):
    with open(path, 'rb') as f:
        d = _req('POST', '/files', key,
                 files={'file': (os.path.basename(path), f, 'image/png')})
    return d.get('file_token') or d.get('token')


def submit(tokens, key):
    payload = {
        'model': MODEL,
        'inputs': [{v: tokens[v]} for v in ('front', 'left', 'back', 'right')],
        'face_limit': FACE_LIMIT,
        'texture': True,
        'pbr': True,
    }
    d = _req('POST', '/generation/multiview-to-model', key, json=payload)
    return d.get('task_id') or d.get('id'), payload


def poll(task_id, key, timeout=1800, interval=5):
    t0 = time.time()
    last = -1
    while time.time() - t0 < timeout:
        d = _req('GET', '/tasks/' + task_id, key)
        st = d.get('status')
        pr = int(d.get('progress', 0))
        if pr != last:
            print(f'  [{task_id}] {st} {pr}%', flush=True)
            last = pr
        if st == 'success':
            out = d.get('output') or {}
            url = out.get('pbr_model_url') or out.get('model_url')
            if not url:
                raise RuntimeError('success 但无 model_url: ' + json.dumps(out)[:300])
            print(f'  credits={d.get("credits_consumed")}', flush=True)
            return url
        if st in ('failed', 'cancelled', 'banned', 'expired'):
            raise RuntimeError(f'任务失败 {st} {d.get("error_code")} {d.get("error_message")}')
        time.sleep(interval)
    raise TimeoutError(task_id)


def download(url, dst):
    import requests
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with requests.get(url, stream=True, timeout=300) as r:
        r.raise_for_status()
        with open(dst, 'wb') as f:
            for chunk in r.iter_content(1 << 20):
                f.write(chunk)
    return dst


def normalize_piece(src, out):
    """商业输出的统一口径：朝上、去底座、156 高、水平居中、脚底 y=0。

    不做本地减面：open3d 减面会丢掉 UV/贴图，pymeshlab 的带纹理减面在本机
    保存贴图时直接报错。面数由提交时的 face_limit 控制，超预算就明确失败，
    绝不静默产出无贴图的资产。
    """
    m = trimesh.load(src, force='mesh')
    m.merge_vertices()
    m = orient_upright(m)
    if len(m.faces) > 40000:
        raise RuntimeError(f'面数 {len(m.faces)} 超出 40000，请用更低 face_limit 重提，'
                           '本地不做丢 UV 的减面')
    m = strip_base(m)
    m = normalize(m, 156.0)
    m.vertex_normals  # 触发法线，保证导出 NORMAL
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


def qa(out, ref_head=None):
    cmd = [sys.executable, QA, out]
    if ref_head is not None:
        cmd += ['--ref-head', '%.4f' % ref_head]
    r = subprocess.run(cmd, capture_output=True, text=True)
    print(r.stdout.strip(), flush=True)
    return r.returncode == 0


def concept_head_ratio(src_dir):
    """概念图自身头身比，作为 D3 的逐角色基准（与本地管线同一把尺）。"""
    import bake_v6 as B
    arr, fg, vb = B.load_view(os.path.join(src_dir, 'front.png'))
    v0, v1 = float(vb[2]), float(vb[3])
    return (float(B.skin_chin_v(arr, fg, v0, v1)) - v0) / max(v1 - v0, 1e-9)


def run_one(pid, src, key):
    d = os.path.join(src, pid)
    files = {v: os.path.join(d, v + '.png') for v in ('front', 'left', 'back', 'right')}
    miss = [v for v, p in files.items() if not os.path.exists(p)]
    if miss:
        print(f'[skip] {pid}: 缺 {",".join(miss)}', flush=True)
        return False
    tokens = {v: upload(files[v], key) for v in files}
    print(f'[up] {pid} ' + ' '.join(f'{v}={t[:8]}..' for v, t in tokens.items()), flush=True)
    task, _ = submit(tokens, key)
    print(f'[task] {pid} -> {task}', flush=True)
    url = poll(task, key)
    raw = os.path.join(ROOT, '_staging', 'api', pid + '.glb')
    download(url, raw)
    out = os.path.join(ROOT, 'assets', 'pieces', pid, 'gen', f'final_{pid}.glb')
    normalize_piece(raw, out)
    return qa(out, concept_head_ratio(d))


def dry(pid, src):
    d = os.path.join(src, pid)
    files = {v: os.path.join(d, v + '.png') for v in ('front', 'left', 'back', 'right')}
    miss = [v for v, p in files.items() if not os.path.exists(p)]
    payload = {
        'model': MODEL,
        'inputs': [{v: '<file_token>'} for v in ('front', 'left', 'back', 'right')],
        'face_limit': FACE_LIMIT, 'texture': True, 'pbr': True,
    }
    print(f'[dry] {pid} miss={miss} payload=')
    print(json.dumps(payload, ensure_ascii=False, indent=2))
    return not miss


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--src', default=r'G:\TraeProfiles\tmp\flat')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--selftest', help='只跑归一化+闸门（不联网）')
    a = ap.parse_args()

    if a.selftest:
        dst = os.path.join(ROOT, '_staging', 'api', 'selftest.glb')
        normalize_piece(a.selftest, dst)
        d = os.path.join(a.src, a.id or 'swordsman')
        ref = concept_head_ratio(d) if os.path.exists(os.path.join(d, 'front.png')) else None
        sys.exit(0 if qa(dst, ref) else 1)

    ids = IDS if a.all else ([a.id] if a.id else [])
    if not ids:
        ap.error('需要 --id 或 --all')
    if a.dry_run:
        ok = all(dry(p, a.src) for p in ids)
        sys.exit(0 if ok else 1)

    key = _key()
    bad = 0
    with ThreadPoolExecutor(max_workers=max(1, a.jobs)) as ex:
        futs = {ex.submit(run_one, p, a.src, key): p for p in ids}
        for fu in as_completed(futs):
            p = futs[fu]
            try:
                if not fu.result():
                    bad += 1
            except Exception as e:
                bad += 1
                print(f'[fail] {p}: {e}', flush=True)
    print(f'[done] {len(ids) - bad}/{len(ids)} 通过', flush=True)
    sys.exit(1 if bad else 0)
