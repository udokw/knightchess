"""24 角色批量出图 + 快门（执行线按这个跑，不要手搓。

用法：
  python run_batch.py --id swordsman --src G:\\TraeProfiles\\tmp\\flat
  python run_batch.py --all --src G:\\TraeProfiles\\tmp\\flat

约定（督办线定的工序，任何人不得绕开 bake_v6.py）：
  <src>/<id>/{front,back,left,right}.png  已抠好绿幕的平涂环绕图（RGBA 或深底均可）
  <src>/<id>/mesh.glb                     HY3D gen_shape 的输出（octree 384）
  产出：assets/pieces/<id>/gen/final_<id>.glb + final_<id>_albedo.png

统一参数（样板剑客建立，24 个必须一致）：
  --tex 2048 --tri 30000 --face-z 1 --row-norm --mirror --fill --head 1.25

流程：闸门当前版本 tools/piecepipe/qa_piece_v3.py（见 README changelog）。
      QA 全 PASS 只是入场券，最终由督办人肉眼验收四视图/近景/60px/整盘；
      任何闸门指标或阈值调整必须升版本，禁止原地改。
"""
import argparse, os, subprocess, sys, time

PY = r'D:\AI\HY3D2\pack\Hunyuan3D2_WinPortable\python_standalone\python.exe'
ROOT = r'g:\AI\app逆向\KnightChessGodot'
BAKE = os.path.join(ROOT, 'tools', 'piecepipe', 'bake_v6.py')
QA = os.path.join(ROOT, 'tools', 'piecepipe', 'qa_piece_v3.py')

IDS = ['swordsman', 'daoshi', 'gongshou', 'diwang', 'anqi', 'biaoshi',
       'nvjiang', 'jiguan', 'danshi', 'yueshi', 'yingwei', 'yulong']

COMMON = ['--tex', '2048', '--tri', '30000', '--face-z', '1',
          '--row-norm', '--mirror', '--fill', '--head', '1.25', '--strip-base']


def bake(pid, src):
    d = os.path.join(src, pid)
    mesh = os.path.join(d, 'mesh.glb')
    out = os.path.join(ROOT, 'assets', 'pieces', pid, 'gen', 'final_%s.glb' % pid)
    if not os.path.exists(mesh):
        print(f'[skip] {pid}: 缺 {mesh}')
        return False
    for v in ('front', 'back', 'left', 'right'):
        if not os.path.exists(os.path.join(d, v + '.png')):
            print(f'[skip] {pid}: 缺 {v}.png')
            return False
    os.makedirs(os.path.dirname(out), exist_ok=True)
    cmd = [PY, BAKE, '--mesh', mesh,
           '--front', os.path.join(d, 'front.png'),
           '--back', os.path.join(d, 'back.png'),
           '--left', os.path.join(d, 'left.png'),
           '--right', os.path.join(d, 'right.png'),
           '--out', out] + COMMON
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    tail = (r.stdout or '')[-400:]
    print(f'[{pid}] {time.time()-t0:.0f}s rc={r.returncode}')
    print('  ' + tail.replace('\n', '\n  '))
    if r.returncode != 0:
        print('  STDERR:', (r.stderr or '')[-400:])
        return False
    q = subprocess.run([PY, QA, out, '--ref-head', '%.4f' % ref_head(d)],
                       capture_output=True, text=True, encoding='utf-8', errors='replace')
    print(q.stdout.strip())
    return q.returncode == 0


def ref_head(d):
    """概念图自身的头身比，作为 D3 的逐角色基准。"""
    import bake_v6 as B
    arr, fg, vb = B.load_view(os.path.join(d, 'front.png'))
    v0, v1 = float(vb[2]), float(vb[3])
    return (float(B.skin_chin_v(arr, fg, v0, v1)) - v0) / max(v1 - v0, 1e-9)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--id')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--src', required=True)
    a = ap.parse_args()
    ids = IDS if a.all else [a.id]
    fails = [i for i in ids if not bake(i, a.src)]
    print('\nFAILS:', fails if fails else 'none')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
