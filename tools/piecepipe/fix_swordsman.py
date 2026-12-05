"""剑客贴图修整（无生成、只改 baseColor 字节）。

四项：
  E1 眼睛缩小：眼部面片 UV 掩膜内，对暗色像素做形态学侵蚀后补肤色
  E2 左眼红斜线：同掩膜内红色像素替换为肤色
  H1 头发发丝：头发掩膜内暗色像素叠加竖向发丝噪声
  H2 白手/袖口白片：手部面片内白色像素改肤色；腕口环带内白色像素改袖色

用法：
  python fix_swordsman.py --dry     # 只出 mask 调试图
  python fix_swordsman.py --apply   # 写回 GLB（原件须已备份）
"""
import argparse
import os
import sys

import numpy as np
import trimesh
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT = r'g:\AI\app逆向\KnightChessGodot'
TMP = r'G:\TraeProfiles\tmp\uv'
sys.path.insert(0, os.path.join(ROOT, 'tools', 'piecepipe'))
from lift_albedo import parse_glb, write_glb  # noqa: E402

P = os.path.join(ROOT, 'assets', 'pieces', 'swordsman', 'gen', 'final_swordsman_hy3d.glb')


def load():
    m = trimesh.load(P, force='mesh')
    v = np.asarray(m.vertices, float)
    f = np.asarray(m.faces)
    uv = np.asarray(m.visual.uv, float)
    return m, v, f, uv


def raster(uv, fs, W):
    img = Image.new('1', (W, W), 0)
    d = ImageDraw.Draw(img)
    for tri in uv[fs] * (W - 1):
        d.polygon([tuple(p) for p in tri], fill=1)
    return np.asarray(img, bool)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dry', action='store_true')
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--eye-erode', type=int, default=18)
    a = ap.parse_args()

    m, v, f, uv = load()
    lo, hi = v[:, 1].min(), v[:, 1].max()
    H = hi - lo
    c = v[f].mean(1)
    tex = m.visual.material.baseColorTexture.convert('RGB')
    W = tex.width
    arr = np.asarray(tex, np.float32) / 255.0
    lum = arr @ np.array([0.299, 0.587, 0.114], np.float32)

    # ---- 3D 选面
    eyes = [np.array([-11.3, 111.1, 27.6]), np.array([11.1, 109.6, 26.8])]
    d_eye = np.minimum(np.linalg.norm(c - eyes[0], axis=1), np.linalg.norm(c - eyes[1], axis=1))
    eye_band = (d_eye < 9.0) & (np.abs(c[:, 0]) > 3.0) & (c[:, 2] > 18.0) & \
               (c[:, 1] > lo + 0.64 * H) & (c[:, 1] < lo + 0.76 * H)
    # 肤色参考：眼周外圈
    ring = (d_eye > 10.0) & (d_eye < 16.0) & (c[:, 2] > 18.0) & \
           (c[:, 1] > lo + 0.62 * H) & (c[:, 1] < lo + 0.78 * H)
    col = arr[np.clip(((1 - uv[f].mean(1)[:, 1]) * (W - 1)).astype(int), 0, W - 1),
              np.clip((uv[f].mean(1)[:, 0] * (W - 1)).astype(int), 0, W - 1)]
    rl = col @ np.array([0.299, 0.587, 0.114])
    skin_faces = ring & (rl > 0.5) & (col[:, 0] > col[:, 2] + 0.05)
    skin = np.median(col[skin_faces], 0) if skin_faces.sum() > 20 else np.array([0.93, 0.80, 0.72])
    print('eye faces', eye_band.sum(), 'skin faces', skin_faces.sum(), 'skin', skin.round(3))

    # 头发：头顶及后方暗面
    hair_band = ((c[:, 1] > lo + 0.76 * H) | ((c[:, 2] < 5.0) & (c[:, 1] > lo + 0.55 * H))) & (rl < 0.16)
    # 手：两侧末端
    hands = []
    for sgn in (-1, 1):
        xs_ = v[:, 0] * sgn
        band = (v[:, 1] > lo + 0.38 * H) & (v[:, 1] < lo + 0.60 * H)
        xm = xs_[band].max()
        hands.append((xs_ > xm - 3.5) & band)
    hand_sel = hands[0] | hands[1]
    hand_faces = hand_sel[f].all(1)
    # 腕口：手中心 2.5~6 单位环带
    hc = [v[hands[0]].mean(0) if hands[0].any() else np.zeros(3),
          v[hands[1]].mean(0) if hands[1].any() else np.zeros(3)]
    d_hand = np.minimum(np.linalg.norm(c - hc[0], axis=1), np.linalg.norm(c - hc[1], axis=1))
    cuff_faces = (d_hand > 2.5) & (d_hand < 6.5) & (rl > 0.55) & \
                 (c[:, 1] > lo + 0.38 * H) & (c[:, 1] < lo + 0.60 * H) & ~hand_faces
    print('hair faces', hair_band.sum(), 'hand faces', hand_faces.sum(), 'cuff faces', cuff_faces.sum())

    m_eye = raster(uv, f[eye_band], W)
    m_hair = raster(uv, f[hair_band], W)
    m_hand = raster(uv, f[hand_faces], W)
    m_cuff = raster(uv, f[cuff_faces], W)

    # ---- E2 红线：眼部掩膜内偏红像素
    red = m_eye & (arr[..., 0] > arr[..., 1] + 0.12) & (arr[..., 0] > arr[..., 2] + 0.12) & (arr[..., 0] > 0.30)
    print('red texels', red.sum())
    arr[red] = skin

    # ---- E1 眼睛缩小：暗像素侵蚀
    dark = m_eye & (lum < 0.22)
    er = ndi.binary_erosion(dark, iterations=a.eye_erode)
    shrink = dark & ~er
    print('dark texels', dark.sum(), 'eroded-edge', shrink.sum())
    # 用邻域肤色填充被削掉的边缘
    sk = np.zeros_like(arr); sk[:] = skin
    arr[shrink] = sk[shrink]

    # ---- H1 发丝：头发掩膜暗区内竖向条纹
    hm = m_hair & (lum < 0.40)
    yy, xx = np.mgrid[0:W, 0:W]
    rng = np.random.default_rng(7)
    noise = rng.normal(0, 1, (W // 8, W // 8)).astype(np.float32)
    streaks = ndi.zoom(noise, 8, order=1)[:W, :W]
    streak_axis = ndi.zoom(rng.normal(0, 1, (W // 32, W // 4)).astype(np.float32), (32, 4), order=1)[:W, :W]
    pattern = 1.0 + 0.16 * np.tanh(streak_axis * 1.4) + 0.05 * streaks
    arr[hm] = np.clip(arr[hm] * pattern[hm][:, None], 0, 1)

    # ---- H2 白手：手部白色改肤色；袖口白片改蓝
    white_hand = m_hand & (lum > 0.55)
    print('hand white texels', white_hand.sum())
    arr[white_hand] = skin * 0.98
    bluepix = m_cuff & (arr[..., 2] > arr[..., 0] + 0.04)
    blue = np.median(arr[bluepix], 0) if bluepix.sum() > 30 else np.array([0.10, 0.22, 0.45])
    white_cuff = m_cuff & (lum > 0.55)
    print('cuff white texels', white_cuff.sum(), 'blue', blue.round(3))
    arr[white_cuff] = blue

    out = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
    os.makedirs(TMP, exist_ok=True)
    out.save(os.path.join(TMP, 'swordsman_tex_fixed.png'))

    if a.dry:
        for tag, mk in (('eye', m_eye), ('hair', m_hair), ('hand', m_hand), ('cuff', m_cuff)):
            dbg = (arr * 0.55 * 255).astype(np.uint8).copy()
            dbg[mk] = (arr[mk] * 255).astype(np.uint8)
            Image.fromarray(dbg).save(os.path.join(TMP, 'sw_mask_%s.png' % tag))
        print('dry: masks saved')
        return

    if a.apply:
        js, bn = parse_glb(P)
        import io
        buf = io.BytesIO()
        out.save(buf, format='PNG', compress_level=6)
        new = buf.getvalue()
        new += b'\x00' * (-len(new) % 4)
        base = next(i for i in js['images'] if i.get('mimeType') == 'image/png')
        bv_i = base['bufferView']; bv = js['bufferViews'][bv_i]
        off = bv.get('byteOffset', 0); ln = bv['byteLength']
        delta = len(new) - ln
        bn2 = bn[:off] + new + bn[off + ln:]
        bv['byteLength'] = len(new)
        for i, b in enumerate(js['bufferViews']):
            if i != bv_i and b.get('byteOffset', 0) > off:
                b['byteOffset'] = b.get('byteOffset', 0) + delta
        js['buffers'][0]['byteLength'] = len(bn2)
        write_glb(P, js, bn2)
        print('applied ->', P)


if __name__ == '__main__':
    main()
