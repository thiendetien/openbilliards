# Copyright (c) 2026 Bida Sim fork authors.
#
# condition_sfx.py — web/assets/sfx/*.wav (recordings of the original project,
# MIT) -> game/assets/sfx/*.wav. Same conditioning as web/app/synth.js
# conditionClip(): cut to the impact, drop the room tail, level the clips; the
# strength-dependent lowpass the web applies live is baked in per clip here.
# Synthesized here: most of ball on ball (the recordings are muffled), a seamless
# rolling loop and the thud of a ball landing on the slate.
#   python game/tools/condition_sfx.py      (from the repo root; needs numpy)
import os
import wave
import numpy as np

SRC, DST = 'web/assets/sfx', 'game/assets/sfx'
LADDER = {   # dull -> bright, soft -> hard (web/app/synth.js SFX_FILES)
    'cue': 'm3 m1 m4 m2 h3 h4 h2 h1'.split(),
    'cushion': 's4 s3 s2 s1 m3 m2 m1 m4 h1 h3 h2 h4'.split(),
    'pocket': 'd1 d2 d3 d4 r1 r2 r3'.split(),
}
SHAPE = {    # hold, high/low decay [ms], low-band balance, length [ms], energy
    'cue': (8.5, 6.5, 6.5, 1.3, 60, 1.95e-4),
    'cushion': (5.5, 2.5, 5, 0, 45, 2.2e-4),
    'pocket': (40, 45, 70, 0, 420, 5.6e-4),
}


def corner(kind, g):
    return {'cushion': 600 + 4200 * g ** 0.9,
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

# ball on ball, in five characters the player picks from (sound_bank.gd BALLS).
# Phenolic balls hardly ring where we hear: a tone of a few kHz that lasts for
# milliseconds is what makes a click sound like wood. What is heard is the air two
# spheres shove while they push apart for a fraction of a millisecond (Hertz: shorter
# when harder), through a sphere's radiation (Koss & Alfredson 1973), and its
# reflection off the slate.
CLICK_SPEEDS = [0.12, 0.3, 0.6, 1.1, 1.9, 3.0, 4.6, 7.0]   # m/s, see sound_bank.gd
CLICK_TAKES = 4
LOUD = 0.087                 # every click's loudest 5 ms, rms
rng = np.random.default_rng(21)
R, OVER = 44100, 8


def jit(w):
    return 1 + w * rng.uniform(-1, 1)


def push(v, ring):
    """The knock itself; `ring`: (Hz, decay s, amount) of whatever sings along."""
    fs = R * OVER
    t = np.arange(int(fs * 0.05)) / fs
    hold = 1.9e-4 * v ** -0.2 * jit(0.06)
    force = np.where(t < hold, np.maximum(np.sin(np.pi * np.minimum(t, hold) / hold), 0) ** 1.5, 0)
    w0 = 343 / 0.0286
    ball = np.exp(-w0 * t) * (np.cos(w0 * t) - np.sin(w0 * t))   # accelerated sphere
    y = (ball - ball.mean()) / np.abs(ball).max()
    for f, tau, a in ring:
        y = y + a * jit(0.25) * np.sin(2 * np.pi * f * jit(0.03) * t) * np.exp(-t / (tau * jit(0.15)))
    y = np.fft.irfft(np.fft.rfft(y, 2 * len(t)) * np.fft.rfft(force / force.sum(), 2 * len(t)))[:len(t)]
    for ms, a in ((0.16, 0.5), (0.41, 0.22), (0.9, 0.12)):       # the slate, the next balls
        d = int(fs * ms / 1000 * jit(0.12))
        y[d:] += a * y[:-d].copy()
    spec = np.fft.rfft(y)
    spec[int(20000 * 0.05):] = 0
    y = np.fft.irfft(spec, len(t))[::OVER]
    return np.concatenate([np.zeros(8), y])


TAKES = 'h1 h2 h3 m3'.split()   # those that start with a single clean, bright hit


def recorded(v, take, tail_ms, lift):
    """The original project's recordings, their dull top raised by up to `lift` dB."""
    with wave.open(f'{SRC}/click-{TAKES[take % len(TAKES)]}.wav') as w:
        d = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768
    peak = np.abs(d[:int(R * 0.03)]).max()
    on = max(0, int(np.argmax(np.abs(d) > 0.3 * peak)) - 30)
    x = d[on:on + int(R * 0.12)].copy()
    t = np.arange(len(x)) / R
    x *= np.exp(-np.maximum(t - 0.004, 0) / (tail_ms / 1000))
    x[:20] *= np.arange(20) / 20
    f = np.fft.rfftfreq(len(x), 1 / R)
    hard = (v / 7) ** 0.4
    db = lift * (0.35 + 0.65 * hard) * np.clip(np.log2(np.maximum(f, 1) / 2500) / 1.6, 0, 1)
    db -= 9 * np.clip(np.log2(700 / np.maximum(f, 20)), 0, 2)     # no knock on a box
    return np.fft.irfft(np.fft.rfft(x) * 10 ** (db / 20), len(x))


def clack(v, take):
    """One recorded hit (sfx_src/CREDITS.md): as it is when hard, duller and shorter
    when soft, every take at a slightly different pitch."""
    with wave.open('game/tools/sfx_src/billiard-ball-clack.wav') as w:
        d = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768
    rate = 1 + 0.018 * (take % CLICK_TAKES - 1.5) + 0.05 * ((v / 7) ** 0.35 - 0.8)
    x = np.interp(np.arange(0, len(d) - 1, rate), np.arange(len(d)), d)
    hard = min(1, (v / 4.6) ** 0.5)
    x *= np.exp(-np.arange(len(x)) / R / (0.03 + 0.25 * hard))
    if hard < 1:
        x = lowpass(x, R, 2600 + 9000 * hard)
    return np.concatenate([np.zeros(8), x])


def mixed(a, b, part):
    n = max(len(a), len(b))
    a, b = (np.pad(q / np.abs(q).max(), (0, n - len(q))) for q in (a, b))
    return a + part * b


GLASS = ((6900, 0.7e-3, 0.5), (9800, 0.5e-3, 0.45), (13300, 0.35e-3, 0.3))
BALLS = {
    'clack': clack,
    'real': lambda v, k: recorded(v, k, 14, 16),
    'dry': lambda v, k: push(v, ()),
    'clear': lambda v, k: push(v, GLASS),
    'full': lambda v, k: mixed(push(v, GLASS[:2]), recorded(v, k, 22, 12), 0.55),
}


def even(y, by=1.0):
    """Equally loud, whatever the character."""
    n = int(R * 0.005)
    loud = np.sqrt(np.convolve(y ** 2, np.ones(n) / n).max())
    y = y * LOUD * by / loud
    y[-200:] *= np.arange(200)[::-1] / 200
    return y / max(1, np.abs(y).max() / 0.97)


for name, make in BALLS.items():
    os.makedirs(f'{DST}/{name}', exist_ok=True)
    for i, v in enumerate(CLICK_SPEEDS):
        for take in range(CLICK_TAKES):
            write(f'{name}/click-{i * CLICK_TAKES + take:02d}', even(make(v, i + take)), R)
    # the rack bursting open: one hard click, then the others' within some 30 ms
    for take in range(4):
        y = np.zeros(int(R * 0.32))
        hits = [(0.0, 1.0, 7.0)] + [(rng.exponential(0.009), rng.uniform(0.2, 0.6), rng.uniform(1.5, 5)) for _ in range(13)]
        for k, (at, a, v) in enumerate(hits):
            c = even(make(v, take + k)) * a * np.exp(-at / 0.03)
            n = int(min(at, 0.045) * R)
            y[n:n + len(c)] += c
        write(f'{name}/break-{take:02d}', even(y, 1.4), R)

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
print(sum(n.endswith('.wav') for _, _, names in os.walk(DST) for n in names), 'clips')
