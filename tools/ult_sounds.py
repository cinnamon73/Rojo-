"""The sound of each class's F, all in one file so that there is one thing to upload.

    python tools/ult_sounds.py OUT.ogg [FOLDER]      (needs numpy and ffmpeg)

Each has a slot of SLOT seconds, in the order of ORDER; UltConfig.Sounds says which slot is
whose. Put the id in AssetConfig.Sounds.Ult. FOLDER gets each one by itself, to listen to.
"""
import os, subprocess, sys, tempfile, wave
import numpy as np

RATE, SLOT, LONG = 44100, 3.0, 2.7
ORDER = ["Sheriff", "Gunner", "Warlock", "BloodKnight", "Jester", "Zealot", "Crash"]
N = int(LONG * RATE)
T = np.arange(N) / RATE
TAU = 2 * np.pi
rng = np.random.default_rng(11)


def shaped(x, curve):  # through any filter: `curve` is loudness by frequency
    return np.fft.irfft(np.fft.rfft(x) * curve(np.fft.rfftfreq(len(x), 1 / RATE)), len(x))


def band(x, low, high):
    return shaped(x, lambda f: 1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4))


def vowel(x, *peaks):  # a throat
    return shaped(x, lambda f: sum(g * np.exp(-(((f - p) / w) ** 2)) for p, w, g in peaks) + 0.01)


def unit(x):
    return x / max(np.abs(x).max(), 1e-9)


def noise(n=N):
    return rng.normal(size=n)


def tone(hz):  # the running phase of a pitch that may move
    return TAU * np.cumsum(np.broadcast_to(hz, N)) / RATE


def saw(hz):
    return ((tone(hz) / TAU) % 1) * 2 - 1


def since(at):
    return np.maximum(T - at, 0), (T >= at).astype(float)


def boom(at, deep=34, drop=46, fall=1.9, drive=3.2, crack=0.6):
    s, on = since(at)
    low = np.tanh(np.sin(TAU * np.cumsum((deep + drop * np.exp(-s * 4) + 190 * np.exp(-s * 45)) * on) / RATE) * drive * np.exp(-s * fall)) * on
    return low + unit(band(noise(), 300, 6000)) * np.exp(-s * 34) * on * crack * 2


def ping(at, hz, fall, loud=1.0):
    s, on = since(at)
    return np.sin(TAU * hz * s) * np.exp(-s * fall) * on * loud


def bell(at, hz, fall=5.0, loud=1.0):  # the uneven overtones of struck metal
    return sum(ping(at, hz * r, fall * (1 + r * 0.35), loud * g) for r, g in ((1, 1), (2.76, 0.55), (5.4, 0.3), (8.93, 0.16)))


def click(at, low, high, fall, loud=1.0):
    s, on = since(at)
    return unit(band(noise(), low, high)) * np.exp(-s * fall) * on * loud


class Mix:
    def __init__(self):
        self.left, self.right = np.zeros(N), np.zeros(N)

    def add(self, x, loud=1.0, side=0.0):
        self.left += x * loud * min(1 - side, 1)
        self.right += x * loud * min(1 + side, 1)
        return self

    def done(self, room=0.2, fall=4.5, drive=1.2):
        m, size = int(1.4 * RATE), 1 << 18
        out = []
        for x in (self.left, self.right):
            tail = band(rng.normal(size=m), 90, 3800) * np.exp(-np.arange(m) / RATE * fall)
            wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(tail, size), size)[:N]
            out.append(np.tanh((x / max(np.abs(x).max(), 1e-9) + unit(wet) * room) * drive))
        both = np.stack(out, 1) * np.minimum((LONG - T) / 0.5, 1)[:, None]
        return both * 0.84 / np.abs(both).max()


def sheriff():  # cocked, slowly; one huge shot; the bullet whining away; a chapel bell
    m = Mix()
    for i, at in enumerate((0.0, 0.1, 0.2)):
        m.add(click(at, 1500, 7000, 120, 0.5) + bell(at, 1900 + i * 260, 60, 0.16), side=(i - 1) * 0.5)
        m.add(click(at + 0.03, 500, 2500, 160, 0.3))
    shot = 0.3
    m.add(boom(shot, 40, 60, 3.2, 3.5, 1.1)).add(click(shot, 300, 5000, 9, 1.1))
    s, on = since(shot + 0.06)
    whine = np.sin(tone((900 + 2300 * np.exp(-s * 2.4)) * (1 + 0.02 * np.sin(TAU * 23 * s)))) * np.exp(-s * 3.4) * np.minimum(s / 0.02, 1) * on
    m.add(whine, 0.34, -0.7)
    return m.add(bell(shot + 0.02, 196, 1.3, 0.42)).done(0.35, 3)


def gunner():  # barrels winding up, a burst that shakes, and the brass landing
    m = Mix()
    up = np.clip(T / 0.38, 0, 1) ** 1.6
    motor = np.tanh(saw(28 + 120 * up) * 2) * 0.5 + np.sin(tone(300 + 900 * up)) * 0.3
    m.add(band(motor, 60, 2600) * np.minimum(T / 0.04, 1) * np.where(T < 0.38, 0.6 + 0.4 * up, np.exp(-(T - 0.38) * 2.2)), 0.85)
    for i in range(9):
        at = 0.38 + i * 0.075
        m.add(boom(at, 46, 50, 13, 3, 1.3), 0.9 - 0.03 * i).add(click(at, 800, 5000, 50, 0.4), side=0.3 if i % 2 else -0.3)
    for _ in range(16):
        m.add(bell(0.75 + rng.random() * 1.1, 2400 + rng.random() * 2600, 16, 0.09), side=rng.random() * 1.6 - 0.8)
    return m.done(0.16, 6, 1.5)


def warlock():  # drawn in, then a choir that should not be singing, and whispers
    m = Mix()
    hush = unit(band(noise(), 300, 5000)) * np.where(T < 0.22, (T / 0.22) ** 3, 0)
    m.add(hush, 0.5).add(boom(0.22, 30, 30, 3.4, 2.4, 0.2), 0.5)
    s, on = since(0.18)
    swell = np.minimum(s / 0.1, 1) * np.exp(-s * 1.1) * on
    for i, steps in enumerate((0, 6, 7, 13, 18)):  # a tritone and a flat ninth: nothing sits right
        for off in (-0.13, 0.0, 0.11):
            hz = 110 * 2 ** ((steps + off) / 12) * (1 - 0.05 * np.exp(-s * 5)) * (1 + 0.008 * np.sin(TAU * (4.6 + i * 0.4) * T + i))
            m.add(unit(vowel(saw(hz), (430, 130, 1), (850, 150, 0.6), (2500, 300, 0.15))) * swell, 0.27, side=off * 6)
    for i in range(7):
        a = 0.35 + i * 0.19
        q, go = since(a)
        m.add(unit(band(noise(), 2200, 6500)) * np.sin(np.clip(q / 0.15, 0, 1) * np.pi) * go, 0.16, 0.9 if i % 2 else -0.9)
    return m.add(bell(0.22, 73, 1.1, 0.35)).done(0.45, 2.4)


def blood_knight():  # a heart, far too loud; wings; screeches; something growling
    m = Mix()
    for at, loud in ((0.0, 1.0), (0.17, 0.75), (0.72, 1.0), (0.89, 0.75), (1.44, 0.8), (1.6, 0.55)):
        s, on = since(at)
        m.add(np.tanh(np.sin(TAU * np.cumsum((42 + 55 * np.exp(-s * 30)) * on) / RATE) * 3 * np.exp(-s * 11)) * on, loud * 0.65)
    s, on = since(0.05)
    growl = saw(52 * (1 + 0.05 * np.sin(TAU * 31 * T)) * (1 - 0.15 * np.minimum(s, 1))) * (0.6 + 0.4 * np.sin(TAU * 27 * T))
    m.add(unit(vowel(np.tanh(growl * 3), (260, 110, 1), (620, 140, 0.7), (1500, 300, 0.2))) * np.minimum(s / 0.15, 1) * np.exp(-s * 1.5) * on, 0.8)
    for side in (-0.9, 0.9):
        beat = np.maximum(np.sin(TAU * (15 + side * 2) * T + side), 0) ** 3
        m.add(unit(band(noise(), 250, 2200)) * beat * np.minimum(T / 0.05, 1) * np.exp(-T * 1.5), 0.9, side)
    for _ in range(9):
        q, go = since(0.08 + rng.random() * 0.9)
        m.add(np.sin(tone(3000 + 2600 * np.exp(-q * 22) + 300 * np.sin(TAU * 60 * q))) * np.exp(-q * 20) * go, 0.17, rng.random() * 1.8 - 0.9)
    return m.done(0.25, 4, 1.4)


def jester():  # cards riffled, a broken music box running down, and the laugh
    m = Mix()
    at = 0.0
    for i in range(26):
        m.add(click(at, 1800, 8000, 190, 0.55) + click(at, 300, 1400, 140, 0.25), side=i / 13 - 1)
        at += 0.021 - i * 0.00045
    m.add(boom(0.3, 38, 50, 4.5, 2.6, 0.5), 0.5)
    for i, steps in enumerate((12, 11, 6, 8, 2, 1, -5)):
        m.add(bell(0.3 + i * 0.1 + i * i * 0.008, 784 * 2 ** (steps / 12) * (1 + 0.012 * (-1) ** i), 7, 0.3), side=(-1) ** i * 0.5)
    for i in range(7):  # ha, falling and slowing
        q, go = since(0.55 + i * 0.16 + i * i * 0.011)
        hz = (255 - i * 17) * (1 + 0.35 * np.exp(-q * 16) - 0.25 * np.minimum(q / 0.15, 1))
        puff = np.minimum(q / 0.018, 1) * np.exp(-np.maximum(q - 0.05, 0) * 20) * go
        voice = unit(vowel(saw(hz) + 0.25 * noise(), (760, 130, 1), (1250, 150, 0.7), (2700, 300, 0.35)))
        low = unit(vowel(saw(hz * 0.5), (560, 130, 1), (980, 150, 0.6)))  # and a bigger one behind it
        m.add(voice * puff, 0.95 - i * 0.05, 0.25).add(low * puff, 0.7, -0.25)
    return m.done(0.28, 3.6)


def zealot():  # a furnace door opens, and the sun's own chord rises out of it
    m = Mix()
    rise = np.clip(T / 0.45, 0, 1)
    low, high = band(noise(), 60, 500), band(noise(), 400, 5000)
    fire = np.where(T < 0.45, rise**2, np.exp(-(T - 0.45) * 2))
    m.add(unit(low), 0).add(unit(low) * fire, 0.9).add(unit(high) * fire * (0.6 + 0.4 * rise), 0.5)
    swell = np.where(T < 0.45, rise**1.5, np.exp(-(T - 0.45) * 1.5))
    for i, r in enumerate((1, 1.5, 2, 3, 4, 5)):
        for off in (0.997, 1.004):
            m.add(unit(band(saw(73.4 * r * off * (0.5 + 0.5 * rise**0.6)), 60, 500 + 2600 * 0.7)) * swell, 0.2 / (1 + i * 0.3), 0.5 if off > 1 else -0.5)
    m.add(boom(0.0, 40, 60, 5, 2.5, 0.4), 0.8)
    return m.add(bell(0.45, 147, 1.4, 0.35)).done(0.35, 3, 1.4)


def crash():  # the ground: the biggest of them, with rock and embers coming down after
    m = Mix().add(boom(0.0, 28, 52, 1.35, 4, 1.2), 1.2)
    m.add(unit(band(noise(), 40, 420)) * np.exp(-T * 2), 1).add(unit(band(noise(), 300, 3500)) * np.exp(-T * 5), 0.5)
    for _ in range(45):
        at = 0.15 + rng.random() ** 1.5 * 1.8
        m.add(click(at, 150 + rng.random() * 400, 1200 + rng.random() * 2500, 40 + rng.random() * 60, 0.35 * (1 - at / 2.6)), side=rng.random() * 1.8 - 0.9)
    return m.add(bell(0.0, 61, 1.2, 0.35)).done(0.35, 2.6, 1.7)


MAKE = dict(Sheriff=sheriff, Gunner=gunner, Warlock=warlock, BloodKnight=blood_knight, Jester=jester, Zealot=zealot, Crash=crash)


def save(both, out):
    with tempfile.TemporaryDirectory() as folder:
        raw = os.path.join(folder, "x.wav")
        with wave.open(raw, "wb") as f:
            f.setnchannels(2), f.setsampwidth(2), f.setframerate(RATE)
            f.writeframes((np.clip(both, -1, 1) * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-c:a", "libvorbis", "-q:a", "6", out], check=True)


sheet = np.zeros((int(len(ORDER) * SLOT * RATE), 2))
for i, name in enumerate(ORDER):
    sound = MAKE[name]()
    at = int(i * SLOT * RATE)
    sheet[at : at + N] = sound
    f = np.abs(np.fft.rfft(sound.mean(1))) ** 2
    mid = f[int(250 * LONG) :].sum() / f.sum()
    print(f"{name:12} {i * SLOT:4.0f} s  loudness {np.sqrt((sound ** 2).mean()):.2f}  above the bass {mid:.0%}")
    if len(sys.argv) > 2:
        save(sound, os.path.join(sys.argv[2], name + ".ogg"))
save(sheet, sys.argv[1])
