# Copyright (c) 2026 Bida Sim fork authors.
#
# small_speakers.py — the deep sounds of the table once more, for the speakers of a phone or a tablet:
#   python game/tools/small_speakers.py      assets/sfx/*.wav -> assets/sfx/small/*.wav
# Such a speaker gives next to nothing below about 300 Hz, and there a cushion, a landing ball and the
# rolling have nearly all they have. What is too deep for it is given overtones it can play: from those
# the ear makes up the deep note itself. The sounds stay the same recordings; nothing else is added.
import glob, os, sys, wave
import numpy as np

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sfx")
DEEP = 240.0                       # below it is not heard there [Hz]
# how much of the overtones, and how loud all of it then is
KINDS = {"cushion": (2.2, 0.9), "thud": (2.4, 0.9), "cue": (1.2, 1.0), "pocket": (1.4, 1.0)}


def read(path):
    w = wave.open(path)
    x = np.frombuffer(w.readframes(w.getnframes()), np.int16).reshape(-1, w.getnchannels()).mean(1) / 32768.0
    return x, w.getframerate()


def write(path, x, rate):
    w = wave.open(path, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(rate)
    w.writeframes((np.clip(x, -1, 1) * 32767).round().astype(np.int16).tobytes())
    w.close()


def band(x, rate, lo, hi, steep=4):
    """What lies between two pitches; round and round, so a loop stays one."""
    f = np.fft.rfftfreq(len(x), 1.0 / rate)
    g = 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * steep))
    if lo > 0.0:
        g *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-6)) ** (2 * steep))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def overtones(x, rate):
    """The second to fourth of what is deep, each moment as loud as that is."""
    pad = np.concatenate([x, np.zeros(rate // 10)])
    low = band(pad, rate, 0.0, DEEP)
    f = np.fft.fft(low)                       # its envelope
    n = len(f)
    h = np.zeros(n)
    h[0] = 1.0
    h[1:(n + 1) // 2] = 2.0
    if n % 2 == 0:
        h[n // 2] = 1.0
    env = np.abs(np.fft.ifft(f * h)) + 1e-6
    u = np.clip(low / env, -1, 1)
    made = env * (0.9 * (2 * u**2 - 1) + 0.8 * (4 * u**3 - 3 * u) + 0.5 * (8 * u**4 - 8 * u**2 + 1))
    return band(made, rate, 220.0, 1000.0)[:len(x)]


def murmur(x, rate, top=430.0):
    """The rolling: only its lowest part that such a speaker still gives. Anything brighter is noise
    there, and sounds like something frying. Its sudden peaks are rounded off for the same reason."""
    y = band(x, rate, 170.0, top, 5)
    y = np.tanh(y / (2.0 * y.std()))
    y = band(y, rate, 170.0, top, 5)
    return y * 0.5 / np.abs(y).max()


def main():
    more = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
    to = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "small")
    os.makedirs(to, exist_ok=True)
    for path in sorted(glob.glob(os.path.join(HERE, "*.wav"))):
        name = os.path.basename(path)
        kind = name[:-4].split("-")[0]
        x, rate = read(path)
        if kind in KINDS:
            much, loud = KINDS[kind]
            y = band(x, rate, 90.0, 20000.0, 2) * 0.8 + overtones(x, rate) * much * more
            end = np.minimum(1.0, (len(y) - np.arange(len(y))) / (0.005 * rate))
            y = y * end / np.abs(y).max() * np.abs(x).max() * loud
        elif kind == "roll":                  # the cloth under the ball, from where the speaker begins
            y = murmur(x, rate)
        else:
            continue
        write(os.path.join(to, name), y, rate)


if __name__ == "__main__":
    main()
