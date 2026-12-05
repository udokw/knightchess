"""腾讯云「混元生 3D」官方云 API（ai3d）主线：TC3-HMAC-SHA256 签名 -> Submit -> Query -> 下载 -> 归一化 -> qa_piece_v3。

与 api_hunyuan.py 同构：同一个 --id，同一套 normalize + qa + 四视图来源。

官方文档（2026-12 核对）：
  产品：腾讯混元生 3D（API 产品 1804）
  API 概览：https://cloud.tencent.com/document/api/1804/120838
  提交专业版：SubmitHunyuanTo3DProJob（Version 2025-05-13，Host ai3d.tencentcloudapi.com）
      https://cloud.tencent.com/document/api/1804/123447
  查询专业版：QueryHunyuanTo3DProJob（JobId -> Status / ResultFile3Ds / ResultCreditConsumed）
      https://cloud.tencent.com/document/api/1804/123448
  签名 v3：https://cloud.tencent.com/document/api/213/30654

注意：国内站 API 概览里没有裸的 SubmitHunyuanTo3DJob / QueryHunyuanTo3DJob，
只有 Pro（专业版，Model 可选 3.0/3.1）与 Rapid（极速版）。本脚本默认走 Pro；
若要试国际站的动作名，用 --submit-action / --query-action / --host 覆盖，但默认值以国内文档为准。

密钥：只放仓库外。
  环境变量 TENCENTCLOUD_SECRET_ID / TENCENTCLOUD_SECRET_KEY / TENCENTCLOUD_TOKEN
  或文件 G:\\AI\\tencent_ai3d.local（SECRET_ID=... / SECRET_KEY=... / REGION=... / TOKEN=...）

用法：
  python tools\\piecepipe\\api_ai3d.py --id daoshi --dry-run          # 不联网，打印签名与报文
  python tools\\piecepipe\\api_ai3d.py --id daoshi --run              # 真提交 + 轮询 + 下载 + qa
  python tools\\piecepipe\\api_ai3d.py --query 1357... --run          # 只查已有 JobId
"""
import argparse
import base64
import hashlib
import hmac
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import api_hunyuan as hy  # noqa: E402  复用 normalize / qa / 参考图头身比

HOST = 'ai3d.tencentcloudapi.com'
SERVICE = 'ai3d'
VERSION = '2025-05-13'
REGION = 'ap-guangzhou'
SUBMIT_ACTION = 'SubmitHunyuanTo3DProJob'
QUERY_ACTION = 'QueryHunyuanTo3DProJob'
MODEL = '3.1'
FACE_COUNT = 30000
KEY_FILE = r'G:\AI\tencent_ai3d.local'


def _sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _hmac(key: bytes, msg: str) -> bytes:
    return hmac.new(key, msg.encode('utf-8'), hashlib.sha256).digest()


def load_cred():
    """返回 (secret_id, secret_key, token, region)。环境变量优先，其次仓库外 key 文件。"""
    sid = os.environ.get('TENCENTCLOUD_SECRET_ID', '').strip()
    skey = os.environ.get('TENCENTCLOUD_SECRET_KEY', '').strip()
    token = os.environ.get('TENCENTCLOUD_TOKEN', '').strip()
    region = os.environ.get('TENCENTCLOUD_REGION', '').strip()
    if (not sid or not skey) and os.path.exists(KEY_FILE):
        for line in open(KEY_FILE, encoding='utf-8'):
            line = line.strip()
            if not line or line.startswith('#') or '=' not in line:
                continue
            k, v = line.split('=', 1)
            k = k.strip().upper()
            v = v.strip()
            if k == 'SECRET_ID':
                sid = sid or v
            elif k == 'SECRET_KEY':
                skey = skey or v
            elif k == 'TOKEN':
                token = token or v
            elif k == 'REGION':
                region = region or v
    return sid, skey, token, (region or REGION)


def tc3_authorization(secret_id, secret_key, action, payload, timestamp, host=HOST):
    """按官方签名 v3 文档构造 Authorization 与请求头；返回 (authorization, headers, debug)。"""
    body = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    ct = 'application/json; charset=utf-8'
    canonical_headers = (
        'content-type:%s\n' % ct
        + 'host:%s\n' % host
        + 'x-tc-action:%s\n' % action.lower()
    )
    signed_headers = 'content-type;host;x-tc-action'
    canonical_request = '\n'.join([
        'POST',
        '/',
        '',
        canonical_headers,
        signed_headers,
        _sha256_hex(body),
    ])
    date = time.strftime('%Y-%m-%d', time.gmtime(timestamp))  # 必须 UTC
    scope = '%s/%s/tc3_request' % (date, SERVICE)
    string_to_sign = '\n'.join([
        'TC3-HMAC-SHA256',
        str(timestamp),
        scope,
        _sha256_hex(canonical_request.encode('utf-8')),
    ])
    k_date = _hmac(('TC3' + secret_key).encode('utf-8'), date)
    k_service = _hmac(k_date, SERVICE)
    k_signing = _hmac(k_service, 'tc3_request')
    signature = hmac.new(k_signing, string_to_sign.encode('utf-8'), hashlib.sha256).hexdigest()
    authorization = (
        'TC3-HMAC-SHA256 Credential=%s/%s, SignedHeaders=%s, Signature=%s'
        % (secret_id, scope, signed_headers, signature)
    )
    headers = {
        'Authorization': authorization,
        'Content-Type': ct,
        'Host': host,
        'X-TC-Action': action,
        'X-TC-Version': VERSION,
        'X-TC-Timestamp': str(timestamp),
        'X-TC-Region': region_current(),
    }
    if token_current():
        headers['X-TC-Token'] = token_current()
    debug = {
        'canonical_request': canonical_request,
        'string_to_sign': string_to_sign,
        'body': body.decode('utf-8'),
    }
    return authorization, headers, debug, body


_TOK = ''
_REG = REGION


def region_current():
    return _REG


def token_current():
    return _TOK


def call(action, payload, dry_run=False, timeout=60):
    sid, skey, token, region = load_cred()
    global _TOK, _REG
    _TOK, _REG = token, region
    missing = not sid or not skey
    if missing:
        # 只校验报文构造：用占位密钥签名，确保串能拼出来，但不联网
        sid, skey = sid or 'AKID__DRYRUN__', skey or 'SK__DRYRUN__'
        ts = 1700000000
        dry_run = True
    else:
        ts = int(time.time())
    auth, headers, debug, body = tc3_authorization(sid, skey, action, payload, ts, host=HOST)
    print('[%s] host=%s version=%s region=%s' % (action, HOST, VERSION, region), flush=True)
    print('  canonical_request:\n' + '\n'.join('    ' + ln for ln in debug['canonical_request'].split('\n')), flush=True)
    print('  string_to_sign:\n' + '\n'.join('    ' + ln for ln in debug['string_to_sign'].split('\n')), flush=True)
    print('  authorization: ' + auth[:64] + '...' + auth[-16:], flush=True)
    print('  body: ' + debug['body'][:300], flush=True)
    if dry_run:
        print('  [dry-run] 未发送请求（缺密钥或显式 --dry-run）', flush=True)
        return {'dry_run': True}
    import requests
    r = requests.post('https://%s/' % HOST, data=body, headers=headers, timeout=timeout)
    try:
        js = r.json()
    except Exception:
        js = {'raw': r.text[:800]}
    if r.status_code >= 400 or (isinstance(js, dict) and js.get('Response', {}).get('Error')):
        raise RuntimeError('HTTP %s %s' % (r.status_code, json.dumps(js, ensure_ascii=False)[:800]))
    return js.get('Response', js)


def build_submit_payload(img_path, model=MODEL, pbr=True, face_count=FACE_COUNT):
    with open(img_path, 'rb') as f:
        b64 = base64.b64encode(f.read()).decode()
    return {
        'Model': model,
        'ImageBase64': b64,
        'EnablePBR': bool(pbr),
        'FaceCount': int(face_count),
        'GenerateType': 'Normal',
    }


def submit(img_path, dry_run=False, model=MODEL, pbr=True, face_count=FACE_COUNT,
           action=SUBMIT_ACTION, pid=None):
    payload = build_submit_payload(img_path, model, pbr, face_count)
    js = call(action, payload, dry_run=dry_run)
    if js.get('dry_run'):
        return None
    job = js.get('JobId')
    print('[submit] JobId=%s RequestId=%s' % (job, js.get('RequestId')), flush=True)
    if job and pid:
        dst = os.path.join(hy.ROOT, '_staging', 'api', '%s_job.txt' % pid)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, 'w', encoding='utf-8') as f:
            f.write(str(job))
        print('[submit] saved -> %s' % dst, flush=True)
    return job


def query(job_id, dry_run=False, action=QUERY_ACTION):
    js = call(action, {'JobId': str(job_id)}, dry_run=dry_run)
    if js.get('dry_run'):
        return js
    print('  [%s] %s' % (job_id, js.get('Status')), flush=True)
    return js


def poll(job_id, timeout=2400, interval=15):
    t0 = time.time()
    while time.time() - t0 < timeout:
        js = query(job_id)
        st = js.get('Status')
        if st == 'DONE':
            print('[credit] consumed=%s details=%s' % (
                js.get('ResultCreditConsumed'), js.get('ResultCreditDetails')), flush=True)
            for f in js.get('ResultFile3Ds') or []:
                print('  [file] %s %s' % (f.get('Type'), f.get('Url')), flush=True)
            return js
        if st == 'FAIL':
            raise RuntimeError('任务失败: %s %s' % (js.get('ErrorCode'), js.get('ErrorMessage')))
        time.sleep(interval)
    raise TimeoutError(job_id)


def pick_url(js, prefer='GLB'):
    files = js.get('ResultFile3Ds') or []
    for f in files:
        if str(f.get('Type', '')).upper() == prefer and f.get('Url'):
            return f['Url']
    for f in files:
        if f.get('Url'):
            return f['Url']
    raise RuntimeError('DONE 但没有文件: ' + json.dumps(js, ensure_ascii=False)[:400])


def download(url, dst, tries=3):
    import requests
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    for i in range(tries):
        try:
            with requests.get(url, stream=True, timeout=1800) as r:
                r.raise_for_status()
                with open(dst, 'wb') as f:
                    for chunk in r.iter_content(1 << 20):
                        f.write(chunk)
            break
        except Exception as e:
            print('  [net] download 失败 %d/%d: %s' % (i + 1, tries, type(e).__name__), flush=True)
            time.sleep(5 * (i + 1))
    else:
        raise RuntimeError('download failed: ' + url[:120])
    print('[dl]', dst, os.path.getsize(dst), 'bytes', flush=True)
    return dst


def main():
    global HOST
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--src', default=r'G:\TraeProfiles\tmp\flat')
    ap.add_argument('--query', help='只查已有 JobId')
    ap.add_argument('--dry-run', action='store_true', help='只构造并打印签名/报文，不发请求')
    ap.add_argument('--run', action='store_true', help='真实调用（缺密钥时自动退回 dry-run）')
    ap.add_argument('--model', default=MODEL, help='3.0 或 3.1（专业版）')
    ap.add_argument('--face-count', type=int, default=FACE_COUNT)
    ap.add_argument('--no-pbr', action='store_true')
    ap.add_argument('--submit-action', default=SUBMIT_ACTION)
    ap.add_argument('--query-action', default=QUERY_ACTION)
    ap.add_argument('--host', default=HOST)
    a = ap.parse_args()

    HOST = a.host
    dry = a.dry_run or not a.run

    if a.query:
        qid = a.query
        if qid == 'auto':
            jf = os.path.join(hy.ROOT, '_staging', 'api', '%s_job.txt' % (a.id or 'swordsman'))
            if not os.path.exists(jf):
                ap.error('找不到 JobId 文件: %s' % jf)
            qid = open(jf, encoding='utf-8').read().strip()
            print('[query] resume JobId=%s' % qid, flush=True)
        js = query(qid, dry_run=dry, action=a.query_action)
        if dry:
            sys.exit(0)
        url = pick_url(js)
        pid = a.id or 'swordsman'
        raw = os.path.join(hy.ROOT, '_staging', 'api', '%s_ai3d_raw.glb' % pid)
        download(url, raw)
        out = os.path.join(hy.PIECES, pid, 'gen', 'final_%s_ai3d.glb' % pid)
        hy.normalize_piece(raw, out)
        rp = hy.ref_source(pid)
        ref = hy.concept_head_ratio_file(rp) if rp else None
        sys.exit(0 if hy.qa(out, ref) else 1)

    if not a.id:
        ap.error('需要 --id 或 --query')
    img = hy.main_image(a.id)
    if not img:
        ap.error('找不到主图: %s' % a.id)
    print('[probe] id=%s img=%s bytes=%d' % (a.id, img, os.path.getsize(img)), flush=True)
    job = submit(img, dry_run=dry, model=a.model, pbr=not a.no_pbr,
                 face_count=a.face_count, action=a.submit_action, pid=a.id)
    if dry:
        print('[dry-run] 提交报文构造完成，未联网。加 --run 并配好密钥即可实跑。', flush=True)
        sys.exit(0)
    js = poll(job)
    url = pick_url(js)
    raw = os.path.join(hy.ROOT, '_staging', 'api', '%s_ai3d_raw.glb' % a.id)
    download(url, raw)
    out = os.path.join(hy.PIECES, a.id, 'gen', 'final_%s_ai3d.glb' % a.id)
    hy.normalize_piece(raw, out)
    hy.refresh_godot(out)
    rp = hy.ref_source(a.id)
    ref = hy.concept_head_ratio_file(rp) if rp else None
    sys.exit(0 if hy.qa(out, ref) else 1)


if __name__ == '__main__':
    main()
