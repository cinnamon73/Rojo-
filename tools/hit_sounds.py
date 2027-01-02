"""What hitting and killing an enemy sounds like, all in one file so that there is one
thing to upload.

    python tools/hit_sounds.py OUT.wav [FOLDER]      (needs numpy)

Each has a slot of SLOT seconds, in the order of ORDER; KillConfig.Sounds says which slot is
which. Put the id in AssetConfig.Sounds.Hits. FOLDER gets each one by itself, to listen to.

They are heard hundreds of times in a run: short, dry, and the hit much quieter than the kill.
"""
import os, sys, wave
import numpy as np

RATE, SLOT, LONG = 44100, 1.0, 0.8
ORDER = ["Hit", "Crit", "Kill", "Big"]
N = int(LONG * RATE)
T = np.arange(N) / RATE
TAU = 2 * np.pi
rng = np.random.default_rng(5)


def band(x, low, high):
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4), len(x))


def unit(x):
    return x / max(np.abs(x).max(), 1e-9)


def since(at):
    return np.maximum(T - at, 0), (T >= at).astype(float)


def grit(at, low, high, fall, loud):  # a burst of noise
    s, on = since(at)
    return unit(band(rng.normal(size=N), low, high)) * np.exp(-s * fall) * on * loud


def thump(at, deep, drop, fall, loud):  # a punch, falling in pitch
    s, on = since(at)
    return np.tanh(np.sin(TAU * np.cumsum((deep + drop * np.exp(-s * 38)) * on) / RATE) * 2.6 * np.exp(-s * fall)) * on * loud


def ring(at, hz, fall, loud):  # struck metal
    s, on = since(at)
    return sum(np.sin(TAU * hz * r * s) * g * np.exp(-s * fall * (1 + r * 0.4)) for r, g in ((1, 1), (2.76, 0.5), (5.4, 0.25))) * on * loud


def crunch(at, pieces, spread, loud):  # bone giving way: many small cracks, close together
    out = np.zeros(N)
    for i in range(pieces):
        low = 350 + rng.random() * 1100
        out += grit(at + spread * (i / pieces) ** 1.4, low, low * 4, 130 + rng.random() * 120, 1 - 0.6 * i / pieces)
    return unit(out) * loud


def hit():
    return grit(0, 1400, 6500, 210, 0.9) + thump(0, 210, 260, 75, 0.45)


def crit():
    return hit() + ring(0.004, 1850, 26, 0.5)


def kill():  # a punch, the crunch on top of it, and one dull clang to end on
    return thump(0, 62, 190, 17, 1) + crunch(0.004, 9, 0.085, 0.85) + grit(0, 900, 5000, 60, 0.5) + ring(0.03, 523, 15, 0.2)


def big():
    return thump(0, 40, 170, 7, 1.1) + crunch(0.004, 20, 0.24, 0.9) + grit(0, 250, 3200, 15, 0.5) + ring(0.04, 262, 6, 0.3)


def finish(x, loud):
    x = np.tanh(unit(x) * 1.5) * np.minimum((LONG - T) / 0.08, 1)
    return unit(x) * loud


LOUD = dict(Hit=0.4, Crit=0.55, Kill=0.88, Big=0.92)
MAKE = dict(Hit=hit, Crit=crit, Kill=kill, Big=big)


def save(x, out):
    with wave.open(out, "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


sheet = np.zeros(int(len(ORDER) * SLOT * RATE))
for i, name in enumerate(ORDER):
    sound = finish(MAKE[name](), LOUD[name])
    at = int(i * SLOT * RATE)
    sheet[at : at + N] = sound
    loud = np.abs(sound)
    print(f"{name:5} {i * SLOT:3.0f} s  peak {loud.max():.2f}  over in {np.nonzero(loud > 0.03)[0][-1] / RATE:.2f} s")
    if len(sys.argv) > 2:
        save(sound, os.path.join(sys.argv[2], name + ".wav"))
save(sheet, sys.argv[1])
