"""Synthesizes the sounds that need no recording into assets/audio/sfx/*.ogg (numpy + ffmpeg).
python tools/make_sfx.py [names]     Files from ElevenLabs and Kenney are not touched, see assets/audio/CREDITS.md."""
import subprocess, sys, os
import numpy as np
R = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx")
rng = np.random.default_rng(4)
T = lambda s: np.arange(int(s * R)) / R
noise = lambda s: rng.standard_normal(int(s * R))


def band(x, lo, hi, soft=0.3):
    """Band-pass by FFT with soft edges (works on loops without a click)."""
    f = np.fft.rfftfreq(len(x), 1 / R)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** (2 / soft)) / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def env(n, a=0.004, d=0.2, p=1.0):
    t = np.arange(n) / R
    return np.minimum(t / a, 1) * np.exp(-np.maximum(t - a, 0) / d) ** p


def sweep(f0, f1, s, curve=1.0):
    t = np.linspace(0, 1, int(s * R)) ** curve
    return np.sin(2 * np.pi * np.cumsum(f0 * (f1 / f0) ** t) / R)


def modes(freqs, decays, amps, s):
    t = T(s)
    return sum(a * np.sin(2 * np.pi * f * t + i) * np.exp(-t / d) for i, (f, d, a) in enumerate(zip(freqs, decays, amps)))


def chime(notes, s, gap=0.07, d=0.7):
    out = np.zeros(int(s * R))
    for i, f in enumerate(notes):
        x = modes([f, f * 2.01, f * 3.02, f * 5.4], [d, d * .6, d * .35, d * .12], [1, .4, .18, .12], s - i * gap)
        x *= np.minimum(np.arange(len(x)) / 200, 1)
        k = int(i * gap * R); out[k:k + len(x)] += x[:len(out) - k]
    return out


def fit(x, s):
    """Exactly s seconds: cut or padded with silence."""
    n = int(s * R)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n]


def room(x, s=0.5, wet=0.25, lo=200, hi=5000):
    n = int(s * R)
    ir = band(rng.standard_normal(n) * np.exp(-np.arange(n) / R / (s * 0.28)), lo, hi)
    ir /= np.sqrt((ir ** 2).sum())
    m = len(x) + n
    w = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
    return np.concatenate([x, np.zeros(n)]) + wet * w


def scatter(s, rate, make):
    """A loop full of small events; what runs over the end comes back at the start."""
    n = int(s * R); out = np.zeros(n)
    for _ in range(int(s * rate)):
        e = make(); k = rng.integers(n)
        idx = (k + np.arange(len(e))) % n
        np.add.at(out, idx, e)
    return out


def slow(n, k, lo=0.4, hi=1.0):
    """A periodic slow curve for loops."""
    t = np.linspace(0, 2 * np.pi, n, endpoint=False)
    x = sum(np.sin(t * (i + 1) + rng.uniform(0, 6.3)) / (i + 1) for i in range(k))
    x = (x - x.min()) / (x.max() - x.min())
    return lo + (hi - lo) * x


def pop():
    f = rng.uniform(260, 900); s = rng.uniform(0.03, 0.09)
    x = sweep(f, f * rng.uniform(1.3, 2.2), s)
    return x * np.hanning(len(x)) * rng.uniform(0.15, 1.0)


def crack():
    s = rng.uniform(0.004, 0.02)
    return band(noise(0.05), 900, rng.uniform(3000, 9000))[:int(s * R)] * env(int(s * R), 0.0005, s / 3) * rng.uniform(0.2, 1.5) ** 2


def step(soft):
    s = 0.22
    heel = band(noise(s), 90, 900 if soft else 1700) * env(int(s * R), 0.003, 0.022)
    toe = np.roll(band(noise(s), 200, 2600) * env(int(s * R), 0.004, 0.028), int(0.055 * R)) * 0.5
    body = sweep(140, 70, s) * env(int(s * R), 0.002, 0.03) * 0.8
    x = heel + toe + body * 0.4
    if soft:   # leaves and needles
        x = x * 0.7 + sum(np.roll(band(noise(s), 2200, 9000) * env(int(s * R), 0.004, rng.uniform(0.008, 0.03)), int(rng.uniform(0, 0.11) * R)) for _ in range(6)) * 0.35
        return x
    return room(x, 0.35, 0.22)


def explosion():
    s = 1.8
    x = band(noise(s), 25, 420) * env(int(s * R), 0.002, 0.42) * 2.2 + sweep(130, 32, s, 0.4) * env(int(s * R), 0.002, 0.33) * 1.5
    x += band(noise(s), 800, 7000) * env(int(s * R), 0.001, 0.05)
    x += 0.10 * fit(np.concatenate([np.zeros(int(.4 * R)), chime([1760, 2217, 2637, 3520], 1.4, 0.05, 0.35)]), s)
    return np.tanh(x * 1.4)


def shove():
    s = 0.75; n = int(s * R); t = np.linspace(0, 1, n)
    return band(noise(s), 140, 1500) * np.sin(np.pi * t ** 0.45) ** 2 * 1.4 + sweep(95, 38, s, 0.5) * env(n, 0.01, 0.16) * 1.3


def burst_shot():
    s = 0.9; n = int(s * R)
    x = sweep(260, 55, s, 0.45) * env(n, 0.001, 0.13) * 1.6 + band(noise(s), 200, 3500) * env(n, 0.001, 0.06) * 1.2
    return room(np.tanh(x * 1.5), 0.7, 0.35)


def shatter():
    x = np.zeros(int(1.3 * R))
    for _ in range(26):
        f = rng.uniform(1800, 7800); d = rng.uniform(0.03, 0.22); k = int(rng.exponential(0.09) * R)
        y = modes([f, f * 1.51, f * 2.32], [d, d * .6, d * .4], [1, .5, .3], 0.5) * rng.uniform(0.1, 0.6)
        x[k:k + len(y)] += y[:max(0, len(x) - k)]
    n = len(x)
    return x * 0.5 + sweep(180, 60, 1.3, 0.3) * env(n, 0.001, 0.07) * 1.2 + 0.35 * chime([880, 1318], 1.3, 0.05, 0.4)


def lift():
    s = 1.7; n = int(s * R); t = np.linspace(0, 1, n)
    return band(noise(s), 500, 3800) * np.sin(np.pi * t ** 0.6) ** 2 * 0.35 + 0.35 * chime([523, 659, 784, 988, 1318], s, 0.13, 0.5)


def anvil():
    out = np.zeros(int(2.4 * R))
    for i in range(3):
        x = modes([587, 1423, 2310, 3190, 4470, 6120], [.55, .4, .28, .2, .12, .07], [.6, 1, .8, .5, .4, .3], 1.2) + band(noise(1.2), 1500, 9000) * env(int(1.2 * R), .0005, .012) * 1.5
        k = int(i * 0.55 * R); out[k:k + len(x)] += x * (0.8 + 0.1 * i)
    return room(out, 0.6, 0.2)


def ignite():
    s = 1.1; n = int(s * R); t = np.linspace(0, 1, n)
    x = band(noise(s), 90, 1400) * np.sin(np.pi * t ** 0.35) ** 2 * 1.6
    for _ in range(30):
        c = crack(); k = rng.integers(int(0.15 * n), n - len(c)); x[k:k + len(c)] += c * 0.8
    return x


def page():
    s = 0.5; n = int(s * R); t = np.linspace(0, 1, n)
    return band(noise(s), 1500, 8000) * (np.sin(np.pi * t) ** 2) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t * t)) * 0.8


def brew():
    s = 1.7
    x = np.zeros(int(s * R))
    for _ in range(38):
        p = pop(); k = int(rng.beta(1.3, 3) * (len(x) - len(p))); x[k:k + len(p)] += p * 0.7
    return x + 0.4 * chime([440, 554, 659, 880, 1108], s, 0.1, 0.5)


def unseal():
    s = 2.2; n = int(s * R); t = np.linspace(0, 1, n)
    x = 0.35 * chime([220, 277, 330, 440, 554, 659, 880], s, 0.14, 0.8) + band(noise(s), 60, 500) * np.sin(np.pi * t ** 0.7) ** 2 * 0.8
    k = int(1.25 * R); y = sweep(120, 40, 0.8, 0.4) * env(int(.8 * R), 0.002, 0.18) * 1.4
    x[k:k + len(y)] += y
    return room(x, 0.9, 0.3)


def sealed():
    return room(modes([147, 220, 233, 440, 466], [.8, .6, .6, .3, .3], [1, .6, .6, .3, .3], 1.4) + band(noise(1.4), 60, 300) * env(int(1.4 * R), .003, .06) * 2, 0.7, 0.3)


def castle():
    s = 24; n = int(s * R)
    wind = band(noise(s), 90, 420, 0.8) * slow(n, 4, 0.15, 1.0) * 1.6 + band(noise(s), 500, 760, 0.2) * slow(n, 5, 0.0, 0.5)
    drip = lambda: (lambda x: x * env(len(x), .001, .05))(sweep(rng.uniform(1100, 1700), rng.uniform(1800, 2600), .16)) * .35
    return wind + scatter(s, 0.14, lambda: room(drip(), 1.4, 0.6))


def dawn_sting():
    s = 6.0; out = np.zeros(int(s * R)); t = T(s)
    for i, f in enumerate([146.8, 220, 293.7, 370, 440, 587.3, 740]):
        a = np.clip((t - i * 0.32) / 1.4, 0, 1) * np.clip((s - t) / 2.4, 0, 1)
        out += a * sum(np.sin(2 * np.pi * f * h * t * (1 + 0.0008 * k) + k) / h ** 1.6 for h in (1, 2, 3, 4) for k in (-1, 1)) * 0.12
    out += 0.25 * fit(np.concatenate([np.zeros(int(1.6 * R)), chime([1174, 1480, 1760, 2349, 2960], 4.4, 0.22, 1.0)]), s)
    return room(out, 1.4, 0.35, 300, 6000)


# ------------------------------------------------------------------ rings 2 to 4: voices of beasts and bosses, drawn attacks
def throat(f, s, breath=.25, rough=.0, bright=1.0, forms=((600, 1), (1200, .6), (2600, .3)), seed=1):
    """A voice: pulses at the pitch `f` (a function of 0..1), roughness = pulses that skip, through formants."""
    n = int(s * R)
    g = np.random.default_rng(seed)
    u = np.linspace(0, 1, n)
    w = np.array([f(x) for x in np.linspace(0, 1, 200)])
    pitch = np.interp(u, np.linspace(0, 1, 200), w) * (1 + .012 * slow(n, 9, -1, 1))
    ph = np.cumsum(pitch) / R
    x = sum(np.sin(2 * np.pi * k * ph + k) / k ** (1.35 / bright) for k in range(1, 16))
    if rough:
        x *= 1 + rough * np.sign(np.sin(np.pi * ph)) * np.abs(slow(n, 23, .3, 1))
    x = x / np.abs(x).max() + breath * g.standard_normal(n) * (.4 + .6 * np.abs(np.sin(np.pi * ph)))
    return sum(a * band(x, c * .72, c * 1.35, .25) for c, a in forms) + .12 * band(x, 60, 6000)


def bow(s, a=.05, r=.35, k=1.0):
    t = np.linspace(0, 1, int(s * R))
    return (np.clip(t / a, 0, 1) * np.clip((1 - t) / r, 0, 1)) ** k


def hard(x, k=2.5):
    return np.tanh(k * x / np.abs(x).max())


def put(*parts, s):
    out = np.zeros(int(s * R))
    for t, x in parts:
        k = int(t * R); m = min(len(x), len(out) - k); out[k:k + m] += x[:m]
    return out


def stag():
    a = throat(lambda t: 190 + 330 * min(1, t * 3) - 140 * max(0, t - .6), 1.3, .3, .5, 1.1, ((520, 1), (1150, .8), (2500, .3))) * bow(1.3, .08, .4)
    return room(hard(a, 2.2), .7, .35)


def lynx():
    a = throat(lambda t: 420 + 330 * np.sin(np.pi * t) ** 2 - 120 * t, .75, .45, .9, 1.4, ((900, 1), (1900, .9), (3600, .5)), 2) * bow(.75, .06, .45)
    return room(hard(a, 3.2), .4, .25)


def owl():
    h = lambda f, s: (np.sin(2 * np.pi * np.cumsum(f * (1 + .05 * np.sin(np.pi * np.linspace(0, 1, int(s * R))))) / R) + .16 * band(noise(s), 250, 800)) * bow(s, .2, .4)
    return room(put((0, h(395, .26)), (.36, .7 * h(385, .14)), (.56, h(370, .62)), s=1.25), .9, .5, 150, 2600)


def screech():
    a = throat(lambda t: 1150 + 900 * t + 260 * np.sin(t * 40), .85, .9, .9, 1.7, ((2100, 1), (3600, .9), (5600, .6)), 3) * bow(.85, .03, .3)
    return room(hard(a, 3.5), .6, .35, 800, 9000)


def drowned():
    n = int(1.3 * R)
    a = throat(lambda t: 118 - 34 * t, 1.3, .5, .8, .8, ((420, 1), (860, .7), (2100, .15)), 4) * bow(1.3, .15, .4)
    b = scatter(1.3, 34, bubble) * bow(1.3, .1, .3)
    return room(hard(a * (.55 + .45 * np.sin(2 * np.pi * 17 * np.arange(n) / R)), 2) + 1.1 * b, .4, .3, 120, 3000)


def bubble():
    f = rng.uniform(220, 900); s = rng.uniform(.03, .09)
    return sweep(f, f * rng.uniform(1.5, 2.4), s) * np.hanning(int(s * R)) * rng.uniform(.3, 1)


def toad():
    n = int(.55 * R)
    p = throat(lambda t: 92 + 26 * np.sin(np.pi * t), .55, .25, .2, 1.0, ((480, 1), (1050, .9), (1900, .4)), 5) * bow(.55, .1, .3)
    p *= .5 + .5 * np.sign(np.sin(2 * np.pi * 31 * np.arange(n) / R))
    return room(put((0, hard(p, 2)), (.62, .8 * hard(p, 2)), s=1.25), .35, .2, 100, 4000)


def crawler():
    out = np.zeros(int(1.1 * R)); t = 0.0
    while t < 1.0:
        c = band(noise(.018), 1800, 7000) * env(int(.018 * R), .001, .005) + .4 * modes([1450, 2900], [.006, .004], [1, .5], .018)
        k = int(t * R); m = min(len(c), len(out) - k); out[k:k + m] += c[:m] * (.4 + .6 * np.sin(np.pi * t))
        t += .016 + .03 * abs(np.sin(t * 9))
    a = throat(lambda t: 210 - 60 * t, 1.1, .8, .9, 1.2, ((1500, 1), (3100, .8)), 6) * bow(1.1, .1, .5)
    return room(out / np.abs(out).max() + .5 * hard(a), .3, .2)


def knight():
    a = throat(lambda t: 74 - 14 * t, 1.4, .35, .7, .9, ((300, 1), (640, .7), (1500, .3)), 7) * bow(1.4, .12, .5)
    b = modes([311, 523, 1130, 2210], [.5, .4, .25, .12], [.6, .5, .4, .2], 1.4) * .35
    return room(hard(a, 2.4) + b, 1.1, .6, 100, 4000)


def stone_wakes():
    g = band(noise(1.5), 60, 900) * slow(int(1.5 * R), 17, .1, 1) * bow(1.5, .1, .4)
    return room(put((0, 1.6 * hard(g, 2)), *[(rng.uniform(.1, 1.2), .6 * crack_low()) for _ in range(16)], s=1.6), .8, .4, 80, 3000)


def crack_low():
    s = rng.uniform(.03, .1)
    return band(noise(s), 200, 2600) * env(int(s * R), .001, s * .3)


def shade():
    n = int(1.4 * R)
    a = band(noise(1.4), 500, 1100) * slow(n, 6) + .8 * band(noise(1.4), 2200, 3400) * slow(n, 9) + .3 * throat(lambda t: 260 - 60 * t, 1.4, .9, .2, .8, ((700, 1), (1700, .6)), 8)
    return room(a * bow(1.4, .4, .5), 1.4, .9, 300, 6000)


def melt():
    a = band(noise(.8), 300, 2400) * np.linspace(.1, 1, int(.8 * R)) ** 2 + .4 * sweep(900, 240, .8) * bow(.8, .5, .2)
    return room(a * bow(.8, .5, .2), .9, .7, 300, 6000)


def creak(f0, f1, s):
    n = int(s * R); u = np.linspace(0, 1, n)
    ph = np.cumsum((f0 + (f1 - f0) * u) * (1 + .3 * slow(n, 8, -1, 1))) / R
    x = np.zeros(n); x[np.flatnonzero(np.diff(np.floor(ph)) > 0)] = 1
    return sum(a * np.convolve(x, modes([f], [d], [1], .06))[:n] for f, d, a in ((240, .02, 1), (610, .012, .9), (1420, .006, .5), (2800, .003, .3)))


def leshy():
    a = throat(lambda t: 62 - 12 * t, 1.6, .5, .9, .9, ((260, 1), (560, .8), (1300, .3)), 9) * bow(1.6, .12, .4)
    return room(1.0 * hard(a, 2.6) + .8 * hard(creak(34, 80, 1.6), 1.5) * bow(1.6, .1, .3), .9, .45, 70, 4000)


def mire():
    a = throat(lambda t: 86 + 30 * np.sin(np.pi * t), 1.8, .5, .6, .8, ((330, 1), (720, .7), (1500, .2)), 10) * bow(1.8, .2, .4)
    return room(hard(a, 2) + .9 * scatter(1.8, 40, bubble) * bow(1.8, .1, .3), 1.0, .6, 80, 2600)


def shooter():
    a = throat(lambda t: 98 - 20 * t, 1.3, .7, .3, .8, ((420, 1), (900, .7), (2300, .3)), 11) * bow(1.3, .15, .5)
    return room(a + .25 * chime([392, 370], 1.3, .3, .6), 1.5, 1.0, 120, 5000)


def darkness():
    n = int(2.2 * R)
    a = sum(throat(lambda t, f=f: f * (1 - .08 * t), 2.2, .5, .15, .8, ((500, 1), (1100, .6), (2600, .25)), i + 12) for i, f in enumerate((73, 78, 110, 117)))
    return room(hard(a, 1.6) * bow(2.2, .5, .3) + .5 * band(noise(2.2), 100, 500) * slow(n, 5) * bow(2.2, .4, .3), 1.8, 1.0, 60, 4000)


def boss_roar():
    a = throat(lambda t: 78 + 46 * np.sin(np.pi * min(1, t * 1.4)) - 20 * t, 2.2, .7, 1.0, 1.2, ((330, 1), (760, .9), (1700, .5), (3200, .2)), 20) * bow(2.2, .1, .5)
    return room(hard(a, 4) + .7 * band(noise(2.2), 40, 160) * bow(2.2, .1, .5), 1.4, .5, 60, 6000)


def boss_wakes():
    return room(put((0, sweep(34, 58, 1.6) * bow(1.6, .7, .2)), (0, .5 * band(noise(1.6), 60, 300) * np.linspace(0, 1, int(1.6 * R)) ** 2), (1.5, modes([41, 62, 93, 131], [1.1, .8, .5, .3], [1, .7, .5, .3], 1.5)), s=3.0), 1.4, .5, 40, 3000)


def boss_dies():
    a = throat(lambda t: 120 - 78 * t ** .7, 2.8, .7, .7, 1.0, ((330, 1), (760, .8), (1700, .4)), 21) * bow(2.8, .05, .7)
    return room(put((0, hard(a, 3)), (1.0, .8 * chime([523, 659, 784, 1046, 1318], 2.6, .16, 1.1)), s=3.8), 1.6, .6)


def roots():
    return room(put((0, .9 * hard(creak(60, 190, .5)) * bow(.5, .1, .3)), (.02, band(noise(.45), 50, 500) * env(int(.45 * R), .004, .14) * 1.6), s=.6), .4, .3, 80, 4000)


def splash():
    a = band(noise(.7), 350, 5000) * env(int(.7 * R), .008, .17) + .9 * band(noise(.7), 70, 320) * env(int(.7 * R), .004, .09)
    return room(a / np.abs(a).max() + .5 * scatter(.7, 40, bubble) * bow(.7, .3, .4), .4, .25)


def wave():
    n = int(2.4 * R)
    return room(band(noise(2.4), 120, 2600) * slow(n, 7, .5, 1) * bow(2.4, .35, .55) + .8 * band(noise(2.4), 40, 160) * bow(2.4, .3, .5), .8, .4)


def spit():
    return room(put((0, sweep(170, 620, .16) * bow(.16, .1, .3)), (.05, .9 * band(noise(.22), 500, 3000) * env(int(.22 * R), .01, .06)), s=.35), .25, .2)


def tongue():
    return room(put((0, .8 * swing(.22, 400, 2600)[:int(.22 * R)]), (.17, band(noise(.12), 300, 4500) * env(int(.12 * R), .001, .025) * 1.4), (.18, sweep(300, 120, .12) * bow(.12, .05, .6)), s=.4), .2, .2)


def dig():
    out = [(rng.uniform(0, .75), crack_low() * rng.uniform(.4, 1)) for _ in range(46)]
    return room(put((0, band(noise(.9), 50, 420) * slow(int(.9 * R), 14, .2, 1) * bow(.9, .1, .3) * 1.4), *out, s=.95), .3, .25, 80, 2500)


def moonfall():
    return room(put((0, .5 * sweep(2600, 700, .18) * bow(.18, .5, .1)), (.16, band(noise(.6), 60, 1500) * env(int(.6 * R), .002, .11) * 1.5), (.16, .55 * chime([1568, 2093, 2637], .7, .03, .25)), s=.95), .7, .4)


def wail():
    a = sum(throat(lambda t, k=k: k * (420 + 260 * np.sin(np.pi * t)), 1.7, .5, .3, 1.1, ((800, 1), (1700, .8), (3300, .5)), i + 30) for i, k in enumerate((1, 1.06, .5)))
    return room(hard(a, 2.2) * bow(1.7, .1, .35), 1.6, .9, 200, 7000)


def shot_boss():
    n = int(1.1 * R)
    a = band(noise(1.1), 50, 7000) * env(n, .001, .05) * 1.5 + band(noise(1.1), 40, 220) * env(n, .002, .22) + .6 * sweep(240, 38, 1.1) * env(n, .001, .18)
    return room(hard(a, 3), 1.5, .8, 100, 5000)


def shot_pierce():
    n = int(.8 * R)
    a = band(noise(.8), 200, 9000) * env(n, .001, .035) * 1.2 + .7 * sweep(3200, 420, .8) * env(n, .001, .16) + .5 * modes([1244, 2489, 3729], [.3, .2, .1], [1, .6, .3], .8)
    return room(a, .8, .4)


def circle():
    return room(chime([392, 523, 659, 784, 1046, 1318], 2.0, .11, .9) + .25 * band(noise(2.0), 900, 4000) * bow(2.0, .5, .4), 1.4, .7)


def amb_swamp():
    s = 16.0; n = int(s * R)
    x = .5 * band(noise(s), 60, 420) * slow(n, 3, .5, 1) + .05 * band(noise(s), 2500, 5200) * slow(n, 7, .2, 1)
    x += .35 * scatter(s, 5, bubble)
    q = lambda: throat(lambda t: rng.uniform(80, 120), .22, .1, .1, 1.0, ((520, 1), (1100, .6)), int(rng.integers(1, 999))) * bow(.22, .1, .4) * rng.uniform(.04, .16)
    x += scatter(s, 1.3, q)
    k = np.arange(n) / R
    return x + .035 * np.sin(2 * np.pi * 4300 * k) * (np.sin(2 * np.pi * 11 * k) > .2) * slow(n, 5, 0, 1)


def amb_heart():
    s = 16.0; n = int(s * R); k = np.arange(n) / R
    x = .5 * band(noise(s), 90, 700) * slow(n, 4, .25, 1) + .12 * band(noise(s), 900, 2600) * slow(n, 6, 0, 1)
    for f, a in ((55, .16), (82.5, .09), (110, .05), (164.8, .03)):
        f = round(f * s) / s
        x += a * np.sin(2 * np.pi * f * k) * slow(n, 3, .4, 1)
    return x + scatter(s, .25, lambda: .10 * chime([rng.choice([523, 587, 784, 880])], 1.6, 0, .9))


LOOPS = {
    "fire_loop": lambda: scatter(9, 34, crack) * 1.0 + band(noise(9), 60, 420, 0.6) * slow(9 * R, 9, 0.5, 1.0) * 0.55,
    "cauldron_loop": lambda: scatter(9, 11, pop) * 0.55 + band(noise(9), 70, 380, 0.6) * slow(9 * R, 6, 0.5, 1.0) * 0.4 + scatter(9, 9, crack) * 0.4,
    "fountain_loop": lambda: band(noise(9), 700, 6500, 0.7) * slow(9 * R, 7, 0.75, 1.0) * 0.35 + scatter(9, 26, pop) * 0.35,
    "amb_castle": castle,
}

# ---- the sword of Leo
def swing(s, lo, hi, peak=.42, body=.5):
    """Air torn by a blade: a band of noise whose pitch rises to the middle of the swing and falls."""
    n = int(s * R); t = np.arange(n) / n; out = np.zeros(n)
    bell = np.exp(-((t - peak) / .17) ** 2)
    for i in range(7):                               # a moving band, made of fixed ones that follow each other
        f = lo * (hi / lo) ** (i / 6)
        w = np.exp(-((lo * (hi / lo) ** bell - f) / (f * .28)) ** 2)
        out += band(noise(s), f * .75, f * 1.3, .25) * w * (.6 + .4 * i / 6)
    hum = np.sin(2 * np.pi * np.cumsum(150 + 190 * bell) / R)
    return out * bell / np.abs(out).max() + body * .22 * hum * bell ** 2


def steel(freqs, d, s, bright=.5):
    x = modes(freqs, [d * (1 - .1 * i) for i in range(len(freqs))], [1 / (1 + .45 * i) for i in range(len(freqs))], s)
    return x * np.minimum(np.arange(len(x)) / 25, 1) + bright * band(noise(s), 3000, 12000) * env(int(s * R), .0005, .012)


def sword_body():
    s = .32; n = int(s * R)
    return sweep(230, 60, s, .35) * env(n, .001, .05) * 1.3 + band(noise(s), 350, 2600) * env(n, .001, .035) + .5 * fit(swing(.16, 900, 4000, .2), s) + .22 * steel([1240, 2130, 3370], .05, s, .4)


def sword_heavy():
    s = .55; n = int(s * R)
    return sweep(170, 38, s, .35) * env(n, .001, .11) * 1.7 + band(noise(s), 180, 1700) * env(n, .001, .06) * 1.2 + .3 * steel([820, 1490, 2310, 3650], .09, s, .5)


def slam():
    s = .8; n = int(s * R)
    x = sweep(120, 30, s, .3) * env(n, .001, .16) * 1.8 + band(noise(s), 60, 800) * env(n, .002, .10) + .35 * band(noise(s), 1200, 5200) * env(n, .01, .13)
    return x + .35 * fit(chime([196, 294, 392], .7, .02, .3), s)


def shield_block():
    s = .6; n = int(s * R)
    return steel([410, 655, 1030, 1720, 2480], .12, s, .5) + 1.1 * sweep(190, 75, s, .4) * env(n, .001, .07) + .25 * fit(chime([523, 784], .5, .01, .2), s)


def shield_parry():
    s = 1.1
    x = steel([1180, 1770, 2950, 4430, 6200], .34, s, 1.0) + .8 * fit(chime([784, 1175, 1568, 2349], 1.0, .018, .45), s) + .9 * fit(sweep(320, 70, .3, .4) * env(int(.3 * R), .001, .05), s)
    return room(x, .7, .3)


def shield_up():
    s = .42; n = int(s * R)
    return sweep(260, 620, s) * np.hanning(n) * .5 + fit(chime([523, 659, 988], .42, .035, .16), s) * .6 + band(noise(s), 1500, 6000) * np.hanning(n) * .25


def guard_break():
    s = .9; n = int(s * R)
    return shatter()[:n] * .7 if len(shatter()) >= n else fit(shatter(), s) * .7 + sweep(300, 50, s, .4) * env(n, .001, .12)


def roll():
    """Cloth, then a shoulder and a boot on the ground."""
    s = .6; n = int(s * R); t = np.arange(n) / R
    cloth = band(noise(s), 350, 3200) * (np.exp(-((t - .12) / .08) ** 2) + .6 * np.exp(-((t - .33) / .09) ** 2)) * .8
    thump = np.zeros(n)
    for at, a in ((.17, 1.0), (.42, .7)):
        k = int(at * R); x = sweep(130, 55, .16, .5) * env(int(.16 * R), .002, .04) * a; thump[k:k + len(x)] += x
    return cloth + thump


# ---- potions and the pair
def crust():
    """Stone shell that breaks: a knock, then pieces."""
    s = 1.0; n = int(s * R)
    x = sweep(260, 60, s, .3) * env(n, .001, .06) * 1.3 + band(noise(s), 300, 3200) * env(n, .001, .05) * 1.4
    for _ in range(22):
        f = rng.uniform(500, 2300); k = int((.02 + rng.exponential(.13)) * R)
        y = modes([f, f * 1.7, f * 2.6], [.022, .016, .01], [1, .6, .4], .12) * rng.uniform(.15, .8)
        x[k:k + len(y)] += y[:max(0, n - k)]
    return room(x, .5, .2)


def gulp():
    s = .75; x = np.zeros(int(s * R))
    for at in (.05, .27, .49):
        y = sweep(210, 430, .11, .7) * np.hanning(int(.11 * R)) + .5 * band(noise(.11), 300, 1400) * np.hanning(int(.11 * R))
        k = int(at * R); x[k:k + len(y)] += y
    return x


def glass():
    x = np.zeros(int(.8 * R))
    for _ in range(18):
        f = rng.uniform(2600, 8200); k = int(rng.exponential(.05) * R)
        y = modes([f, f * 1.47], [rng.uniform(.02, .11), .03], [1, .5], .3) * rng.uniform(.1, .6)
        x[k:k + len(y)] += y[:max(0, len(x) - k)]
    n = len(x)
    return x * .6 + band(noise(.8), 700, 4200) * env(n, .001, .09) * .6 + sweep(500, 180, .8, .4) * env(n, .001, .05) * .5


def clink():
    return fit(modes([2150, 3320, 5210], [.09, .06, .04], [1, .6, .4], .4) * .7 + sweep(170, 80, .4, .4) * env(int(.4 * R), .001, .04), .4)


def moon_sword():
    s = 1.6; n = int(s * R); t = np.linspace(0, 1, n)
    x = .5 * chime([523, 784, 1046, 1568, 2093], s, .06, .7) + .35 * sweep(300, 1250, s, .6) * np.sin(np.pi * t ** .5) ** 2
    return room(x + band(noise(s), 2500, 9000) * np.sin(np.pi * t ** .4) ** 2 * .18, .8, .3)


ONE = {
    "crust": crust, "potion_drink": gulp, "potion_break": glass, "potion_lands": clink, "sword_charged": moon_sword,
    "potion_work": lambda: .8 * chime([440, 587, 880, 1174], 1.2, .05, .4) + fit(band(noise(.9), 900, 5000) * np.hanning(int(.9 * R)), 1.2) * .25,
    "throw": lambda: swing(.34, 380, 1900, .4, .2),
    "pair": lambda: room(chime([392, 494, 587, 784], 2.4, .16, 1.0) + .8 * fit(np.concatenate([np.zeros(int(.1 * R)), chime([587, 740, 880, 1175], 2.2, .16, 1.0)]), 2.4), 1.0, .35),
    "pair_over": lambda: room(chime([784, 587, 494, 392], 2.0, .17, .8), 1.0, .3),
    "mark": lambda: chime([988, 1318], .6, .08, .2),
    "down": lambda: room(sweep(300, 90, 1.2, .5) * env(int(1.2 * R), .01, .4) + .5 * modes([110, 165, 196], [.8, .6, .5], [1, .6, .5], 1.2), .8, .35),
    "raise": lambda: room(chime([330, 440, 554, 659, 880], 1.6, .08, .6), .8, .3),
    "shot_burst": burst_shot, "explosion": explosion, "hit_weak": shatter, "curse_lift": lift, "shove": shove, "ignite": ignite, "page": page,
    "brew": brew, "unseal": unseal, "sealed": sealed, "anvil": anvil, "dawn": dawn_sting,
    "swing_1": lambda: swing(.30, 500, 3600), "swing_2": lambda: swing(.28, 560, 4100, .4), "swing_3": lambda: swing(.32, 460, 3300, .45),
    "swing_heavy": lambda: fit(np.concatenate([np.zeros(int(.34 * R)), swing(.46, 240, 2300, .42, 1.2)]), .82), "sword_body": sword_body, "sword_heavy": sword_heavy, "slam": slam,
    "block": shield_block, "parry": shield_parry, "shield_up": shield_up, "guard_break": guard_break, "dodge": roll,
    "hit_body": lambda: sweep(210, 70, .25, .4) * env(int(.25 * R), .001, .05) * 1.4 + band(noise(.25), 200, 1800) * env(int(.25 * R), .001, .03),
    "thud": lambda: sweep(120, 42, .5, .4) * env(int(.5 * R), .001, .1) * 1.6 + band(noise(.5), 80, 900) * env(int(.5 * R), .001, .06) + 0.6 * fit(np.concatenate([np.zeros(int(.06 * R)), band(noise(.4), 1500, 6000) * env(int(.4 * R), .01, .08)]), .5),
    "jump": lambda: band(noise(.22), 300, 2200) * np.hanning(int(.22 * R)) * 0.6,
    "land": lambda: step(True) + fit(sweep(110, 55, .2) * env(int(.2 * R), .002, .04), .22),
    "pickup": lambda: chime([784, 1046, 1568], 0.9, 0.06, 0.3), "recharge": lambda: chime([1318, 1760], 1.0, 0.1, 0.45),
    "quest": lambda: room(chime([587, 740, 880, 1175], 1.6, 0.1, 0.6), 0.8, 0.3),
    "harvest": lambda: page() * 0.7 + fit(0.5 * chime([659, 988], 0.45, 0.05, 0.2), .5),
    "dry": lambda: modes([1900, 3100, 4700], [.02, .015, .01], [1, .7, .5], .15) + band(noise(.15), 1500, 6000) * env(int(.15 * R), .0005, .008),
    "room_lit": lambda: room(0.5 * chime([392, 494, 587, 784, 988, 1175], 2.4, 0.11, 0.9), 1.0, 0.3),
}
for i in range(1, 5):
    ONE["step_stone_%d" % i] = lambda: step(False)
    ONE["step_forest_%d" % i] = lambda: step(True)


LOOPS.update(amb_swamp=amb_swamp, amb_heart=amb_heart)
ONE.update(stag=stag, lynx=lynx, owl=owl, screech=screech, drowned=drowned, toad=toad, crawler=crawler, knight=knight, stone_wakes=stone_wakes, shade=shade, melt=melt, leshy=leshy, mire=mire, shooter=shooter, darkness=darkness, boss_roar=boss_roar, boss_wakes=boss_wakes, boss_dies=boss_dies, roots=roots, splash=splash, wave=wave, spit=spit, tongue=tongue, dig=dig, moonfall=moonfall, wail=wail, shot_boss=shot_boss, shot_pierce=shot_pierce, circle=circle)


def save(name, x, loop):
    x = x - x.mean()
    if not loop:
        k = min(len(x) // 4, int(0.02 * R)); x[-k:] *= np.linspace(1, 0, k)
    x = x / np.abs(x).max() * (0.55 if loop else 0.85)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(R), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")],
                   input=x.astype(np.float32).tobytes(), check=True)


def derived():
    """Sounds made from recorded ones: (source, filter)."""
    for n, src, f in (("squeak", "meow_1", "asetrate=44100*2.1,aresample=44100,atrim=0:0.55,afade=t=out:st=0.35:d=0.2"),
                      ("gate", "door", "asetrate=44100*0.6,aresample=44100,bass=g=9:f=110,aecho=0.8:0.7:70|130:0.35|0.2,alimiter=limit=0.85"),
                      ("hero_death", "hurt", "asetrate=44100*0.86,aresample=44100,atempo=0.75,aecho=0.8:0.6:90|210:0.3|0.18"),
                      ("hurt_leo", "hurt", "asetrate=44100*0.70,aresample=44100,atempo=1.25,bass=g=4:f=160"),
                      ("hero_death_leo", "hurt", "asetrate=44100*0.62,aresample=44100,atempo=0.85,bass=g=4:f=140,aecho=0.8:0.6:90|210:0.3|0.18")):
        if len(sys.argv) < 2 or n in sys.argv[1:]:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(OUT, src + ".ogg"), "-af", f, "-ac", "1", "-c:a", "libvorbis", "-q:a", "4",
                            os.path.join(OUT, n + ".ogg")], check=True)
            print(n, end=" ")


if __name__ == "__main__":
    for d, loop in ((LOOPS, True), (ONE, False)):
        for n, f in d.items():
            if len(sys.argv) < 2 or any(n.startswith(a) for a in sys.argv[1:]):
                save(n, f(), loop); print(n, end=" ", flush=True)
    derived()
    print()
