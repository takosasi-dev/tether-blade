"""仮の効果音 13 個を合成して audio/<名前>.wav に書く。標準ライブラリだけ・乱数は種を固定(何度回しても同じバイト列)。
16bit PCM・モノラル・44100 Hz。Phase 1 の出来事(刺す・離す・空振り・段が上がる/戻る・落ちる)と、
Phase 2 の出来事(斬る・跳ね返される・当たる・斬るボタン・敵が撃つ・チェックポイント・ゴール)に 1 つずつ。
写し元: parry-duel の tools/gen_sfx.py(コミット df8197f)の部品(tone・hiss・norm・mix・burst・lowpass・reverb・finish)。音はこのゲームの物。
    python tools/gen_sfx.py
"""

import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "audio"
RATE = 44100
TAU = 2 * math.pi
RELEASE = int(0.003 * RATE)  # 部品の尻を切る時の短い下り
HEAD_FADE = int(0.0005 * RATE)  # ファイルの頭
TAIL_FADE = int(0.006 * RATE)  # ファイルの尻


def silence(dur):
    return [0.0] * int(dur * RATE)


def tone(buf, at, dur, f0, f1=None, gain=1.0, decay=0.0, attack=0.0, bend=1.0):
    """正弦波 1 本を buf に足す。f0→f1 へ指数で滑り、exp(-decay*t) で消える。"""
    f1 = f1 or f0
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    phase = 0.0
    for i in range(n):
        t = i / RATE
        e = gain * math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        if t < attack:
            e *= t / attack
        buf[start + i] += e * math.sin(phase)
        phase += TAU * f0 * (f1 / f0) ** ((i / n) ** bend) / RATE


def hiss(rng, buf, at, dur, f0, f1, q, gain=1.0, decay=0.0, attack=0.0, swell=0.0, mode=1):
    """帯域を f0→f1 へ動かしたノイズを buf に足す(状態変数フィルター)。mode: 0 低域・1 帯域・2 高域。swell で山なりの音量。"""
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    low = band = 0.0
    for i in range(n):
        x = i / n
        t = i / RATE
        f = 2 * math.sin(math.pi * min(f0 * (f1 / f0) ** x, 7000.0) / RATE)
        damp = min(1.0 / q, 2.0 / f - 0.5 * f - 0.05)
        high = rng.random() * 2 - 1 - low - damp * band
        band += f * high
        low += f * band
        if swell:
            e = math.sin(math.pi * x ** swell)
        else:
            e = math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        if t < attack:
            e *= t / attack
        buf[start + i] += gain * e * (low, band, high)[mode]


def norm(buf):
    peak = max(abs(s) for s in buf)
    for i in range(len(buf)):
        buf[i] /= peak
    return buf


def mix(dst, src, at=0.0, gain=1.0):
    start = int(at * RATE)
    for i in range(min(len(src), len(dst) - start)):
        dst[start + i] += src[i] * gain


def burst(seed, dur, f0, f1, q, decay, mode=1):
    buf = silence(dur)
    hiss(random.Random(seed), buf, 0, dur, f0, f1, q, decay=decay, mode=mode)
    return norm(buf)


def lowpass(buf, fc, passes=2):
    a = 1 - math.exp(-TAU * fc / RATE)
    for _ in range(passes):
        y = 0.0
        for i in range(len(buf)):
            y += a * (buf[i] - y)
            buf[i] = y
    return buf


def reverb(buf, tail, size=0.7, damp=0.4, wet=0.2):
    """小さな部屋の響き(櫛形 4 本 + 全域通過 2 本)。尻に tail 秒を足して静かに消す。"""
    n = len(buf) + int(tail * RATE)
    dry = buf + [0.0] * (n - len(buf))
    out = [0.0] * n
    for d in (1116, 1188, 1277, 1356):
        line = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(n):
            y = line[idx]
            store = y * (1 - damp) + store * damp
            line[idx] = dry[i] + store * size
            idx = (idx + 1) % d
            out[i] += y
    for d in (556, 441):
        line = [0.0] * d
        idx = 0
        for i in range(n):
            b = line[idx]
            x = out[i]
            line[idx] = x + b * 0.5
            out[i] = b - x
            idx = (idx + 1) % d
    k = wet * max(abs(s) for s in dry) / max(abs(s) for s in out)
    m = len(buf)
    for i in range(n):
        fade = 1.0 if i < m else 0.5 + 0.5 * math.cos(math.pi * (i - m) / (n - m))
        out[i] = (dry[i] + out[i] * k) * fade
    return out


def attach():
    # 杭に刺さる「カシュッ」: 高い打ち込みのノイズ + 短い金属の鳴り + 小さな胴
    out = silence(0.16)
    mix(out, burst(11, 0.015, 3200, 2000, 1.2, 260), gain=0.7)
    metal = silence(0.16)
    for ratio, gain, decay in [(1.0, 1.0, 30), (2.41, 0.5, 45), (3.9, 0.25, 60)]:
        tone(metal, 0, 0.16, 1180 * ratio, gain=gain, decay=decay)
    mix(out, norm(metal), gain=0.5)
    body = silence(0.06)
    tone(body, 0, 0.06, 220, 140, decay=50, bend=0.5)
    mix(out, norm(body), gain=0.5)
    lowpass(out, 6500)
    return reverb(out, 0.1, size=0.6, damp=0.5, wet=0.12)


def detach():
    # 糸が外れて飛び出す「ヒュッ」: 上がっていく風
    out = silence(0.14)
    hiss(random.Random(21), out, 0, 0.14, 600, 2000, 1.4, swell=0.4)
    return lowpass(norm(out), 5000)


def whiff():
    # 空振りの「スカッ」: 短い風と、乾いた小さな音
    out = silence(0.12)
    air = silence(0.12)
    hiss(random.Random(31), air, 0, 0.12, 1200, 700, 1.6, swell=0.5)
    mix(out, norm(air))
    tone(out, 0, 0.04, 520, 380, gain=0.3, decay=60)
    return lowpass(out, 4500)


def tier_up():
    # 段が上がる「キュイン」: 2 音の上がる澄んだ音 + 風。段 3 は画面が音程を上げて鳴らす
    out = silence(0.32)
    for at, f in ((0.0, 784), (0.06, 1175)):
        bell = silence(0.26)
        for ratio, gain, decay in [(1.0, 1.0, 12), (2.0, 0.35, 18), (3.0, 0.12, 26)]:
            tone(bell, 0, 0.26, f * ratio, gain=gain, decay=decay, attack=0.004)
        mix(out, norm(bell), at=at, gain=0.6)
    wind = silence(0.25)
    hiss(random.Random(41), wind, 0, 0.25, 900, 3000, 1.2, swell=0.35)
    mix(out, norm(wind), gain=0.35)
    lowpass(out, 7000)
    return reverb(out, 0.15, size=0.65, damp=0.45, wet=0.18)


def tier_down():
    # 段が戻る「ポン」: 下がる低めの音を小さく
    out = silence(0.14)
    tone(out, 0, 0.14, 520, 330, decay=22, attack=0.003, bend=0.6)
    tone(out, 0, 0.1, 1040, 660, gain=0.2, decay=35, bend=0.6)
    return lowpass(out, 3500)


def fall():
    # 穴に落ちて戻る「ヒューン」: 下がっていく風と音
    out = silence(0.42)
    wind = silence(0.42)
    hiss(random.Random(51), wind, 0, 0.42, 1800, 300, 1.4, swell=0.5)
    mix(out, norm(wind))
    tone(out, 0, 0.42, 900, 260, gain=0.25, attack=0.02, decay=3)
    return lowpass(out, 4000)


def cut():
    # すれ違いの斬り「シャキン」: 鋭い高いノイズの一閃 + 澄んだ金属の鳴り
    out = silence(0.3)
    mix(out, burst(61, 0.05, 6000, 2500, 1.5, 70, mode=2), gain=0.8)
    ring = silence(0.28)
    for ratio, gain, decay in [(1.0, 1.0, 14), (2.76, 0.4, 22), (5.4, 0.15, 30)]:
        tone(ring, 0.005, 0.27, 1560 * ratio, gain=gain, decay=decay)
    mix(out, norm(ring), gain=0.45)
    lowpass(out, 9000, passes=1)
    return reverb(out, 0.12, size=0.6, damp=0.4, wet=0.15)


def bounce_off():
    # 硬い敵に跳ね返される「ガィン」: 鈍い金属の打ち + 下がる低音
    out = silence(0.3)
    mix(out, burst(71, 0.02, 1500, 800, 1.0, 120), gain=0.6)
    for ratio, gain, decay in [(1.0, 1.0, 16), (1.47, 0.6, 20), (2.9, 0.3, 28)]:
        tone(out, 0, 0.28, 330 * ratio, 300 * ratio, gain=gain, decay=decay)
    tone(out, 0, 0.12, 140, 90, gain=0.6, decay=30, bend=0.5)
    return lowpass(norm(out), 4500)


def hurt():
    # 攻撃に当たる「ドッ」: 低い打ちと、ざらついた短いノイズ
    out = silence(0.24)
    tone(out, 0, 0.2, 180, 70, decay=18, bend=0.4)
    mix(out, burst(81, 0.08, 900, 400, 0.9, 40, mode=0), gain=0.7)
    tone(out, 0.02, 0.18, 300, 220, gain=0.25, decay=20)
    return lowpass(norm(out), 3000)


def slash():
    # 斬るボタンの振り「ブン」: 短い風を横に払う
    out = silence(0.14)
    hiss(random.Random(91), out, 0, 0.14, 700, 2600, 1.8, swell=0.6)
    return lowpass(norm(out), 6000)


def shot():
    # 敵が撃つ「ポシュ」: 低めの空気の破裂
    out = silence(0.16)
    mix(out, burst(101, 0.08, 1200, 500, 1.1, 45, mode=0))
    tone(out, 0, 0.08, 420, 260, gain=0.3, decay=40)
    return lowpass(norm(out), 3500)


def checkpoint():
    # チェックポイントを通る「ピン」: 1 音の澄んだ鐘
    out = silence(0.4)
    for ratio, gain, decay in [(1.0, 1.0, 9), (2.0, 0.3, 14), (3.0, 0.1, 20)]:
        tone(out, 0, 0.4, 1047 * ratio, gain=gain, decay=decay, attack=0.003)
    return reverb(lowpass(norm(out), 7000), 0.2, size=0.7, damp=0.45, wet=0.2)


def course_clear():
    # ゴール「タタターン」: 上がる 3 音
    out = silence(0.8)
    for at, f in ((0.0, 784), (0.1, 988), (0.2, 1319)):
        bell = silence(0.55)
        for ratio, gain, decay in [(1.0, 1.0, 6), (2.0, 0.3, 10), (3.0, 0.12, 14)]:
            tone(bell, 0, 0.55, f * ratio, gain=gain, decay=decay, attack=0.004)
        mix(out, norm(bell), at=at, gain=0.5)
    return reverb(lowpass(out, 7000), 0.3, size=0.7, damp=0.45, wet=0.2)


# (名前, 作り方, 最大振幅 dBFS)
SOUNDS = [
    ("attach", attach, -4), ("detach", detach, -9), ("whiff", whiff, -10),
    ("tier_up", tier_up, -5), ("tier_down", tier_down, -12), ("fall", fall, -8),
    ("cut", cut, -3), ("bounce_off", bounce_off, -5), ("hurt", hurt, -4), ("slash", slash, -9),
    ("shot", shot, -10), ("checkpoint", checkpoint, -8), ("course_clear", course_clear, -5),
]


def finish(buf, peak_db):
    """頭と尻を短くフェードしてから、最大振幅を peak_db に合わせて 16bit にする。"""
    n = len(buf)
    faded = [s * min(1.0, i / HEAD_FADE, (n - 1 - i) / TAIL_FADE) for i, s in enumerate(buf)]
    scale = 10 ** (peak_db / 20) * 32767 / max(abs(s) for s in faded)
    return struct.pack("<%dh" % n, *(round(s * scale) for s in faded))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make, peak_db in SOUNDS:
        data = finish(make(), peak_db)
        with wave.open(str(OUT / (name + ".wav")), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data)
        print("%-10s %4d ms  %5.1f dBFS" % (name, len(data) * 500 // RATE, peak_db))


if __name__ == "__main__":
    main()
