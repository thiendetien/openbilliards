# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_sfx.py — the sounds beside those of the balls: buttons, chalk, a rack being set, fouls,
# wins and the cups. All made here out of sines and noise; only the rack is put together from
# the game's own ball clicks.     python tools/ui_sfx.py     -> assets/sfx/ui-*.wav
import os
import wave
import numpy as np

RATE, OUT = 44100, os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
rng = np.random.default_rng(9)


def span(s):
    return np.arange(int(s * RATE)) / RATE


def add(into, x, at=0.0, gain=1.0):
    i = int(at * RATE)
    into[i:i + len(x)] += gain * x[:len(into) - i]
    return into


def band(x, lo, hi):
    """Keeps what lies between two frequencies, with soft shoulders."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    keep = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * np.sqrt(keep), len(x))


def struck(modes, s, attack=0.0008):
    """Something small and hard that was hit: [frequency, dies away in, how much]."""
    t = span(s)
    return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, d, a in modes) * np.minimum(t / attack, 1)


def puff(s, lo, hi, d):
    t = span(s)
    x = band(rng.standard_normal(len(t)), lo, hi)
    return x / np.abs(x).max() * np.exp(-t / d)


def bar(f, s=0.9, d=0.30):
    """A wooden bar with a tube under it: a marimba, more or less."""
    return struck([(f, d, 1.0), (f * 3.93, d * 0.22, 0.30), (f * 9.5, d * 0.06, 0.12)], s, 0.0015) + 0.05 * puff(s, 800, 4000, 0.006)


def bell(f, s=1.4, d=0.55):
    return struck([(f, d, 1.0), (f * 2.0, d * 0.6, 0.35), (f * 3.01, d * 0.35, 0.18), (f * 5.4, d * 0.15, 0.08)], s, 0.002)


def horn(f, s, hold):
    """Brass, softly: the brighter the louder it is."""
    t = span(s)
    env = np.minimum(t / 0.045, 1) ** 1.5 * np.where(t < hold, 1.0, np.exp(-(t - hold) / 0.16))
    env *= 1 - 0.18 * np.minimum(t / 0.4, 1)
    wob = 1 + 0.0035 * np.sin(2 * np.pi * 5.1 * t) * np.minimum(t / 0.5, 1)
    ph = 2 * np.pi * np.cumsum(f * wob) / RATE
    out = np.zeros(len(t))
    for k in range(1, 15):
        if f * k < 9000:
            out += np.sin(k * ph) * env ** (1 + 0.32 * k) / k ** 1.15
    return out


def room(x, s=1.1, wet=0.22):
    t = span(s)
    tail = band(rng.standard_normal(len(t)), 250, 5200) * np.exp(-t / (s * 0.26)) * np.minimum(t / 0.012, 1)
    n = len(x) + len(tail)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(tail / np.sqrt((tail ** 2).sum()), n), n)
    return np.concatenate([x, np.zeros(len(tail))]) + wet * y


def save(name, x, peak):
    x = np.asarray(x) - np.mean(x)
    loud = np.abs(x) > np.abs(x).max() * 0.0015
    x = x[:len(x) - int(np.argmax(loud[::-1]))]
    n = min(len(x), int(0.012 * RATE))
    x[-n:] *= np.linspace(1, 0, n)
    x[:24] *= np.linspace(0, 1, 24)
    x = np.round(x / np.abs(x).max() * peak * 32767).astype('<i2')
    with wave.open(os.path.join(OUT, 'ui-%s.wav' % name), 'wb') as w:
        w.setparams((1, 2, RATE, len(x), 'NONE', ''))
        w.writeframes(x.tobytes())
    print('ui-%s  %.2f s  peak %.2f' % (name, len(x) / RATE, peak))


def clip(name):
    with wave.open(os.path.join(OUT, name + '.wav')) as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2
        x = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768.0
        return np.interp(np.arange(0, len(x), w.getframerate() / RATE), np.arange(len(x)), x)


C, D, E, F, G, A, B = (261.63 * 2 ** (k / 12) for k in (0, 2, 4, 5, 7, 9, 11))

# --- buttons: short, dry, wooden
save('over', struck([(1900, 0.007, 1), (3400, 0.004, 0.4)], 0.05), 0.045)
save('tap', struck([(430, 0.026, 1), (1240, 0.013, 0.6), (2900, 0.005, 0.35)], 0.16) + 0.25 * puff(0.16, 1500, 6000, 0.004), 0.22)
save('step', struck([(690, 0.016, 1), (1830, 0.008, 0.5), (3900, 0.004, 0.25)], 0.10) + 0.2 * puff(0.10, 2500, 8000, 0.003), 0.16)
x = np.zeros(int(0.22 * RATE))
add(x, struck([(560, 0.018, 1), (1500, 0.009, 0.5)], 0.12), 0.0, 0.7)
add(x, struck([(370, 0.030, 1), (1080, 0.012, 0.5)], 0.16), 0.055)
save('back', x, 0.20)
x = np.zeros(int(0.24 * RATE))
for at in (0.0, 0.095):
    add(x, struck([(165, 0.030, 1), (410, 0.014, 0.6)], 0.14) + 0.15 * puff(0.14, 300, 1500, 0.008), at)
save('no', x, 0.30)
t = span(0.34)                                        # in we go: a tap, air, two notes up
rush = band(rng.standard_normal(len(t)), 700, 5200)
rush = rush / np.abs(rush).max() * np.sin(np.pi * np.minimum(t / 0.30, 1)) ** 2
x = np.zeros(int(0.9 * RATE))
add(x, struck([(430, 0.030, 1), (1240, 0.015, 0.6)], 0.16), 0.0, 0.8)
add(x, rush, 0.0, 0.28)
add(x, bar(G * 2, 0.7, 0.16), 0.03, 0.55)
add(x, bar(D * 4, 0.7, 0.20), 0.12, 0.6)
save('go', room(x, 0.6, 0.15), 0.32)

# --- at the table
x = np.zeros(int(0.62 * RATE))                        # chalk: three turns of the cube, grains and all
for at, long, g in ((0.0, 0.15, 0.8), (0.19, 0.13, 1.0), (0.37, 0.19, 0.75)):
    u = span(long)
    grain = np.repeat(rng.uniform(0.35, 1.0, len(u) // 170 + 1), 170)[:len(u)]
    grain = np.convolve(grain, np.ones(90) / 90, 'same')
    s_ = band(rng.standard_normal(len(u)), 1900, 6200)
    add(x, s_ / np.abs(s_).max() * grain * np.sin(np.pi * u / long) ** 0.7, at, g)
save('chalk', x, 0.10)
save('set', struck([(118, 0.024, 1), (240, 0.013, 0.5)], 0.14, 0.002) + 0.22 * puff(0.14, 300, 1800, 0.012), 0.26)
x = np.zeros(int(1.15 * RATE))                        # the rack: pushed together, settled, let go
for k in range(17):
    at = 0.42 * (k / 16) ** 0.8 + rng.uniform(0, 0.03)
    c = clip('click-%02d' % rng.integers(0, 12))
    add(x, c / np.abs(c).max(), at, rng.uniform(0.25, 0.8) * (1 - 0.35 * at))
c = clip('click-13')
add(x, c / np.abs(c).max(), 0.60, 1.0)
u = span(0.50)
s_ = band(rng.standard_normal(len(u)), 180, 1300)
add(x, s_ / np.abs(s_).max() * np.sin(np.pi * u / 0.50), 0.02, 0.22)
save('rack', room(x, 0.7, 0.12), 0.22)
save('tick', struck([(980, 0.020, 1), (2350, 0.009, 0.5)], 0.12), 0.24)

# --- how it went
x = np.zeros(int(1.1 * RATE))
add(x, bar(E, 0.9, 0.16), 0.0)
add(x, bar(E * 2 ** (-4 / 12), 0.9, 0.24), 0.15)
save('foul', room(x, 0.7, 0.16), 0.34)
x = np.zeros(int(1.4 * RATE))
add(x, bell(A * 2, 1.2, 0.30), 0.0, 0.7)
add(x, bell(E * 4, 1.2, 0.38), 0.10)
save('good', room(x, 0.8, 0.2), 0.24)
x = np.zeros(int(1.8 * RATE))
for k, f in enumerate((C * 2, E * 2, G * 2, C * 4)):
    add(x, bar(f, 1.2, 0.30) + 0.25 * bell(f, 1.2, 0.35), 0.105 * k, 0.8 + 0.07 * k)
save('win', room(x, 0.9, 0.22), 0.36)
x = np.zeros(int(2.0 * RATE))
for k, f in enumerate((E * 2, C * 2, A)):
    add(x, bar(f, 1.3, 0.34), 0.20 * k, 0.9)
save('lose', room(x, 0.9, 0.24), 0.30)
x = np.zeros(int(3.0 * RATE))
for k, f in enumerate((G, C * 2, E * 2, G * 2)):
    add(x, bar(f, 1.2, 0.30) + 0.3 * bell(f, 1.2, 0.4), 0.12 * k, 0.8)
for f, g in ((C, 0.7), (G, 0.6), (C * 2, 0.8), (E * 2, 0.7), (G * 2, 0.6), (C * 4, 0.8)):
    add(x, bar(f, 2.2, 0.55) + 0.35 * bell(f, 2.2, 0.8), 0.56, g)
save('match', room(x, 1.2, 0.25), 0.42)
x = np.zeros(int(4.6 * RATE))                         # a cup: horns, a chord, bells over it
for at, long, notes in ((0.0, 0.13, (G, E)), (0.17, 0.13, (G, E)), (0.34, 0.13, (G, E)), (0.51, 0.36, (C * 2, G, E)), (0.93, 0.17, (A, F)), (1.13, 0.17, (B, G)),
        (1.35, 1.75, (C, G, C * 2, E * 2, G * 2))):
    for f in notes:
        add(x, horn(f, long + 0.7, long), at, 0.8 / len(notes) ** 0.5)
for k, f in enumerate((C * 4, E * 4, G * 4, C * 8)):
    add(x, bell(f, 1.9, 0.6), 1.42 + 0.11 * k, 0.16)
save('cup', room(x, 1.5, 0.28), 0.46)
