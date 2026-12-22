"""Synthesizes the stand-in music into assets/audio/music/<theme>_0.ogg (numpy + ffmpeg): seamless loops, one per theme.
python tools/make_music.py [themes]     Recorded tracks <theme>_1.mp3, _2.mp3 replace them: delete the _0 files then."""
import os, subprocess, sys
import numpy as np
from make_sfx import R, band, rng
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "music")
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)


class Song:
    def __init__(s, bpm, beats):
        s.b = 60.0 / bpm; s.n = int(beats * s.b * R); s.dry = np.zeros((s.n, 2)); s.wet = np.zeros((s.n, 2))

    def add(s, x, beat, vol=1.0, pan=0.0, wet=0.4):
        """What runs over the end goes on at the start, so that the loop has no seam."""
        i = (int(beat * s.b * R) + np.arange(len(x))) % s.n
        for c, g in enumerate((np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))):
            np.add.at(s.dry[:, c], i, x * vol * g); np.add.at(s.wet[:, c], i, x * vol * g * wet)

    def save(s, name, size=2.6, bright=4200):
        out = s.dry.copy(); m = int(size * R)
        for c in (0, 1):
            ir = np.zeros(s.n); t = np.arange(m) / R
            ir[:m] = band(rng.standard_normal(m) * np.exp(-t / (size * 0.27)) * np.minimum(t / 0.012, 1), 160, bright)
            ir /= np.sqrt((ir ** 2).sum())
            out[:, c] += np.fft.irfft(np.fft.rfft(s.wet[:, c]) * np.fft.rfft(ir), s.n)
        out = np.tanh(out / np.sqrt((out ** 2).mean()) * 0.16 * 1.3) / 1.3
        out *= min(1.0, 0.89 / np.abs(out).max())
        os.makedirs(OUT, exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(R), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                        os.path.join(OUT, name + "_0.ogg")], input=out.astype(np.float32).tobytes(), check=True)
        print(name, round(s.n / R, 1), "s, peak", round(float(np.abs(out).max()), 2))


def strings(m, sec, soft=1.0, attack=0.5, release=0.8):
    """Five detuned players, vibrato that comes in late, the high harmonics are soft."""
    n = int((sec + release) * R); t = np.arange(n) / R; f = hz(m); x = np.zeros(n)
    for k in range(5):
        vib = 0.0035 * np.minimum(t / 1.2, 1) * np.sin(2 * np.pi * rng.uniform(4.6, 5.8) * t + rng.uniform(0, 6.3))
        ph = 2 * np.pi * np.cumsum(f * 2 ** (rng.normal(0, 5) / 1200) * (1 + vib)) / R + rng.uniform(0, 6.3)
        for h in range(1, 15):
            if f * h > 9000: break
            x += np.sin(ph * h) / h ** (1.0 + 0.35 * soft) / (1 + (f * h / (2400 / soft)) ** 2)
    return x / 5 * np.minimum(t / attack, 1) ** 1.5 * np.clip((sec + release - t) / release, 0, 1) ** 1.5


def harp(m, d=1.3, bright=1.0):
    n = int(d * 3 * R); t = np.arange(n) / R; f = hz(m)
    x = sum(np.sin(2 * np.pi * f * h * np.sqrt(1 + 0.0003 * h * h) * t) * abs(np.sin(h * 0.9)) / h ** (1.6 / bright) * np.exp(-t * (0.8 + 0.55 * h) / d) for h in range(1, 13) if f * h < 11000)
    return x * np.minimum(t / 0.003, 1)


def box(m, d=1.6):
    """A music box: a few inharmonic partials."""
    n = int(d * 2.2 * R); t = np.arange(n) / R; f = hz(m)
    return sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / (d * q)) for r, a, q in ((1, 1, .6), (2.0, .25, .35), (5.4, .16, .1), (8.9, .06, .04)) if f * r < 14000) * np.minimum(t / 0.002, 1)


def pluck(m, d=0.35):
    return harp(m, d, 0.8)[:int(d * 2.5 * R)]


def drum(f=58, d=0.45, hit=0.35):
    n = int(d * 4 * R); t = np.arange(n) / R
    return np.sin(2 * np.pi * np.cumsum(f * (1 + 0.9 * np.exp(-t / 0.03))) / R) * np.exp(-t / d) + hit * band(rng.standard_normal(n), 120, 1800) * np.exp(-t / 0.05)


def choir(m, sec):
    n = int((sec + 1.2) * R); t = np.arange(n) / R; f = hz(m); x = np.zeros(n)
    for k in range(4):
        ph = 2 * np.pi * np.cumsum(f * 2 ** (rng.normal(0, 7) / 1200) * (1 + 0.005 * np.sin(2 * np.pi * rng.uniform(4.8, 5.9) * t + k))) / R + k
        for h in range(1, 16):
            q = f * h
            if q > 5000: break
            x += np.sin(ph * h) / h * (0.12 + np.exp(-((q - 620) / 190) ** 2) + 0.7 * np.exp(-((q - 1080) / 210) ** 2) + 0.2 * np.exp(-((q - 2700) / 400) ** 2))
    return x / 4 * np.minimum(t / 0.9, 1) ** 1.3 * np.clip((sec + 1.2 - t) / 1.2, 0, 1) ** 1.3


def melody(s, notes, play, start, vol, **k):
    at = start
    for m, b in notes:
        if m: s.add(play(m, b * s.b), at + (rng.normal(0, 0.012) if at > 0 else 0), vol * rng.uniform(0.88, 1.0), **k)
        at += b


def menu():
    s = Song(66, 64)
    prog = [(50, 57, 62, 65), (46, 58, 62, 65), (43, 55, 58, 62), (45, 57, 61, 64), (50, 57, 62, 65), (41, 57, 60, 65), (43, 58, 62, 67), (45, 57, 61, 64)] * 2
    for i, c in enumerate(prog):
        for m in c: s.add(strings(m, 4 * s.b, 1.4, 1.1, 1.6), i * 4, 0.16 if m > 50 else 0.26, (m - 58) / 30, 0.7)
        for j, k in enumerate((0, 1, 2, 3, 2, 1, 3, 2)): s.add(harp(c[k] + 12), i * 4 + j / 2, 0.20 if j else 0.28, -0.35 + 0.1 * k, 0.6)
        if i >= 8:
            for m in c[2:]: s.add(choir(m + 12 if m < 64 else m, 4 * s.b), i * 4, 0.12, 0.3, 0.9)
    a = [(77, 1.5), (76, .5), (74, 2), (0, 1), (74, .5), (76, .5), (77, 1), (70, 1), (74, 2.5), (72, .5), (70, 1), (69, 3), (0, 1),
         (81, 1.5), (79, .5), (77, 2), (76, 1), (77, .5), (79, .5), (72, 2), (70, 1.5), (72, .5), (74, 1), (79, 1), (73, 3), (0, 1)]
    melody(s, a, lambda m, d: box(m + 12), 0, 0.24, pan=0.25, wet=0.9)
    melody(s, a, lambda m, d: strings(m, d, 0.9, 0.25, 0.5), 32, 0.20, pan=-0.15, wet=0.8)
    s.save("menu", 3.2)


def castle():
    s = Song(96, 96)          # a slow waltz of an empty house
    prog = [(38, 62, 65, 69), (43, 62, 67, 70), (36, 64, 67, 70), (41, 60, 65, 69), (46, 62, 65, 70), (40, 62, 67, 70), (45, 61, 64, 69), (45, 61, 64, 67),
            (38, 62, 65, 69), (43, 62, 67, 70), (48, 64, 67, 72), (41, 65, 69, 72), (46, 65, 70, 74), (43, 62, 67, 70), (45, 61, 64, 69), (38, 62, 65, 69)] * 2
    for i, c in enumerate(prog):
        s.add(pluck(c[0], 0.6), i * 3, 0.42, 0.0, 0.5); s.add(strings(c[0], 2.6 * s.b, 1.6, 0.4, 0.8), i * 3, 0.13, 0.0, 0.6)
        for b in (1, 2):
            for m in c[1:]: s.add(pluck(m), i * 3 + b + rng.normal(0, 0.012), 0.12, (m - 66) / 14, 0.6)
        if i >= 16:
            for m in c[1:]: s.add(strings(m, 3 * s.b, 1.7, 0.8, 1.0), i * 3, 0.09, (66 - m) / 14, 0.8)
    a = [(74, 2), (77, 1), (79, 2), (77, .5), (76, .5), (76, 1), (72, 2), (69, 3), (70, 2), (74, 1), (79, 1), (77, 1), (74, 1), (76, 2), (73, 1), (69, 3),
         (74, 2), (77, 1), (82, 2), (81, .5), (79, .5), (79, 1), (76, 2), (77, 3), (77, 1), (74, 1), (70, 1), (74, 2), (70, 1), (73, 1), (76, 1), (73, 1), (74, 3)]
    melody(s, a, lambda m, d: box(m, 1.2), 0, 0.30, pan=0.3, wet=0.8)
    melody(s, a, lambda m, d: harp(m, 1.0, 1.25), 48, 0.26, pan=-0.3, wet=0.7)
    s.save("castle", 2.4)


def forest():
    s = Song(50, 72)          # hardly a tune: a low fifth, a far voice, single drops
    for i, c in enumerate([(38, 45, 53), (38, 46, 53), (38, 45, 51), (36, 43, 51), (38, 45, 53), (34, 46, 50), (39, 46, 55), (38, 45, 50), (38, 45, 50)]):
        for m in c: s.add(strings(m, 8 * s.b, 2.0, 3.0, 4.0), i * 8, 0.30, (m - 45) / 12, 0.7)
    for at, m, d in ((6, 69, 5), (15, 70, 4), (22, 65, 6), (34, 74, 5), (41, 70, 3), (45, 69, 4), (54, 67, 5), (62, 62, 6)):
        s.add(choir(m, d * s.b), at, 0.20, rng.uniform(-0.6, 0.6), 1.2)
    for at in np.arange(1, 71, 2.5):
        if rng.random() < 0.75: s.add(box(int(rng.choice([74, 77, 81, 82, 86, 75, 69])), 2.0), at + rng.uniform(0, 1), rng.uniform(0.05, 0.13), rng.uniform(-0.8, 0.8), 1.3)
    for at in (0, 16, 32, 48, 64): s.add(drum(42, 0.9, 0.1), at, 0.5, 0, 0.9); s.add(drum(42, 0.9, 0.1), at + 0.75, 0.3, 0, 0.9)
    s.save("forest", 4.0, 3000)


def fight():
    s = Song(132, 128)
    roots = [38, 38, 34, 36, 38, 38, 39, 33] * 4
    for i, r in enumerate(roots):
        hot = i >= 16
        for j in range(16 if hot else 8):
            st = j / (4 if hot else 2); u = [0, 0, 12, 0, 15, 0, 12, 13][j % 8] if r in (38, 39) else [0, 0, 12, 0, 16, 0, 12, 7][j % 8]
            s.add(strings(r + 12 + u, 0.10, 0.6, 0.012, 0.09), i * 4 + st, 0.42 if j % 4 == 0 else 0.27, -0.3, 0.35)
        s.add(strings(r, 3.6 * s.b, 0.9, 0.06, 0.3), i * 4, 0.42, 0.1, 0.4)
        for at, v in ((0, 1.0), (1.5, .6), (2, .8), (3.5, .55)) + (((0.75, .4), (2.75, .45), (3.25, .4)) if hot else ()):
            s.add(drum(60 if at < 1 else 72, 0.28, 0.5), i * 4 + at, 0.62 * v, 0, 0.45)
        for q in range(8): s.add(band(rng.standard_normal(int(0.06 * R)), 4500, 12000) * np.exp(-np.arange(int(0.06 * R)) / R / 0.014), i * 4 + q / 2, 0.10 if q % 2 else 0.05, 0.4, 0.2)
    a = [(62, 3), (65, 1), (64, 2), (62, 2), (58, 4), (60, 3), (64, 1), (65, 3), (69, 1), (70, 2), (69, 2), (67, 2), (63, 2), (61, 4)]
    for k, up in ((0, 0), (32, 12), (64, 12), (96, 12)):
        melody(s, a, lambda m, d: strings(m + up, d * 0.92, 0.7, 0.07, 0.2), k, 0.34, pan=0.2, wet=0.6)
        if k >= 64: melody(s, a, lambda m, d: choir(m + 12 if m < 64 else m, d), k, 0.22, pan=-0.2, wet=0.9)
    s.save("fight", 1.8, 5000)


def dawn():
    s = Song(72, 64)
    prog = [(50, 57, 62, 66), (47, 59, 62, 66), (43, 59, 62, 67), (45, 57, 61, 64), (42, 57, 62, 66), (43, 59, 62, 67), (45, 57, 61, 67), (50, 57, 62, 66)] * 2
    for i, c in enumerate(prog):
        for m in c: s.add(strings(m, 4 * s.b, 1.2, 0.9, 1.4), i * 4, 0.18, (m - 58) / 25, 0.7)
        for j, k in enumerate((0, 1, 2, 3, 1, 2, 3, 2)): s.add(harp(c[k] + 12), i * 4 + j / 2, 0.24, -0.35 + 0.1 * k, 0.6)
    a = [(78, 2), (76, 1), (74, 1), (73, 1), (74, 1), (78, 2), (79, 2), (78, 1), (74, 1), (76, 4), (81, 2), (78, 1), (76, 1), (74, 1), (76, 1), (79, 2), (78, 1.5), (76, .5), (73, 2), (74, 4)]
    melody(s, a, lambda m, d: harp(m + 12, 1.2, 1.2), 0, 0.24, pan=0.25, wet=0.8)
    melody(s, a, lambda m, d: strings(m, d, 0.8, 0.2, 0.5), 32, 0.26, pan=-0.1, wet=0.7)
    s.save("dawn", 2.8)


if __name__ == "__main__":
    for f in (menu, castle, forest, fight, dawn):
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]: f()
