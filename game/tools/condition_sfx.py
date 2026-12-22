# Copyright (c) 2026 Bida Sim fork authors.
#
# condition_sfx.py — web/assets/sfx/*.wav (recordings of the original project,
# MIT) -> game/assets/sfx/*.wav. Same conditioning as web/app/synth.js
# conditionClip(): cut to the impact, drop the room tail, level the clips; the
# strength-dependent lowpass the web applies live is baked in per clip here.
# Also synthesizes the two sounds with no recording: a seamless rolling loop
# and the thud of a ball landing on the slate.
#   python game/tools/condition_sfx.py      (from the repo root; needs numpy)
import os
import wave
import numpy as np

SRC, DST = 'web/assets/sfx', 'game/assets/sfx'
LADDER = {   # dull -> bright, soft -> hard (web/app/synth.js SFX_FILES)
    'click': 's1 s2 s3 s4 m4 m3 m1 m2 h4 h2 h1 h3'.split(),
    'cue': 'm3 m1 m4 m2 h3 h4 h2 h1'.split(),
    'cushion': 's4 s3 s2 s1 m3 m2 m1 m4 h1 h3 h2 h4'.split(),
    'pocket': 'd1 d2 d3 d4 r1 r2 r3'.split(),
}
SHAPE = {    # hold, high/low decay [ms], low-band balance, length [ms], energy
    'click': (7.5, 5.5, 5.5, 0.47, 50, 1.8e-4),
    'cue': (8.5, 6.5, 6.5, 1.3, 60, 1.95e-4),
    'cushion': (5.5, 2.5, 5, 0, 45, 2.2e-4),
    'pocket': (40, 45, 70, 0, 420, 5.6e-4),
}


def corner(kind, g):
    return {'click': 2200 + 9000 * g ** 0.75, 'cushion': 600 + 4200 * g ** 0.9,
            'cue': 2400 + 5000 * g ** 0.8, 'pocket': 1200 + 5200 * 0.6}[kind]


def one_pole(x, a):
    y = 0.0
    out = np.empty_like(x)
    for i, v in enumerate(x):
        y = a * y + (1 - a) * v
        out[i] = y
    return out


def lowpass(x, rate, f):   # one-pole pair
    a = np.exp(-2 * np.pi * min(f, rate * 0.45) / rate)
    return one_pole(one_pole(x, a), a)


def condition(d, rate, shape):
    hold_ms, hi_ms, lo_ms, balance, max_ms, _ = shape
    blk = rate // 2000
    first, last = min(len(d), 6 * blk), min(len(d), int(rate * 0.03))
    head = np.abs(d[first:last]).max()
    on = first
    for b in range(first, last - blk + 1, blk):
        if np.abs(d[b:b + blk]).max() >= 0.4 * head:
            on = b
            break
    s0 = max(0, on - rate // 1000)
    n = min(len(d) - s0, int(rate * max_ms / 1000))
    lp = one_pole(d[:s0 + n], 1 - 5655 / rate)[s0:]
    x = d[s0:s0 + n]
    lead = on - s0
    k = np.maximum(0, np.arange(n) - (lead + int(rate * hold_ms / 1000)) + 1)
    w = np.ones(n)
    if lead:
        w[:lead] = np.arange(lead) / lead
    fade = int(rate * 0.005)
    w[-fade:] *= np.arange(fade)[::-1] / fade
    lo = lp * (1 - 1000 / (lo_ms * rate)) ** k * w
    hi = (x - lp) * (1 - 1000 / (hi_ms * rate)) ** k * w
    e_lo, e_hi = (lo ** 2).sum(), (hi ** 2).sum()
    g_lo = np.clip(np.sqrt(balance * e_hi / e_lo), 0.2, 1) if balance else 1
    return lo * g_lo + hi


def level(y, rate, energy):
    g = 0.5 / np.abs(y).max()
    e = (y ** 2).sum() * g * g / rate
    return y * g * np.clip((energy / e) ** 0.25, 0.5, 1.6)


def write(name, y, rate):
    y = np.clip(y, -0.98, 0.98)
    with wave.open(f'{DST}/{name}.wav', 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes((y * 32767).astype('<i2').tobytes())


os.makedirs(DST, exist_ok=True)
for kind, names in LADDER.items():
    for i, nm in enumerate(names):
        with wave.open(f'{SRC}/{kind}-{nm}.wav') as w:
            rate = w.getframerate()
            assert w.getnchannels() == 1 and w.getsampwidth() == 2
            d = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768
        y = condition(d, rate, SHAPE[kind])
        y = lowpass(y, rate, corner(kind, (i + 1) / len(names)))
        write(f'{kind}-{i:02d}', level(y, rate, SHAPE[kind][5]), rate)

# rolling: cloth rumble, 2 s, filtered in the frequency domain so the loop has no seam
rng = np.random.default_rng(9)
R, N = 44100, 88200
f = np.fft.rfftfreq(N, 1 / R)
spec = np.fft.rfft(rng.standard_normal(N))
spec *= (f / 120) / (1 + (f / 120) ** 2) ** 0.5 / (1 + (f / 420) ** 2)
y = np.fft.irfft(spec, N)
write('roll', y / np.abs(y).max() * 0.5, R)

# landing on the slate: a damped low knock with a little contact noise
t = np.arange(int(R * 0.16)) / R
y = np.sin(2 * np.pi * 165 * t) * np.exp(-t / 0.028) + 0.6 * np.sin(2 * np.pi * 390 * t) * np.exp(-t / 0.012)
y += 0.5 * lowpass(rng.standard_normal(len(t)), R, 1800) * np.exp(-t / 0.006)
y[:22] *= np.arange(22) / 22
y[-220:] *= np.arange(220)[::-1] / 220
write('thud', y / np.abs(y).max() * 0.6, R)
print(len([n for n in os.listdir(DST) if n.endswith('.wav')]), 'clips')
