"""区域ごとの BGM 4 曲(area1〜area4)を合成して audio/bgm/<名前>.wav に書く。標準ライブラリだけ・乱数は種を固定(何度回しても同じバイト列)。
1 曲は 16 小節・小節の切れ目ちょうどで 1 周し、尾は頭へ回し、響きは直前の尾を頭に敷いてから掛け、頭と尻は数 ms で 0 にする(ゲームは WAV をそのまま繰り返す)。
写し元: parry-duel の tools/gen_bgm.py(コミット 9fe2749)。部品は tools/gen_sfx.py のもの。16bit PCM・モノラル・44100 Hz。
    python tools/gen_bgm.py
"""

import array
import hashlib
import math
import random
import sys
import time
import wave
from pathlib import Path

from gen_sfx import RATE, TAU, burst, hiss, lowpass, mix, norm, reverb, silence, tone

OUT = Path(__file__).resolve().parents[1] / "audio" / "bgm"
PEAK_MAX_DB = -8.5  # 効果音の下に敷く。ピークはこれ以下(−8 dBFS 以下)
RMS_TARGET_DB = -22.0
HEAD_FADE = 0.003  # 秒。頭と尻を余弦で 0 にする
TAIL_FADE = 0.005
PRE_ROLL = 3.0  # 響きの前に敷く前の周の尻(秒)
SIZE = 4096  # 波形表の長さ

_NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def n(name):
    """音名 → MIDI 番号。'F#4'・'Bb3' など。"""
    m, i = _NAMES[name[0]], 1
    while name[i] in "#b":
        m += 1 if name[i] == "#" else -1
        i += 1
    return 12 * (int(name[i:]) + 1) + m


def notes(text):
    return [n(x) for x in text.split()]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def rms(buf):
    return math.sqrt(sum(s * s for s in buf) / len(buf)) or 1e-12


def db(x):
    return 20 * math.log10(max(x, 1e-12))


def put(dst, src, at, gain=1.0):
    """src を dst の at サンプル目から足す。1 周の終わりを越えた分は頭へ回す。"""
    size = len(dst)
    at %= size
    i = 0
    while i < len(src):
        k = min(len(src) - i, size - at)
        dst[at:at + k] = [d + s * gain for d, s in zip(dst[at:at + k], src[i:i + k])]
        i += k
        at = 0


def fade(buf, attack, release):
    """頭を attack 秒で上げ、尻を release 秒で下げる(どちらも余弦)。頭の 1 つ目と尻の最後は 0 になる。"""
    size = len(buf)
    a, r = max(1, int(attack * RATE)), max(1, int(release * RATE))
    for i in range(min(a, size)):
        buf[i] *= 0.5 - 0.5 * math.cos(math.pi * i / a)
    for i in range(max(0, size - r), size):
        buf[i] *= 0.5 - 0.5 * math.cos(math.pi * (size - 1 - i) / r)
    return buf


# ---- 音色 -------------------------------------------------------------------------------------------

_cache = {}


def table(amps):
    """1 周期の波形(amps[k-1] が k 倍音の大きさ)。補間のために頭の 1 点を尻に足しておく。"""
    key = ("table", amps)
    if key not in _cache:
        t = norm([sum(a * math.sin(TAU * k * j / SIZE) for k, a in enumerate(amps, 1)) for j in range(SIZE)])
        _cache[key] = t + t[:1]
    return _cache[key]


def bowed(amps, m, dur, attack, release, cents=(-7, 0, 6)):
    """弦の合奏のような持続音。少しずらした 3 本を重ねてうならせる。dur 秒の後、release 秒で消える。"""
    key = ("bowed", amps, m, round(dur, 4), attack, release, cents)
    if key in _cache:
        return _cache[key]
    tab = table(amps)
    size = int((dur + release) * RATE)
    out = [0.0] * size
    rng = random.Random(m * 131 + len(cents))
    for c in cents:
        inc = SIZE * hz(m) * 2 ** (c / 1200) / RATE
        p = rng.random() * SIZE
        for i in range(size):
            j = int(p)
            a = tab[j]
            out[i] += a + (tab[j + 1] - a) * (p - j)
            p += inc
            if p >= SIZE:
                p -= SIZE
    k = 1 / len(cents)
    a, d = int(attack * RATE), int(dur * RATE)
    for i in range(size):
        if i < a:
            e = 0.5 - 0.5 * math.cos(math.pi * i / a)
        elif i < d:
            e = 1.0
        else:
            e = 0.5 + 0.5 * math.cos(math.pi * (i - d) / (size - d))
        out[i] *= e * k
    _cache[key] = out
    return out


def pluck(m, dur, decay, bright, variant=0):
    """弦をはじく音(Karplus-Strong)。decay 秒で −60 dB。bright は最初のノイズを丸める Hz。dur 秒の後は 0.08 秒で消す。最大振幅は 1。"""
    key = ("pluck", m, round(dur, 4), decay, bright, variant)
    if key in _cache:
        return _cache[key]
    period = RATE / hz(m)
    size = int(period - 0.6)
    frac = period - 0.5 - size  # 平均の 0.5 サンプルの残りを全域通過で作る(音程を合わせる)
    c = (1 - frac) / (1 + frac)
    rng = random.Random(m * 977 + variant)
    line = lowpass([rng.random() * 2 - 1 for _ in range(size)], bright, 2)
    mean = sum(line) / size
    line = [x - mean for x in line]
    g = 0.001 ** (period / (decay * RATE))
    count = int((dur + 0.08) * RATE)
    out = [0.0] * count
    idx = 0
    prev = ax = ay = 0.0
    for i in range(count):
        x = line[idx]
        out[i] = x
        y = g * 0.5 * (x + prev)
        prev = x
        ay = c * (y - ay) + ax
        ax = y
        line[idx] = ay
        idx += 1
        if idx == size:
            idx = 0
    out = norm(fade(out, 0.0005, 0.08))
    _cache[key] = out
    return out


def drive(buf, amount):
    for i in range(len(buf)):
        buf[i] = math.tanh(buf[i] * amount)
    return buf


def thump(dur, f0, f1, decay, amount=2.2):
    """低い胴(f0→f1 へ落ちる正弦 + 2 倍音)をつぶして倍音を足す。(parry-duel の gen_sfx から写した)"""
    body = silence(dur)
    tone(body, 0, dur, f0, f1, decay=decay, bend=0.45)
    tone(body, 0, dur * 0.6, f0 * 2, f1 * 2, gain=0.5, decay=decay * 1.5, bend=0.45)
    return drive(norm(body), amount)


def drum(seed, dur, f0, f1, decay, modes, skin, amount):
    """膜の太鼓。音程の落ちる胴 + 円い膜の整数倍でない倍音 + 打った所のノイズ + 小さな部屋の響き。"""
    out = silence(dur)
    mix(out, thump(dur, f0, f1, decay, amount))
    for ratio, gain, dec in modes:
        tone(out, 0, dur, f0 * ratio, f1 * ratio, gain=gain, decay=dec, bend=0.45)
    mix(out, burst(seed, 0.04, skin, skin * 0.5, 0.8, 70, mode=0), gain=0.3)
    out = lowpass(out, 3000, 1)
    return norm(reverb(norm(out), 0.25, size=0.7, damp=0.45, wet=0.18))


def shaker(seed):
    """高い所だけのノイズの粒(7 kHz より上)。拍を刻む。"""
    out = silence(0.07)
    hiss(random.Random(seed), out, 0, 0.07, 7000, 6500, 1.2, swell=0.35, mode=2)
    out = lowpass(norm(out), 12000, 1)
    return norm(reverb(norm(out), 0.12, size=0.6, damp=0.5, wet=0.2))


def tick(seed):
    """歯車・金属の細かい刻み。短い金属の鳴り + 高いノイズ。"""
    out = silence(0.05)
    for ratio, gain, dec in [(1.0, 1.0, 60), (1.47, 0.7, 70), (2.09, 0.5, 80), (2.57, 0.4, 90)]:
        tone(out, 0, 0.05, 3300 * ratio, gain=gain, decay=dec)
    mix(out, burst(seed, 0.02, 7000, 5000, 1.2, 150, mode=2), gain=0.6)
    return norm(lowpass(out, 11000, 1))


def clank(seed, f, dur):
    """金属の板を叩く音(整数倍でない倍音 + 打った所のノイズ)。"""
    out = silence(dur)
    for ratio, gain, dec in [(1.0, 1.0, 26), (2.76, 0.6, 34), (5.4, 0.35, 48), (8.93, 0.2, 64)]:
        tone(out, 0, dur, f * ratio, gain=gain, decay=dec)
    mix(out, burst(seed, 0.012, 5000, 3000, 1.2, 300, mode=2), gain=0.5)
    return norm(reverb(norm(lowpass(out, 9000, 1)), 0.1, size=0.6, damp=0.5, wet=0.15))


def wind(count, rng, lo, hi, gusts):
    """高いノイズの風。2 本の一次低域通過の差で帯域を作り、ゆっくりした山(1 周の中で整数回)で強弱をつける。"""
    a = 1 - math.exp(-TAU * hi / RATE)
    b = 1 - math.exp(-TAU * lo / RATE)
    s1 = s2 = 0.0
    out = [0.0] * count
    for i in range(count):
        x = rng.random() * 2 - 1
        s1 += a * (x - s1)
        s2 += b * (x - s2)
        out[i] = s1 - s2
    for i in range(count):
        t = i / count
        e = 0.55 + 0.25 * math.sin(TAU * gusts[0] * t + 1.0) + 0.2 * math.sin(TAU * gusts[1] * t + 2.0)
        out[i] *= e
    return out


# ---- 仕上げ(響き・EQ) ---------------------------------------------------------------------------------

def hall(buf, size, damp, wet, predelay=0.02):
    """広い部屋の響き(櫛形 8 本 + 全域通過 4 本。Freeverb の長さ)。同じ長さで返す。wet は響きの RMS を元の RMS の何倍にするか。"""
    count = len(buf)
    pd = int(predelay * RATE)
    x = [0.0] * pd + buf[:count - pd]
    acc = [0.0] * count
    for d in (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617):
        line = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(count):
            y = line[idx]
            store = y * (1 - damp) + store * damp
            line[idx] = x[i] + store * size
            idx += 1
            if idx == d:
                idx = 0
            acc[i] += y
    for d in (556, 441, 341, 225):
        line = [0.0] * d
        idx = 0
        for i in range(count):
            b = line[idx]
            v = acc[i]
            line[idx] = v + b * 0.5
            acc[i] = b - v
            idx += 1
            if idx == d:
                idx = 0
    k = wet * rms(buf) / rms(acc)
    return [a + b * k for a, b in zip(buf, acc)]


def biquad(buf, b0, b1, b2, a1, a2):
    out = [0.0] * len(buf)
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(buf):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[i] = y
    return out


def _rbj(kind, f, q=0.7071, gain_db=0.0):
    """RBJ の式の 2 次フィルター係数(b0, b1, b2, a1, a2)。"""
    w = TAU * f / RATE
    cs, al = math.cos(w), math.sin(w) / (2 * q)
    a = 10 ** (gain_db / 40)
    if kind == "lp":
        b, den = ((1 - cs) / 2, 1 - cs, (1 - cs) / 2), (1 + al, -2 * cs, 1 - al)
    elif kind == "hp":
        b, den = ((1 + cs) / 2, -(1 + cs), (1 + cs) / 2), (1 + al, -2 * cs, 1 - al)
    else:  # peak
        b, den = (1 + al * a, -2 * cs, 1 - al * a), (1 + al / a, -2 * cs, 1 - al / a)
    return b[0] / den[0], b[1] / den[0], b[2] / den[0], den[1] / den[0], den[2] / den[0]


def filt(buf, kind, f, q=0.7071, gain_db=0.0):
    return biquad(buf, *_rbj(kind, f, q, gain_db))


# 効果音(斬る・刺す)の鳴りの帯域を少し空ける
CUTS = [(1560, 1.0, -4.0)]


def master(dry, size, damp, wet, top, extra=None):
    """1 周の dry に響きと EQ を掛ける。直前の周の尻(PRE_ROLL 秒)を頭に敷いてから掛け、敷いた分を捨てる(響きの尾が頭へ回った形になる)。
    extra(高い所だけの粒・風)は響きを通さずに後から足す。"""
    pre = int(PRE_ROLL * RATE)
    x = hall(dry[-pre:] + dry, size, damp, wet)
    x = filt(x, "hp", 35)
    for f, q, g in CUTS:
        x = filt(x, "peak", f, q, g)
    x = filt(filt(x, "lp", top), "lp", top)
    out = x[pre:]
    if extra is not None:
        out = [a + b for a, b in zip(out, extra)]
    return out


# ---- 曲の組み立ての部品 --------------------------------------------------------------------------------

class Song:
    """bpm の拍が整数サンプル(44100×60÷bpm)になる曲だけ受け付ける。位置は拍(小節 = 4 拍)で指定する。"""

    def __init__(self, bpm, bars, seed):
        self.B = 2646000 // bpm
        assert self.B * bpm == 2646000, "bpm は 1 拍が整数サンプルになる値"
        self.size = self.B * 4 * bars
        self.out = [0.0] * self.size
        self.hi = [0.0] * self.size  # 響きを通さない高い所
        self.rng = random.Random(seed)

    def at(self, beats, jitter=0.0):
        return int(beats * self.B + self.rng.uniform(-jitter, jitter) * RATE)

    def sec(self, beats):
        return beats * self.B / RATE

    def put(self, src, beats, gain, buf=None, jitter=0.0):
        put(self.out if buf is None else buf, src, self.at(beats, jitter), gain)


def lines(chords, cap):
    """和音の並び [(拍, 長さ, [音...])] を、声部ごとの音符 [(拍, 長さ, 音)] にする。同じ音が続けば cap 拍までつなぐ。"""
    out = []
    for v in range(len(chords[0][2])):
        cur = None
        for at, length, ns in chords:
            m = ns[v]
            if cur and cur[2] == m and cur[1] + length <= cap:
                cur[1] += length
            else:
                if cur:
                    out.append(tuple(cur))
                cur = [at, length, m]
        out.append(tuple(cur))
    return out


def melody(text):
    """'0:1:E5 1:.5:D5' → [(拍, 長さ, 音)]。"""
    out = []
    for tok in text.split():
        at, length, name = tok.split(":")
        out.append((float(at), float(length), n(name)))
    return out


def chord_table(prog, table_):
    """'C G Am' → 小節ごとの (バスの音, 和音の音 [...])。"""
    return [(n(table_[c][0]), notes(table_[c][1])) for c in prog.split()]


# ---- 曲 ----------------------------------------------------------------------------------------------

def area1():
    """杭の原。120 BPM・4/4・16 小節(32 秒)・ハ長調(C G Am F C G F G / C Em F G Am F G G)。
    はじく弦の裏打ち + はじくベース + 柔らかい合奏の和音 + 軽い太鼓と高い粒。5 小節目からはじく弦の旋律。"""
    s = Song(120, 16, 101)
    pad = tuple(1.0 / k ** 1.6 for k in range(1, 9))
    table_ = {"C": ("C3", "G3 C4 E4"), "G": ("G2", "G3 B3 D4"), "Am": ("A2", "A3 C4 E4"),
              "F": ("F2", "A3 C4 F4"), "Em": ("E2", "G3 B3 E4")}
    bars = chord_table("C G Am F C G F G C Em F G Am F G G", table_)

    kick = drum(300, 0.7, 95, 58, 7.0, [(1.59, 0.3, 16)], 800, 1.2)
    frame = drum(310, 0.3, 220, 150, 16.0, [(1.59, 0.3, 30)], 1300, 1.2)
    shakers = [shaker(320 + i) for i in range(3)]

    for a, length, m in lines([(i * 4, 4, ns) for i, (_, ns) in enumerate(bars)], 8):
        s.put(bowed(pad, m, s.sec(length), 0.35, 0.7), a, 0.2)
    for i, (bass, ns) in enumerate(bars):
        for beat, semi in ((0, 0), (1, 7), (2, 0), (2.5, 0), (3, 7)):
            s.put(pluck(bass + semi, 0.3, 0.5, 900, 0), i * 4 + beat, 0.5, jitter=0.003)
        for beat in (0.5, 1.5, 2.5, 3.5):
            for k, m in enumerate(ns):
                s.put(pluck(m + 12, 0.18, 0.4, 2200, k), i * 4 + beat + k * 0.01, 0.17, jitter=0.002)
        s.put(kick, i * 4, 0.6)
        if i >= 2:
            s.put(kick, i * 4 + 2, 0.5)
            s.put(frame, i * 4 + 1, 0.3)
            s.put(frame, i * 4 + 3, 0.3)
        for slot in range(8):
            s.put(shakers[s.rng.randrange(3)], i * 4 + slot * 0.5, 0.1 * (0.6 if slot % 2 == 0 else 1.0), buf=s.hi, jitter=0.002)

    mel = {
        5: "0:1:E5 1:.5:D5 1.5:.5:C5 2:1:E5 3:1:G5", 6: "0:1.5:D5 1.5:.5:B4 2:2:D5",
        7: "0:1:C5 1:.5:A4 1.5:.5:C5 2:1:F5 3:1:D5", 8: "0:1:D5 1:1:B4 2:2:G4",
        9: "0:1:G5 1:.5:E5 1.5:.5:G5 2:2:A5", 10: "0:1:G5 1:1:E5 2:1:B4 3:1:E5",
        11: "0:1:A5 1:.5:G5 1.5:.5:F5 2:1:F5 3:1:C5", 12: "0:2:D5 2:1:G5 3:1:F5",
        13: "0:1:E5 1:.5:C5 1.5:.5:E5 2:2:A5", 14: "0:1:A5 1:.5:G5 1.5:.5:F5 2:2:C5",
        15: "0:1:D5 1:.5:E5 1.5:.5:F5 2:2:G5", 16: "0:2:D5 2:1:B4 3:1:D5",
    }
    for bar, text in mel.items():
        for at, length, m in melody(text):
            s.put(pluck(m, s.sec(length) + 0.3, 2.0, 3500, 0), (bar - 1) * 4 + at, 0.5)
    return master(s.out, 0.82, 0.4, 0.4, 6000, extra=s.hi)


def area2():
    """風の谷。126 BPM・4/4・16 小節(30.5 秒)・ニ調ドリア(Dm Dm C C F G Dm Am / Dm Dm C Em F G Dm Dm)。
    ゆっくり立ち上がる合奏 + 低い弦の持続 + 高い所で浮く撥弦の分散和音 + 高いノイズの風。5 小節目から鐘のような旋律、太鼓は静か。"""
    s = Song(126, 16, 202)
    pad = tuple(1.0 / k ** 1.3 for k in range(1, 11))
    deep = (1.0, 0.25, 0.08)
    table_ = {"Dm": ("D2", "D3 A3 D4 E4"), "C": ("C2", "C3 G3 D4 E4"), "F": ("F2", "F3 A3 C4 G4"),
              "G": ("G2", "G3 B3 D4 A4"), "Am": ("A2", "A3 C4 E4 B4"), "Em": ("E2", "E3 B3 D4 G4")}
    bars = chord_table("Dm Dm C C F G Dm Am Dm Dm C Em F G Dm Dm", table_)

    tom = drum(400, 0.8, 100, 62, 6.0, [(1.59, 0.3, 14), (2.14, 0.2, 18)], 800, 1.3)
    frame = drum(410, 0.3, 210, 150, 16.0, [(1.59, 0.3, 30)], 1300, 1.2)
    shakers = [shaker(420 + i) for i in range(3)]
    pattern = (0, 2, 1, 3, 2, 3, 1, 2)

    for a, length, m in lines([(i * 4, 4, ns) for i, (_, ns) in enumerate(bars)], 8):
        s.put(bowed(pad, m, s.sec(length), 0.9, 1.6), a, 0.2)
    for a, length, m in lines([(i * 4, 4, [b]) for i, (b, _) in enumerate(bars)], 8):
        s.put(bowed(deep, m, s.sec(length), 0.25, 1.0, (-3, 3)), a, 0.3)
    for i, (_, ns) in enumerate(bars):
        for slot, idx in enumerate(pattern):
            g = (0.6 if i < 2 else 1.0) * (1.0 if slot % 2 == 0 else 0.75) * 0.22
            s.put(pluck(ns[idx] + 12, 0.5, 1.2, 2600, s.rng.randrange(3)), i * 4 + slot * 0.5, g, jitter=0.004)
        if i >= 4:
            s.put(tom, i * 4, 0.55)
            if i >= 8:
                s.put(tom, i * 4 + 2.5, 0.4)
                s.put(frame, i * 4 + 1, 0.2)
                s.put(frame, i * 4 + 3, 0.2)
            for slot in range(8):
                s.put(shakers[s.rng.randrange(3)], i * 4 + slot * 0.5, 0.08 * (0.6 if slot % 2 == 0 else 1.0), buf=s.hi, jitter=0.002)

    mel = {
        5: "0:1.5:A5 1.5:.5:G5 2:2:F5", 6: "0:1:E5 1:1:D5 2:2:B4", 7: "0:1.5:A4 1.5:.5:D5 2:1:F5 3:1:E5", 8: "0:3:E5 3:1:D5",
        9: "0:1:A5 1:.5:F5 1.5:.5:D5 2:2:E5", 10: "0:2:F5 2:1:A5 3:1:G5", 11: "0:1.5:E5 1.5:.5:D5 2:2:C5", 12: "0:2:B4 2:1:D5 3:1:E5",
        13: "0:1:A5 1:1:G5 2:2:F5", 14: "0:1.5:D5 1.5:.5:E5 2:2:G5", 15: "0:2:A5 2:2:F5", 16: "0:4:D5",
    }
    for bar, text in mel.items():
        for at, length, m in melody(text):
            s.put(pluck(m, s.sec(length) + 0.4, 3.0, 3500, 1), (bar - 1) * 4 + at, 0.5)

    out = master(s.out, 0.88, 0.35, 0.7, 5500)
    air = wind(s.size, random.Random(203), 1800, 6000, (3, 7))
    k = 0.45 * rms(out) / rms(air)
    return [a + b * k + c for a, b, c in zip(out, air, s.hi)]


def area3():
    """歯車の工場。135 BPM・4/4・16 小節(28.4 秒)・ホ短調(E E C D E E C B / E G C D E G D B)。
    毎拍の太鼓 + 金属の板と 16 分の細かい刻み + はじく低音の 8 分の反復 + 短い和音の打ち込み(3+3+2)。9 小節目から高い分散和音、5〜8・13〜16 小節に弦の旋律。"""
    s = Song(135, 16, 303)
    saw = tuple(1.0 / k for k in range(1, 17))
    lead = tuple(1.0 / k ** 1.1 for k in range(1, 13))
    table_ = {"E": ("E2", "E3 B3 E4", "E4 G4 B4 E5"), "C": ("C2", "C3 G3 C4", "C4 E4 G4 C5"),
              "D": ("D2", "D3 A3 D4", "D4 F#4 A4 D5"), "B": ("B1", "B2 F#3 B3", "B3 D#4 F#4 B4"),
              "G": ("G2", "G3 D4 G4", "G3 B3 D4 G4")}
    prog = "E E C D E E C B E G C D E G D B".split()

    kick = drum(500, 0.35, 110, 55, 10.0, [(1.59, 0.25, 20)], 900, 2.0)
    ticks = [tick(510 + i) for i in range(4)]
    snare = clank(520, 330, 0.22)
    anvil = clank(521, 880, 0.3)
    bass_pat = ((0, 0, 1.0), (0.5, 0, 0.6), (1, 12, 0.8), (1.5, 0, 0.6), (2, 0, 0.9), (2.5, 0, 0.6), (3, 7, 0.8), (3.5, 0, 0.6))
    tick_acc = (0.5, 0.3, 0.9, 0.3)
    arp_pat = (0, 1, 2, 3, 2, 1, 2, 3, 0, 1, 2, 3, 2, 1, 3, 2)

    for i, name in enumerate(prog):
        bass, power, arp = n(table_[name][0]), notes(table_[name][1]), notes(table_[name][2])
        for beat, semi, acc in bass_pat:
            s.put(pluck(bass + semi, 0.1, 0.22, 1000, s.rng.randrange(3)), i * 4 + beat, 0.45 * acc, jitter=0.002)
        for beat in (0, 1.5, 3):
            for m in power:
                s.put(bowed(saw, m, s.sec(0.4), 0.01, 0.12, (-5, 5)), i * 4 + beat, 0.1)
        for beat in ((0, 2) if i < 2 else (0, 1, 2, 3)):
            s.put(kick, i * 4 + beat, 0.75 if beat % 2 == 0 else 0.6)
        if i >= 2:
            s.put(snare, i * 4 + 1, 0.3)
            s.put(snare, i * 4 + 3, 0.3)
        if i >= 4:
            s.put(anvil, i * 4 + 0.5, 0.18)
            s.put(anvil, i * 4 + 2.5, 0.18)
        for slot in range(16):
            s.put(ticks[s.rng.randrange(4)], i * 4 + slot * 0.25, 0.1 * tick_acc[slot % 4], buf=s.hi, jitter=0.002)
        if i >= 8:
            for slot, idx in enumerate(arp_pat):
                s.put(pluck(arp[idx] + 12, 0.1, 0.2, 2500, s.rng.randrange(3)), i * 4 + slot * 0.25, 0.17 * (1.0 if slot % 4 == 0 else 0.7))

    hook1 = {
        5: "0:.5:E4 .5:.5:G4 1:1:B4 2:.5:A4 2.5:.5:G4 3:1:E4", 6: "0:.5:E4 .5:.5:G4 1:1:B4 2:1:D5 3:1:B4",
        7: "0:.5:C5 .5:.5:B4 1:1:G4 2:.5:E4 2.5:.5:G4 3:1:C5", 8: "0:1:F#4 1:1:B4 2:2:D#5",
    }
    hook2 = {
        13: hook1[5], 14: "0:.5:G4 .5:.5:B4 1:1:D5 2:1:B4 3:1:G4",
        15: "0:.5:D5 .5:.5:A4 1:1:F#4 2:.5:A4 2.5:.5:D5 3:1:F#5", 16: "0:1:F#4 1:1:B4 2:1:D#5 3:1:F#5",
    }
    for bar, text in {**hook1, **hook2}.items():
        for at, length, m in melody(text):
            s.put(bowed(lead, m, s.sec(length), 0.02, 0.15, (-5, 5)), (bar - 1) * 4 + at, 0.22)
    return master(s.out, 0.7, 0.45, 0.25, 7000, extra=s.hi)


def area4():
    """空の城。144 BPM・4/4・16 小節(26.7 秒)・イ短調(Am F C G Am F G E / Am F C G F G Am E)。
    大きな太鼓(4 小節ごとに詰め) + 低い弦の 16 分のはじき + 幅のある合奏 + 高い弦の旋律(オクターブ下を重ねる)。9 小節目から最上の音の震え(トレモロ)。"""
    s = Song(144, 16, 404)
    strings = tuple(1.0 / k for k in range(1, 15))
    deep = (1.0, 0.3, 0.12)
    table_ = {"Am": ("A2", "A3 C4 E4 A4"), "F": ("F2", "A3 C4 F4 A4"), "C": ("C3", "G3 C4 E4 G4"),
              "G": ("G2", "G3 B3 D4 G4"), "E": ("E2", "G#3 B3 E4 G#4")}
    prog = "Am F C G Am F G E Am F C G F G Am E"
    bars = chord_table(prog, table_)

    taikos = [drum(600 + i, 0.9, 84, 54, 5.0, [(1.59, 0.35, 14), (2.14, 0.22, 18), (2.65, 0.12, 24)], 900, 1.5) for i in range(3)]
    frames = [drum(610 + i, 0.35, 200, 140, 14.0, [(1.59, 0.3, 30), (2.14, 0.2, 40)], 1300, 1.3) for i in range(2)]
    shakers = [shaker(620 + i) for i in range(4)]
    accent = (1.0, 0.4, 0.5, 0.4, 0.55, 0.4, 0.9, 0.4, 0.5, 0.4, 0.55, 0.4, 0.9, 0.4, 0.6, 0.45)

    for a, length, m in lines([(i * 4, 4, ns) for i, (_, ns) in enumerate(bars)], 8):
        s.put(bowed(strings, m, s.sec(length), 0.4, 0.5), a, 0.17)
    for a, length, m in lines([(i * 4, 4, [b]) for i, (b, _) in enumerate(bars)], 8):
        s.put(bowed(deep, m, s.sec(length), 0.05, 0.3, (-3, 3)), a, 0.3)
    for i, (bass, ns) in enumerate(bars):
        hits = {0: 1.0, 6: 0.75, 10: 0.7, 12: 0.9}
        if i < 2:
            hits = {0: 1.0, 8: 0.8}
        elif i % 4 == 3:
            hits = {0: 1.0, 4: 0.6, 6: 0.7, 8: 0.8, 10: 0.7, 12: 0.8, 13: 0.7, 14: 0.9, 15: 0.8}
        for slot, v in hits.items():
            s.put(taikos[s.rng.randrange(3)], i * 4 + slot / 4, 0.8 * v, jitter=0.003)
        if i >= 4:
            for slot in (4, 12):
                s.put(frames[s.rng.randrange(2)], i * 4 + slot / 4, 0.3, jitter=0.003)
        if i >= 2:
            for slot in range(16):
                v = (0.55, 0.3, 0.9, 0.3)[slot % 4]
                s.put(shakers[s.rng.randrange(4)], i * 4 + slot / 4, 0.09 * v, buf=s.hi, jitter=0.002)
        for slot, v in enumerate(accent):
            m = bass + (12 if slot in (10, 14) else 0)
            s.put(pluck(m, 0.11, 0.35, 1300, s.rng.randrange(3)), i * 4 + slot / 4, 0.38 * v * s.rng.uniform(0.9, 1.0))
        if i >= 8:  # 最上の音を 9 Hz で震わせる
            m = ns[3] + 12
            start = s.at(i * 4)
            note = bowed(strings, m, s.sec(4), 0.3, 0.4)
            note = [x * (1 - 0.6 * (0.5 + 0.5 * math.cos(TAU * 9 * (start + k) / RATE))) for k, x in enumerate(note)]
            put(s.out, note, start, 0.1)

    mel = {
        5: "0:1:A4 1:.5:C5 1.5:.5:E5 2:2:A5", 6: "0:1:A5 1:.5:G5 1.5:.5:F5 2:2:C5", 7: "0:1:B4 1:.5:D5 1.5:.5:G5 2:2:D5", 8: "0:1:G#4 1:1:B4 2:1:E5 3:1:G#5",
        9: "0:1:C5 1:1:E5 2:2:A5", 10: "0:1:C6 1:1:A5 2:2:F5", 11: "0:1:E5 1:1:G5 2:1:C6 3:1:B5", 12: "0:1:D6 1:1:B5 2:2:G5",
        13: "0:1:A5 1:.5:C6 1.5:.5:A5 2:2:F5", 14: "0:1:B5 1:.5:D6 1.5:.5:B5 2:2:G5", 15: "0:1:C6 1:1:B5 2:2:A5", 16: "0:1:G#5 1:1:B5 2:1:E6 3:1:B5",
    }
    for bar, text in mel.items():
        for at, length, m in melody(text):
            for octave, gain in ((0, 0.3), (-12, 0.15)):
                s.put(bowed(strings, m + octave, s.sec(length), 0.06, 0.2), (bar - 1) * 4 + at, gain)
    return master(s.out, 0.85, 0.35, 0.5, 6000, extra=s.hi)


TRACKS = [("area1", area1), ("area2", area2), ("area3", area3), ("area4", area4)]


# ---- 書き出し(大きさをそろえ、頭と尻を 0 に) ---------------------------------------------------------------

def finish(loop):
    """頭と尻を上げ下げし、RMS を RMS_TARGET_DB に寄せる。ピークは tanh の天井(PEAK_MAX_DB)で抑える。16bit にして返す。"""
    loop = fade(list(loop), HEAD_FADE, TAIL_FADE)
    target = 10 ** (RMS_TARGET_DB / 20)
    ceil = 10 ** (PEAK_MAX_DB / 20)
    g = target / rms(loop)
    for _ in range(5):
        y = [ceil * math.tanh(x * g / ceil) for x in loop]
        g *= target / rms(y)
    y = [ceil * math.tanh(x * g / ceil) for x in loop]
    return array.array("h", (max(-32767, min(32767, round(v * 32767))) for v in y))


def main():
    sys.stdout.reconfigure(encoding="utf-8")  # cp932 のコンソールでも日本語の print で落ちない
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in TRACKS:
        started = time.time()
        pcm = finish(make())
        path = OUT / (name + ".wav")
        with wave.open(str(path), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        f = [v / 32768 for v in pcm]
        print("%s: %.3f 秒 (%d サンプル)  ピーク %.1f dBFS  RMS %.1f dBFS  頭 %d・尻 %d  sha256 %s  (%.1f 秒で合成)" % (
            name, len(pcm) / RATE, len(pcm), db(max(abs(v) for v in f)), db(rms(f)), pcm[0], pcm[-1],
            hashlib.sha256(path.read_bytes()).hexdigest()[:16], time.time() - started))


if __name__ == "__main__":
    main()
