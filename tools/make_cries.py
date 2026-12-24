"""Cries of the beasts and the footsteps, cut from takes of ElevenLabs "text to sound" (v3): python -X utf8 tools/make_cries.py <folder with <take>.mp3> [names]
The takes themselves are not in the repository, only what is cut from them; the table says which part of which take every file is.
<kind>_attack also serves as the warning; <kind>_hurt and <kind>_die fall back to it, see beast.gd _voice()."""
import os, subprocess, sys
import numpy as np

R = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "sfx")
LOUD, PEAK = -17.0, -1.5                    # dB: loudness of the sounding part, highest peak

# name: [(take, from, to), …]
CUTS = {
    "wolf_attack": [("Y5HlafIjmH5eVbj1UXM6", .12, 1.5), ("W9eOn5exhZdDbQC1KCii", .36, 1.45), ("q8mxqBrTdovdWp09JrRB", 1.15, 2.55), ("kZjaEl8DNExMXIDWuyIi", 1.15, 2.65)],
    "wolf_hurt": [("JnH818Qwxd4IVa29stpc", 0, .34), ("qUXKB6UyExjTWQupjSby", 0, .42)],
    "wolf_die": [("D2Kj8ziksLSWfe5mTexm", 0, .8), ("XlAcN43Cu2OxKPED0dDD", 0, 1.25)],
    "boar_attack": [("KBtmBzB3bB7vmQw39OMY", 1.2, 1.95), ("qHY1Rt2F9fjXcJSoOy5l", .42, 1.12), ("irhWhPe29uTvjFotRj6D", .12, .65), ("MXndwwg2LIMbHD53N5HF", .1, .56)],
    "boar_hurt": [("a4HhcFdS02hBXzqgQoVu", .92, 1.4), ("8IrOyxGcLyF3J75IHwHx", .04, .55), ("RGmRIZz2AvEC0gXpXwgp", .22, .6)],
    "boar_die": [("8IrOyxGcLyF3J75IHwHx", .04, 1.9)],
    "stag_attack": [("U7DhE7w0UB7W5tbzROoP", .6, 2.25), ("zRLOClrq5oOiojhMZ2oo", .65, 2.25), ("Bc07kUssg3YwEFln6KEP", .45, 1.7)],
    "stag_hurt": [("MLJsHTqRiPvlUCbzvxZU", .42, 1.1), ("CJHHs084Ym8QWKC1VWDQ", .82, 1.45)],
    "stag_die": [("SpFP6sBcgJ7UCEjtG2r0", .74, 1.75), ("SYWMiCFEAVsZpTDgKwfP", .6, 1.5)],
    "lynx_attack": [("9N2FGsqSEBLA7WlsAL24", .36, 1.45), ("khQ86pmKRm7sDeBVySGH", 0, 1.05), ("QawqVRnbp5yoiBzK5ApA", .5, 1.15), ("IEwG6TtXEG3VHVKv5OXP", .5, 1.6)],
    "lynx_hurt": [("hyrBcVYwWjrUZhKYkEow", 0, .46), ("CcM8MhQKNmrP69XYzyCf", .1, .7)],
    "lynx_die": [("dZP03MdQVKcYFfs1kox6", 1.66, 2.85)],
    "fox_attack": [("sWz6c5eCR68BB0wfcu42", .33, .7), ("TOJbn9ZIvsYdL2s4Xu2E", 1.13, 1.55), ("sAltKIszjd3JNfk6GqLS", 0, .43), ("qfMWRrdXkNNUi9hErNHE", .16, .55)],
    "fox_hurt": [("aaasj3oF9qOntsPpkxMJ", 0, .36), ("TQ0kYpa27jpXhh1d3VWr", .02, .36)],
    "fox_die": [("yVo8awFhV0Z9wDRTsLu0", 0, .45), ("TQ0kYpa27jpXhh1d3VWr", .02, .5)],
    "owl_attack": [("CXaQ1fmFcQjFJT60PWOX", 1.15, 2.6), ("5rTb3vBflVYIxe9TuHYa", 1.3, 2.7), ("AYx2VdyFyWwQUgum9sqP", 1.2, 2.5)],
    "owl_hurt": [("07NTnJKOKcecDSyy7x0a", 1.1, 1.75), ("CXaQ1fmFcQjFJT60PWOX", 1.75, 2.4)],
    "owl_die": [("07NTnJKOKcecDSyy7x0a", .6, 1.8)],
    "bear_hurt": [("Ki6PxeaFL6zibbyJQgvC", 0, .6), ("MqQacO7FpeRP0sDy67Ho", .4, 1.0)],
    "bear_die": [("Ki6PxeaFL6zibbyJQgvC", 1.95, 2.9), ("Lm4NU10p3YKrQexhWVWn", 1.95, 3.0)],
    "toad": [("WXK4YPxDCrPJCBr57Vur", .48, 1.6), ("sUPEGYO91xLxhLYDlBEY", .68, 1.8), ("kMDo9ZZjANWImRZZCUj9", .33, 1.4), ("HBLN0d7QIWcyHP1dMYtr", .23, 1.55)],
    "crawler": [("saR2VqYtxPstK5eVaozR", .28, 1.6), ("lP4JJAwG8kunwjZQnHUa", .85, 2.4), ("9mKUDiWcloMV9sPqbMzq", .38, 1.9), ("JObWCq6IzsQCc6w4we4X", .28, 1.6)],
    "drowned": [("yaC3qUUCCHPJLxG9fiC8", .48, 2.1), ("q9g1go4MEmNfbxm1W8nF", .58, 2.1), ("qm6cLlqNrS5FVDUahKlX", .5, 2.3), ("U4m0mYaMzqAnJT3fm8kF", .4, 1.9)],
    "shade": [("fZs3wXMeY0lmdhUZPm9E", .6, 2.2), ("cfC5UDwDSCnPxx2jfupk", .5, 2.1), ("a7Frk4Q3QHKzMmphApqe", .5, 2.2), ("NNXaFtONRKClRZ8D3DJW", .9, 2.6)],
    "knight": [("k1oe4iqOXmAnQqzQ0pw4", 1.05, 3.0), ("GqY8BFE01iCSiid8A98N", .85, 2.7), ("IHxexO8eTscHVKdct9Fg", .8, 2.7), ("yA5ArBxXtMwZFbWwUYrU", 1.3, 2.9)],
    "squeak": [("IGHabzaG7szmHMaTCrwS", .03, .47), ("IGHabzaG7szmHMaTCrwS", .53, .9), ("IGHabzaG7szmHMaTCrwS", .93, 1.22), ("IGHabzaG7szmHMaTCrwS", 1.28, 1.85)],
    "step_forest": [("nb4K4lv81kSLoEfHLlLs", 1.31, 0), ("CEfTkouVw2IhiQKuoiuH", .98, 0), ("ANX7slHfs2PX2w3WOS3J", .88, 0), ("RAPkzljNO3VV8Ghe4T9t", .88, 0)],
    "step_stone": [("iKn651R7hiX9VNZNtIlB", .27, 0), ("z7F2NUsOTCb3c56vgetv", .22, 0), ("TQ6rurQHaWqjAWynYbbX", .29, 0), ("J4legmThUd9nyqxnbhX4", .67, 0)],
}


def load(folder, take):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(folder, take + ".mp3"), "-ac", "1", "-ar", str(R), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)


def low(x, top, soft):
    f = np.fft.rfftfreq(len(x), 1 / R)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / top) ** soft) * (f > 45), len(x))


def step(x, peak, forest):
    """One footfall around its peak: the thump and a short tail, without the hiss that rustled on every step."""
    k = int(peak * R); k += int(np.argmax(np.abs(x[max(0, k - 2000):k + 2000]))) - min(k, 2000)
    y = x[max(0, k - int(.035 * R)):k + int(.17 * R)]
    y = low(y, 1900 if forest else 2600, 4)
    n = len(y); e = np.ones(n); a = int(.02 * R); e[:a] = np.linspace(0, 1, a) ** 2; b = int(.12 * R); e[-b:] = np.linspace(1, 0, b) ** 1.5
    y = y * e
    return y / np.sqrt((y ** 2).mean()) * 10 ** (-24 / 20)


def cry(x, a, b):
    y = low(x[int(a * R):int(b * R)], 14000, 6)
    n = len(y); i = min(int(.02 * R), n // 8); o = min(int(.22 * R), n // 3)
    y[:i] *= np.linspace(0, 1, i); y[-o:] *= np.linspace(1, 0, o) ** 1.5
    h = int(.02 * R); e = np.array([(y[k:k + h] ** 2).mean() for k in range(0, n - h, h)])
    return y / np.sqrt(e[e > e.max() * .01].mean()) * 10 ** (LOUD / 20)


def soft_clip(y):
    """Peaks above the limit are bent, not cut, so a hoarse cry keeps its loudness."""
    top = 10 ** (PEAK / 20); t = top * .7; a = np.abs(y)
    return np.where(a > t, np.sign(y) * (t + (top - t) * np.tanh((a - t) / (top - t))), y)


if __name__ == "__main__":
    for name, parts in CUTS.items():
        if len(sys.argv) > 2 and name not in sys.argv[2:]:
            continue
        for n, (take, a, b) in enumerate(parts, 1):
            x = load(sys.argv[1], take)
            y = soft_clip(step(x, a, name == "step_forest") if name.startswith("step_") else cry(x, a, b))
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(R), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, "%s_%d.ogg" % (name, n))],
                           input=y.astype(np.float32).tobytes(), check=True)
        print(name, len(parts), end="  ", flush=True)
    print()
