# -*- coding: utf-8 -*-
"""程序化生成骑士飞行棋用的环境音与音效（纯标准库，无外部素材）。

输出到 assets/sounds/：
  amb_dusk / amb_frost / amb_ember / amb_jade / amb_void  五套基础主题环境循环
  amb_suzhou / amb_taihe / amb_pingyao / amb_lujiazui / amb_venice / amb_iceland
                                              六款写实场景专属环境循环
  sfx_event      随机事件爆裂
  sfx_bigboom    俄罗斯轮盘触发的全屏爆裂
  sfx_roulette   轮盘旋转拨片滴答
  sfx_win        轮盘命中道具的上扬音阶
  sfx_drop       道具掉落 / 拾取的清脆铃音
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sounds")


def write_wav(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    data = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s)) * 32000)
        data += struct.pack("<h", v)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(data))
    print("%-18s %6.1f KB" % (name, len(data) / 1024.0))


def lowpass(samples, alpha):
    out = []
    prev = 0.0
    for s in samples:
        prev += (s - prev) * alpha
        out.append(prev)
    return out


def normalize(samples, peak=0.9):
    m = max(abs(s) for s in samples) or 1.0
    k = peak / m
    return [s * k for s in samples]


def loopify(samples, fade=0.45):
    """把尾部与头部交叉淡化，得到可无缝循环的片段。"""
    n = len(samples)
    f = int(fade * RATE)
    body = samples[:n - f]
    tail = samples[n - f:]
    head = body[:f]
    mixed = [(head[i] * (i / f) + tail[i] * (1.0 - i / f)) for i in range(f)]
    return body[f:] + mixed


def pad_loop(seconds, layers):
    """layers: [(freq, amp, detune_hz, lfo_hz)] 组成缓慢呼吸的和声垫。"""
    n = int(seconds * RATE)
    out = [0.0] * n
    for freq, amp, det, lfo in layers:
        ph1 = random.random() * math.tau
        ph2 = random.random() * math.tau
        for i in range(n):
            t = i / RATE
            env = 0.55 + 0.45 * math.sin(math.tau * lfo * t + freq * 0.01)
            out[i] += amp * env * (
                math.sin(math.tau * freq * t + ph1) * 0.6 +
                math.sin(math.tau * (freq + det) * t + ph2) * 0.4
            )
    return out


def noise(n, smooth=0.2):
    rnd = random.Random(4242)
    raw = [rnd.uniform(-1.0, 1.0) for _ in range(n)]
    return lowpass(raw, smooth)


def amb_dusk():
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (110.0, 0.16, 0.6, 0.09),
        (164.81, 0.11, -0.5, 0.07),
        (220.0, 0.08, 0.9, 0.05),
        (329.63, 0.05, -0.8, 0.04),
        (440.0, 0.028, 0.4, 0.03),
    ])
    wind = noise(n, 0.012)
    for i in range(n):
        t = i / RATE
        out[i] += wind[i] * 0.10 * (0.5 + 0.5 * math.sin(math.tau * 0.06 * t))
        # 远处的钟声泛音
        out[i] += 0.022 * math.sin(math.tau * 880.0 * t) * (0.5 + 0.5 * math.sin(math.tau * 0.13 * t))
    out = lowpass(out, 0.6)
    return loopify(normalize(out, 0.55))


def amb_frost():
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (196.0, 0.10, 0.4, 0.05),
        (293.66, 0.08, -0.4, 0.045),
        (392.0, 0.06, 0.7, 0.035),
        (587.33, 0.04, -0.6, 0.025),
        (880.0, 0.022, 0.3, 0.02),
    ])
    hiss = noise(n, 0.35)
    rnd = random.Random(99)
    bells = []
    for _ in range(14):
        bells.append((rnd.uniform(0.0, 7.6), rnd.choice([1318.5, 1567.98, 1760.0, 2093.0]), rnd.uniform(0.4, 1.4)))
    for i in range(n):
        t = i / RATE
        out[i] += hiss[i] * 0.05
        for bt, bf, dur in bells:
            dt = t - bt
            if 0.0 <= dt <= dur:
                env = math.exp(-dt * 4.5) * (1.0 - dt / dur)
                out[i] += 0.05 * env * math.sin(math.tau * bf * dt)
    return loopify(normalize(out, 0.5))


def amb_ember():
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (55.0, 0.24, 0.3, 0.08),
        (82.41, 0.14, -0.3, 0.06),
        (110.0, 0.1, 0.5, 0.05),
        (164.81, 0.05, -0.4, 0.04),
    ])
    rumble = lowpass(noise(n, 0.02), 0.25)
    rnd = random.Random(711)
    crackles = [(rnd.uniform(0.0, 7.9), rnd.uniform(0.6, 1.4), rnd.uniform(0.02, 0.06)) for _ in range(90)]
    for i in range(n):
        t = i / RATE
        out[i] += rumble[i] * 0.30 * (0.6 + 0.4 * math.sin(math.tau * 0.09 * t))
        for ct, amp, dur in crackles:
            dt = t - ct
            if 0.0 <= dt <= dur:
                out[i] += amp * 0.14 * math.exp(-dt * 34.0) * math.sin(math.tau * 2200.0 * dt)
    out = lowpass(out, 0.55)
    return loopify(normalize(out, 0.62))


def amb_jade():
    """翠玉遗迹：竹风 + 五声音阶风铃 + 低沉玉磬。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (98.0, 0.13, 0.4, 0.06),
        (146.83, 0.10, -0.4, 0.05),
        (196.0, 0.07, 0.6, 0.04),
        (293.66, 0.04, -0.5, 0.03),
    ])
    breeze = lowpass(noise(n, 0.06), 0.35)
    rnd = random.Random(2026)
    chimes = []
    for _ in range(26):
        chimes.append((rnd.uniform(0.0, 7.7), rnd.choice([523.25, 587.33, 659.25, 783.99, 880.0]),
                       rnd.uniform(0.5, 1.6)))
    for i in range(n):
        t = i / RATE
        out[i] += breeze[i] * 0.07 * (0.55 + 0.45 * math.sin(math.tau * 0.07 * t))
        for ct, cf, dur in chimes:
            dt = t - ct
            if 0.0 <= dt <= dur:
                env = math.exp(-dt * 5.5) * (1.0 - dt / dur)
                out[i] += 0.055 * env * (math.sin(math.tau * cf * dt) + 0.3 * math.sin(math.tau * cf * 2.01 * dt))
    out = lowpass(out, 0.72)
    return loopify(normalize(out, 0.52))


def amb_void():
    """虚空星海：深空低频嗡鸣 + 缓慢上浮的闪烁泛音。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (41.20, 0.20, 0.2, 0.03),
        (61.74, 0.13, -0.2, 0.04),
        (82.41, 0.08, 0.3, 0.05),
        (123.47, 0.05, -0.3, 0.03),
    ])
    air = noise(n, 0.15)
    rnd = random.Random(3141)
    shimmer = [(rnd.uniform(0.0, 8.0), rnd.choice([1244.5, 1661.2, 1864.7, 2349.3]),
                rnd.uniform(0.8, 2.6)) for _ in range(16)]
    for i in range(n):
        t = i / RATE
        out[i] += air[i] * 0.06 * (0.4 + 0.6 * math.sin(math.tau * 0.04 * t))
        out[i] += 0.02 * math.sin(math.tau * 55.0 * t) * (0.5 + 0.5 * math.sin(math.tau * 0.11 * t))
        for st, sf, dur in shimmer:
            dt = t - st
            if 0.0 <= dt <= dur:
                env = math.exp(-dt * 2.2) * (1.0 - dt / dur)
                out[i] += 0.03 * env * math.sin(math.tau * sf * dt)
    out = lowpass(out, 0.8)
    return loopify(normalize(out, 0.5))


def amb_suzhou():
    """拙政园·曲廊：竹风、荷池水声与五声音阶古琴泛音。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (98.0, 0.10, 0.3, 0.05),
        (146.83, 0.08, -0.3, 0.04),
        (220.0, 0.045, 0.5, 0.03),
    ])
    water = lowpass(noise(n, 0.004), 0.18)
    rnd = random.Random(808)
    plucks = [(rnd.uniform(0.0, 7.5), rnd.choice([261.63, 293.66, 329.63, 392.0, 440.0]),
               rnd.uniform(0.8, 2.2)) for _ in range(10)]
    for i in range(n):
        t = i / RATE
        out[i] += water[i] * 0.05 * (0.5 + 0.5 * math.sin(math.tau * 0.11 * t))
        for pt, pf, pd in plucks:
            dt = t - pt
            if 0.0 <= dt <= pd:
                env = math.exp(-dt * 2.6) * (1.0 - dt / pd)
                out[i] += 0.05 * env * (math.sin(math.tau * pf * dt) + 0.25 * math.sin(math.tau * pf * 2.02 * dt))
    out = lowpass(out, 0.8)
    return loopify(normalize(out, 0.5))


def amb_taihe():
    """太和殿·金砖广场：庄重低频铺底、远处编钟与广场上的风。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (65.41, 0.16, 0.2, 0.03),
        (98.0, 0.12, -0.2, 0.025),
        (130.81, 0.08, 0.3, 0.02),
        (196.0, 0.05, -0.3, 0.018),
    ])
    air = lowpass(noise(n, 0.08), 0.3)
    rnd = random.Random(1666)
    bells = [(rnd.uniform(0.0, 6.5), rnd.choice([130.81, 196.0, 261.63, 392.0]),
              rnd.uniform(1.6, 3.2)) for _ in range(7)]
    for i in range(n):
        t = i / RATE
        out[i] += air[i] * 0.05 * (0.55 + 0.45 * math.sin(math.tau * 0.05 * t))
        for bt, bf, dur in bells:
            dt = t - bt
            if 0.0 <= dt <= dur:
                env = math.exp(-dt * 2.2) * (1.0 - dt / dur)
                out[i] += 0.055 * env * (math.sin(math.tau * bf * dt) + 0.4 * math.sin(math.tau * bf * 2.01 * dt))
    out = lowpass(out, 0.72)
    return loopify(normalize(out, 0.55))


def amb_pingyao():
    """平遥古城·雨街：连绵细雨、檐角滴水与远处灯笼下的风铃。"""
    n = int(8.0 * RATE)
    rain = lowpass(noise(n, 0.7), 0.55)
    rnd = random.Random(1949)
    drips = [(rnd.uniform(0.0, 7.9), rnd.uniform(900.0, 2200.0), rnd.uniform(0.05, 0.13)) for _ in range(70)]
    chimes = [(rnd.uniform(0.0, 7.5), rnd.choice([783.99, 880.0, 1046.5]), rnd.uniform(0.6, 1.4)) for _ in range(8)]
    out = [0.0] * n
    for i in range(n):
        t = i / RATE
        out[i] += rain[i] * 0.16 * (0.85 + 0.15 * math.sin(math.tau * 0.09 * t))
        for dt0, df, dd in drips:
            dt = t - dt0
            if 0.0 <= dt <= dd:
                out[i] += 0.035 * math.exp(-dt * 45.0) * math.sin(math.tau * df * dt)
        for ct, cf, cd in chimes:
            dt = t - ct
            if 0.0 <= dt <= cd:
                env = math.exp(-dt * 5.0) * (1.0 - dt / cd)
                out[i] += 0.03 * env * math.sin(math.tau * cf * dt)
    out = loopify(normalize(lowpass(out, 0.85), 0.48))
    return out


def amb_lujiazui():
    """陆家嘴·滨江夜色：城市低频嗡鸣、江面拍岸与霓虹灯带的脉冲。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (55.0, 0.15, 0.2, 0.04),
        (82.41, 0.10, -0.2, 0.03),
        (110.0, 0.06, 0.3, 0.025),
        (164.81, 0.03, -0.3, 0.02),
    ])
    river = lowpass(noise(n, 0.006), 0.22)
    traffic = lowpass(noise(n, 0.15), 0.12)
    for i in range(n):
        t = i / RATE
        out[i] += river[i] * 0.07 * (0.5 + 0.5 * math.sin(math.tau * 0.13 * t))
        out[i] += traffic[i] * 0.04 * (0.4 + 0.6 * abs(math.sin(math.tau * 0.06 * t)))
        # 霓虹灯带：两颗缓慢错拍的电子脉冲
        out[i] += 0.018 * math.sin(math.tau * 220.0 * t) * (0.5 + 0.5 * math.sin(math.tau * 0.5 * t))
        out[i] += 0.012 * math.sin(math.tau * 330.0 * t) * (0.5 + 0.5 * math.sin(math.tau * 0.33 * t + 1.7))
    out = lowpass(out, 0.75)
    return loopify(normalize(out, 0.5))


def amb_venice():
    """威尼斯·晨运河：轻拍的水声、远处教堂钟与晨光里的海鸥。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (87.31, 0.09, 0.3, 0.04),
        (130.81, 0.07, -0.3, 0.03),
        (174.61, 0.04, 0.4, 0.025),
    ])
    lap = lowpass(noise(n, 0.003), 0.16)
    rnd = random.Random(1205)
    gulls = [(rnd.uniform(0.0, 7.0), rnd.uniform(0.25, 0.5)) for _ in range(5)]
    bells = [(1.2, 196.0, 2.6), (5.4, 261.63, 2.2)]
    for i in range(n):
        t = i / RATE
        out[i] += lap[i] * 0.10 * (0.45 + 0.55 * math.sin(math.tau * 0.17 * t))
        for gt, gd in gulls:
            dt = t - gt
            if 0.0 <= dt <= gd:
                f = 1500.0 - 700.0 * (dt / gd)
                out[i] += 0.022 * math.sin(math.tau * f * dt) * math.exp(-dt * 3.0)
        for bt, bf, dur in bells:
            dt = t - bt
            if 0.0 <= dt <= dur:
                env = math.exp(-dt * 2.4) * (1.0 - dt / dur)
                out[i] += 0.04 * env * (math.sin(math.tau * bf * dt) + 0.35 * math.sin(math.tau * bf * 2.01 * dt))
    out = lowpass(out, 0.8)
    return loopify(normalize(out, 0.48))


def amb_iceland():
    """冰岛·黑沙滩：风暴海风、拍岸黑浪与玄武岩下的低频轰鸣。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (41.20, 0.20, 0.2, 0.03),
        (61.74, 0.10, -0.2, 0.025),
        (82.41, 0.05, 0.2, 0.02),
    ])
    wind = lowpass(noise(n, 0.02), 0.28)
    surf = lowpass(noise(n, 0.008), 0.5)
    rnd = random.Random(2307)
    waves = [(rnd.uniform(0.0, 6.5), rnd.uniform(1.2, 2.2)) for _ in range(4)]
    for i in range(n):
        t = i / RATE
        out[i] += wind[i] * 0.14 * (0.5 + 0.5 * math.sin(math.tau * 0.08 * t))
        out[i] += surf[i] * 0.09 * (0.4 + 0.6 * abs(math.sin(math.tau * 0.045 * t)))
        out[i] += 0.02 * math.sin(math.tau * 44.0 * t) * (0.5 + 0.5 * math.sin(math.tau * 0.07 * t))
        for wt, wd in waves:
            dt = t - wt
            if 0.0 <= dt <= wd:
                out[i] += 0.08 * math.exp(-dt * 1.4) * math.sin(math.tau * 70.0 * dt) * (1.0 - dt / wd)
    out = lowpass(out, 0.72)
    return loopify(normalize(out, 0.6))


def amb_sakura():
    """樱花小镇：春风、花瓣沙沙与远处风铃。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (196.0, 0.10, 0.4, 0.06),
        (293.66, 0.07, -0.4, 0.05),
        (392.0, 0.04, 0.6, 0.04),
    ])
    wind = lowpass(noise(n, 0.015), 0.22)
    petals = lowpass(noise(n, 0.002), 0.7)
    rnd = random.Random(3111)
    chimes = [(rnd.uniform(0.3, 7.0), rnd.choice([1046.5, 1318.5, 1568.0])) for _ in range(7)]
    for i in range(n):
        t = i / RATE
        out[i] += wind[i] * 0.12 * (0.5 + 0.5 * math.sin(math.tau * 0.10 * t))
        out[i] += petals[i] * 0.035 * (0.4 + 0.6 * abs(math.sin(math.tau * 0.23 * t)))
        for ct, cf in chimes:
            dt = t - ct
            if 0.0 <= dt <= 1.6:
                out[i] += 0.026 * math.exp(-dt * 2.6) * (
                    math.sin(math.tau * cf * dt) + 0.3 * math.sin(math.tau * cf * 2.005 * dt))
    out = lowpass(out, 0.82)
    return loopify(normalize(out, 0.5))


def amb_leiyu():
    """雷域：密集雨幕、阵风、滚动雷声与云内电弧；底噪比旧版更厚、更有压迫感。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (36.71, 0.28, 0.2, 0.06),
        (55.00, 0.16, -0.2, 0.05),
        (73.42, 0.08, 0.3, 0.04),
        (110.00, 0.04, 0.1, 0.03),
    ])
    wind = lowpass(noise(n, 0.02), 0.18)
    gust = lowpass(noise(n, 0.008), 0.10)
    hiss = lowpass(noise(n, 0.05), 0.88)
    rain = lowpass(noise(n, 0.02), 0.66)
    rumble = lowpass(noise(n, 0.006), 0.045)
    rnd = random.Random(3307)
    rumbles = [(rnd.uniform(0.0, 6.6), rnd.uniform(1.1, 2.4)) for _ in range(7)]
    crackles = [(rnd.uniform(0.0, 7.9), rnd.uniform(0.02, 0.07)) for _ in range(34)]
    booms = [(rnd.uniform(0.0, 7.4), rnd.uniform(0.12, 0.3)) for _ in range(4)]
    for i in range(n):
        t = i / RATE
        # 阵风：低频起伏 + 高频呼啸，8 秒内至少两次明显加强
        gust_amt = 0.55 + 0.45 * math.sin(math.tau * 0.17 * t + 0.8) * math.sin(math.tau * 0.07 * t)
        out[i] += wind[i] * 0.19 * gust_amt
        out[i] += gust[i] * 0.14 * (0.35 + 0.65 * abs(math.sin(math.tau * 0.23 * t)))
        # 雨幕：连续白噪 + 密集雨滴击打
        out[i] += rain[i] * 0.060 * (0.55 + 0.45 * abs(math.sin(math.tau * 0.11 * t)))
        out[i] += hiss[i] * 0.022 * (0.4 + 0.6 * abs(math.sin(math.tau * 0.19 * t)))
        out[i] += rumble[i] * 0.055
        out[i] += 0.014 * math.sin(math.tau * 49.0 * t) * (0.55 + 0.45 * math.sin(math.tau * 0.06 * t))
        for rt, rd in rumbles:
            dt = t - rt
            if 0.0 <= dt <= rd:
                out[i] += 0.16 * math.exp(-dt * 1.5) * math.sin(math.tau * (54.0 - 17.0 * dt) * dt) * (1.0 - dt / rd)
        for ct, cd in crackles:
            dt = t - ct
            if 0.0 <= dt <= cd:
                out[i] += 0.03 * math.exp(-dt * 34.0) * (rnd.random() * 2.0 - 1.0)
        for bt, bd in booms:
            dt = t - bt
            if 0.0 <= dt <= bd:
                env = math.exp(-dt * 5.0) * (1.0 - dt / bd)
                out[i] += 0.22 * env * math.sin(math.tau * (46.0 - 12.0 * dt) * dt)
    out = lowpass(out, 0.78)
    return loopify(normalize(out, 0.74))


def amb_camp():
    """星辉营地：夜虫、篝火噼啪与林间低频风。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (55.0, 0.16, 0.3, 0.04),
        (82.41, 0.08, -0.3, 0.03),
        (110.0, 0.04, 0.4, 0.025),
    ])
    wind = lowpass(noise(n, 0.03), 0.18)
    rnd = random.Random(3212)
    crickets = [(rnd.uniform(0.0, 7.6), rnd.uniform(2400.0, 3200.0), rnd.uniform(0.05, 0.12))
                for _ in range(16)]
    crackles = [(rnd.uniform(0.0, 7.8), rnd.uniform(0.02, 0.05), rnd.uniform(0.4, 1.0))
                for _ in range(26)]
    for i in range(n):
        t = i / RATE
        out[i] += wind[i] * 0.11 * (0.5 + 0.5 * math.sin(math.tau * 0.07 * t))
        for ct, cf, cd in crickets:
            dt = t - ct
            if 0.0 <= dt <= cd:
                out[i] += 0.012 * math.sin(math.tau * cf * dt) * math.sin(math.pi * dt / cd)
        for kt, kd, ka in crackles:
            dt = t - kt
            if 0.0 <= dt <= kd:
                out[i] += 0.05 * ka * math.exp(-dt * 70.0)
    out = lowpass(out, 0.80)
    return loopify(normalize(out, 0.52))


def amb_windmill():
    """风车麦田：麦浪风、风车吱呀与鸟鸣。"""
    n = int(8.0 * RATE)
    out = pad_loop(8.0, [
        (130.81, 0.10, 0.5, 0.08),
        (196.0, 0.06, -0.5, 0.06),
        (261.63, 0.04, 0.7, 0.04),
    ])
    wind = lowpass(noise(n, 0.012), 0.24)
    rustle = lowpass(noise(n, 0.004), 0.55)
    rnd = random.Random(3313)
    birds = [(rnd.uniform(0.2, 7.2), rnd.uniform(1800.0, 2600.0)) for _ in range(5)]
    creaks = [(0.8, 0.5), (4.4, 0.7), (6.9, 0.4)]
    for i in range(n):
        t = i / RATE
        out[i] += wind[i] * 0.13 * (0.55 + 0.45 * math.sin(math.tau * 0.06 * t))
        out[i] += rustle[i] * 0.05 * (0.5 + 0.5 * math.sin(math.tau * 0.11 * t))
        for bt, bf in birds:
            dt = t - bt
            if 0.0 <= dt <= 0.35:
                f = bf + 600.0 * math.sin(dt * 40.0)
                out[i] += 0.02 * math.sin(math.tau * f * dt) * math.exp(-dt * 6.0)
        for st, sd in creaks:
            dt = t - st
            if 0.0 <= dt <= sd:
                f = 240.0 - 120.0 * dt / sd
                out[i] += 0.035 * math.sin(math.tau * f * dt) * math.sin(math.pi * dt / sd)
    out = lowpass(out, 0.78)
    return loopify(normalize(out, 0.52))


def sfx_explosion(name, seconds, low, bright, tail):
    n = int(seconds * RATE)
    rnd = random.Random(31)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * tail)
        body = math.sin(math.tau * low * t * (1.0 - t * 0.55)) * 0.8
        noise_part = rnd.uniform(-1.0, 1.0) * bright * math.exp(-t * 9.0)
        out.append((body + noise_part) * env)
    out = lowpass(out, 0.5)
    return normalize(out, 0.95)


def sfx_event():
    n = int(1.8 * RATE)
    base = sfx_explosion("x", 1.8, 120.0, 0.55, 2.6)
    rnd = random.Random(77)
    for i in range(n):
        t = i / RATE
        if t > 0.12:
            base[i] += 0.18 * math.sin(math.tau * (900.0 - 500.0 * t) * t) * math.exp(-(t - 0.12) * 4.0)
        base[i] += rnd.uniform(-0.02, 0.02) * math.exp(-t * 2.0)
    return normalize(base, 0.92)


def sfx_bigboom():
    n = int(2.6 * RATE)
    base = sfx_explosion("x", 2.6, 58.0, 0.7, 2.1)
    rnd = random.Random(5)
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * 1.6)
        base[i] += 0.32 * env * math.sin(math.tau * 44.0 * t)
        base[i] += 0.12 * env * math.sin(math.tau * (1600.0 - 520.0 * t) * t)
        base[i] += rnd.uniform(-0.03, 0.03) * env
    out = lowpass(base, 0.65)
    return normalize(out, 1.0)


def sfx_roulette():
    n = int(0.085 * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * 70.0)
        out.append(env * (math.sin(math.tau * 1850.0 * t) * 0.5 + (1.0 if (i % 9) == 0 else -1.0) * 0.12))
    return normalize(out, 0.8)


def sfx_win():
    n = int(1.5 * RATE)
    notes = [523.25, 659.25, 783.99, 1046.5, 1318.5]
    out = [0.0] * n
    for k, f in enumerate(notes):
        start = 0.11 * k
        for i in range(n):
            t = i / RATE - start
            if t < 0:
                continue
            env = math.exp(-t * 5.0)
            out[i] += 0.22 * env * (math.sin(math.tau * f * t) + 0.35 * math.sin(math.tau * f * 2.0 * t))
    for i in range(n):
        t = i / RATE
        out[i] += 0.05 * math.sin(math.tau * 2637.0 * t) * math.exp(-t * 6.0)
    return normalize(out, 0.85)


def sfx_drop():
    n = int(0.9 * RATE)
    out = [0.0] * n
    for k, f in enumerate([1174.66, 1567.98, 2093.0]):
        start = 0.055 * k
        for i in range(n):
            t = i / RATE - start
            if t < 0:
                continue
            env = math.exp(-t * 9.0)
            out[i] += 0.26 * env * math.sin(math.tau * f * t)
    return normalize(out, 0.8)


def main():
    write_wav("amb_dusk.wav", amb_dusk())
    write_wav("amb_frost.wav", amb_frost())
    write_wav("amb_ember.wav", amb_ember())
    write_wav("amb_jade.wav", amb_jade())
    write_wav("amb_void.wav", amb_void())
    write_wav("amb_suzhou.wav", amb_suzhou())
    write_wav("amb_taihe.wav", amb_taihe())
    write_wav("amb_pingyao.wav", amb_pingyao())
    write_wav("amb_lujiazui.wav", amb_lujiazui())
    write_wav("amb_venice.wav", amb_venice())
    write_wav("amb_iceland.wav", amb_iceland())
    write_wav("amb_leiyu.wav", amb_leiyu())
    write_wav("amb_camp.wav", amb_camp())
    write_wav("sfx_event.wav", sfx_event())
    write_wav("sfx_bigboom.wav", sfx_bigboom())
    write_wav("sfx_roulette.wav", sfx_roulette())
    write_wav("sfx_win.wav", sfx_win())
    write_wav("sfx_drop.wav", sfx_drop())


if __name__ == "__main__":
    main()
