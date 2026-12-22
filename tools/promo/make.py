#!/usr/bin/env python3
"""Cuts the trailer from the clips of promo.gd: make.py <folder of the clips> <out.mp4> [--sheet]
Pictures are joined, graded and captioned here, the sound is mixed from the files of the game, ffmpeg only encodes."""
import os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FPS, W, H, R = 30, 1920, 1080, 48000
GOLD, TEXT = (240, 200, 122), (236, 230, 220)

# clip, first second of it, length, dissolve into it, gamma
CUT = [("castle", 0.2, 4.0, 0, 1.08), ("cat", 0.0, 4.3, 0.4, 1.12), ("hall", 0.0, 5.0, 0.4, 1.0), ("forge", 0.1, 2.2, 0.25, 1.0), ("greenhouse", 0.0, 2.8, 0.25, 1.05),
       ("library", 0.0, 3.8, 0.25, 1.05), ("bridge", 0.0, 3.0, 0.4, 1.08), ("wolves", 0.0, 2.1, 0.3, 1.25), ("play", 0.35, 4.0, 0, 1.3), ("shot", 0.2, 1.2, 0, 1.12),
       ("burst", 0.05, 1.6, 0, 1.2), ("boar", 0.15, 1.9, 0, 1.2), ("again", 0.0, 1.9, 0, 1.4), ("bear", 0.0, 3.4, 0, 1.2), ("dawn", 0.0, 3.0, 0, 1.25), ("home", 0.0, 2.5, 0.4, 1.0),
       ("title", 0.0, 3.6, 0.5, 1.0)]
AT, t = {}, 0.0
for c in CUT:
    AT[c[0]] = t - c[1]                    # time of second 0 of the clip
    t += c[2]
TOTAL = t


def at(clip, s):
    return AT[clip] + s


# file, from, to, when, words
VOICE = [("intro_1", 1.33, 5.05, 0.5, "Луна на месте, лес на месте, еды нет."),
         ("pet_1", 0, 4.08, at("cat", 0.15), "Мр-р. Это не удовольствие. Это предупреждение."),
         ("hall_1", 0, 4.72, at("hall", 0.2), "Замок внутри больше, чем снаружи. Уборка — тоже."),
         ("open_greenhouse_1", 1.58, 3.95, at("greenhouse", 0.25), "Если что-то тикает — не поливай."),
         ("open_library_1", 0, 3.85, at("library", -0.05), "Библиотека. Наконец-то есть где спать культурно."),
         ("gate_leave_1", 0, 3.3, at("bridge", 0.2), "Иди-иди. Я посторожу мост. Лёжа."),
         ("hint_hunt_1", 3.28, 5.52, at("play", 0.5), "Целься в звезду, а не в совесть."),
         ("again_1", 0, 0.8, at("again", 0.55), "Опять?"),
         ("hint_bear_1", 5.3, 7.55, at("bear", 0.45), "Вежливо подожди — и стреляй."),
         ("dawn_1", 0, 3.1, at("dawn", 0.35), "Рассвет. Я не плачу, это пыльца.")]
FIRE = [float(x) for x in os.environ.get("FIRE", "1.73,2.5").split(",")]       # her shots in the clip `play`
SHOVE = float(os.environ.get("SHOVE", "1.1"))
SFX = [("amb_forest", 0, 0.45), ("wolf_howl", 0.1, 0.25), ("purr", at("cat", 0), 0.6), ("gate", at("hall", -0.2), 0.35),
       *[("ignite", at("hall", 0.72 + i * 0.55), 0.5) for i in range(4)], ("room_lit", at("hall", 2.4), 0.5),
       ("brew", at("forge", 0.25), 0.7), ("cauldron_loop", at("forge", 0), 0.4), ("ignite", at("greenhouse", 0.37), 0.5), ("room_lit", at("greenhouse", 0.5), 0.3),
       ("page", at("library", 0.1), 0.5), ("gate", at("bridge", -0.2), 0.6), ("amb_forest", at("bridge", 0), 0.6), ("wolf_growl", at("wolves", 0.1), 0.8), ("wolf_howl", at("wolves", 0.6), 0.5),
       *[x for f in FIRE for x in (("shot_moon", at("play", f), 0.9), ("hit_weak", at("play", f + 0.06), 0.7), ("curse_lift", at("play", f + 0.2), 0.4))],
       ("shot_fire", at("shot", 0.57), 1.0), ("shot_burst", at("burst", 0.48), 0.8), ("explosion", at("burst", 0.52), 1.0),
       ("boar", at("boar", 0.2), 0.8), ("shove", at("boar", SHOVE), 1.0), ("hurt", at("boar", 1.85), 0.5), ("thud", at("again", 0.02), 0.8), ("fire_loop", at("again", 0.4), 0.4),
       ("bear_roar", at("bear", 0.05), 0.5), ("shot_moon", at("bear", 2.75), 1.0), ("hit_weak", at("bear", 2.8), 0.9), ("curse_lift", at("bear", 2.95), 0.6),
       ("dawn", at("dawn", -0.15), 0.6), ("amb_dawn", at("dawn", 0), 0.6), ("quest", at("title", 0.35), 0.5), ("purr", at("title", 0.6), 0.7), ("meow_1", at("title", 2.3), 0.6)]
# track, from second, when, until, fade in, fade out
MUSIC = [("castle_2", 5.0, 0.0, at("wolves", 0.6), 1.2, 1.2), ("fight_1", 0.0, at("play", 0.07), at("again", 0.02), 0.02, 0.04), ("fight_1", 15.1, at("bear", -0.1), at("dawn", 0.1), 0.05, 0.25),
         ("dawn_1", 11.9, at("dawn", -0.1), TOTAL, 0.15, 1.8)]


# ------------------------------------------------------------------ sound
def load(p):
    b = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "2", "-ar", str(R), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(b, np.float32).reshape(-1, 2).copy()


def put(mix, x, when, gain=1.0):
    a = int(when * R)
    if a < 0:
        x, a = x[-a:], 0
    n = min(len(x), len(mix) - a)
    if n > 0:
        mix[a:a + n] += x[:n] * gain


def ramp(x, i, o):
    n = len(x)
    e = np.minimum(1, np.arange(n) / max(1, i * R)) * np.minimum(1, (n - np.arange(n)) / max(1, o * R))
    return x * e[:, None]


def sound(path):
    n = int(TOTAL * R)
    voice, fx, music = np.zeros((n, 2), np.float32), np.zeros((n, 2), np.float32), np.zeros((n, 2), np.float32)
    duck = np.zeros(n, np.float32)
    for f, a, b, w, _ in VOICE:
        x = load(f"{ROOT}/assets/audio/voice/ru/{f}.mp3")[int(a * R):int(b * R)]
        put(voice, ramp(x, 0.02, 0.05), w, 1.35)
        duck[max(0, int((w - 0.1) * R)):int((w + b - a) * R)] = 1
    k = int(0.18 * R)
    duck = smooth(duck, k)
    ends = sorted(AT[c[0]] + c[1] + c[2] for c in CUT)
    for f, w, g in SFX:
        x = load(f"{ROOT}/assets/audio/sfx/{f}.ogg")
        if f.startswith("amb") or f.endswith("loop") or f == "purr":
            end = [e for e in ends if e > max(w, 0) + 0.3][0] + 0.25          # beds last as long as their clip
            x = np.tile(x, (int((end - w) * R / len(x)) + 1, 1))[:int((end - w) * R)]
            x = ramp(x, 0.2, 0.35)
        put(fx, x, w, g * 0.75)
    for f, a, w, e, i, o in MUSIC:
        x = load(f"{ROOT}/assets/audio/music/{f}.ogg")[int(a * R):int((a + e - w) * R)]
        put(music, ramp(x, i, o), w, 0.95)
    out = voice * 1.25 + fx * (1 - 0.35 * duck[:, None]) + music * (1 - 0.6 * duck[:, None])
    out = np.tanh(out * 0.9)
    raw = path + ".f32"
    out.astype(np.float32).tofile(raw)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(R), "-ac", "2", "-i", raw, "-af", f"loudnorm=I=-14:TP=-1.2:LRA=11,afade=t=out:st={TOTAL - 0.5}:d=0.5", "-ar", str(R), path], check=True)
    os.remove(raw)


def smooth(x, k):
    c = np.cumsum(np.concatenate([[0], np.pad(x, (k // 2, k - k // 2 - 1), mode="edge")]))
    return ((c[k:] - c[:-k]) / k).astype(np.float32)


# ------------------------------------------------------------------ picture
def font(n, s):
    return ImageFont.truetype(f"{ROOT}/assets/fonts/{n}.ttf", s)


def shadow_text(im, xy, text, f, color, alpha=1.0, spacing=0):
    lay = Image.new("RGBA", im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    w = sum(d.textlength(ch, font=f) + spacing for ch in text) - spacing if spacing else d.textlength(text, font=f)
    x, y = xy[0] - w / 2, xy[1]
    for pas in (0, 1):
        cx = x
        for ch in (text if spacing else [text]):
            if pas == 0:
                d.text((cx, y), ch, font=f, fill=(4, 4, 12, int(215 * alpha)), stroke_width=max(3, f.size // 16), stroke_fill=(4, 4, 12, int(170 * alpha)))
            else:
                d.text((cx, y), ch, font=f, fill=color + (int(255 * alpha),))
            cx += d.textlength(ch, font=f) + spacing
    return Image.alpha_composite(im.convert("RGBA"), lay).convert("RGB")


TITLE = Image.open(f"{ROOT}/assets/ui/title.jpg").convert("RGB")


def title(s):
    z = 1.0 + 0.035 * s / 3.6
    k = max(W * z / TITLE.width, H * z / TITLE.height)
    im = TITLE.resize((round(TITLE.width * k), round(TITLE.height * k)), Image.LANCZOS)
    x, y = (im.width - W) // 2, (im.height - H) // 2
    im = im.crop((x, y, x + W, y + H))
    a = np.asarray(im, np.float32) * np.linspace(0.42, 0.95, W, dtype=np.float32)[None, :, None]
    im = Image.fromarray(a.astype(np.uint8))
    f = lambda d: float(np.clip((s - d) / 0.4, 0, 1))
    im = shadow_text(im, (W * 0.36, 300), "MOONRIFLE", font("Forum-Regular", 190), GOLD, f(0.15), 10)
    im = shadow_text(im, (W * 0.36, 530), "Ведьма, ружьё и очень саркастичный кот", font("Philosopher-Regular", 46), TEXT, f(0.5))
    im = shadow_text(im, (W * 0.36, 650), "Играй бесплатно: браузер, Windows, Android", font("Philosopher-Bold", 42), TEXT, f(0.85))
    return shadow_text(im, (W * 0.36, 722), "maxims.top/moonrifle", font("Philosopher-Bold", 60), GOLD, f(1.05))


def frame(name, s, gamma):
    if name == "title":
        return title(s)
    n = len(os.listdir(f"{SRC}/{name}"))
    im = Image.open(f"{SRC}/{name}/{min(n, max(1, round(s * FPS) + 1)):04d}.jpg").convert("RGB")
    if gamma != 1.0:
        im = im.point([round(255 * (i / 255) ** (1 / gamma)) for i in range(256)] * 3)
    return im


def picture(i):
    t = i / FPS
    k = max(j for j, c in enumerate(CUT) if t >= AT[c[0]] + c[1] - 1e-6)
    name, a, _, mix, g = CUT[k]
    s = t - AT[name]
    im = frame(name, s, g)
    d = s - a
    if mix and d < mix:
        p = CUT[k - 1]
        im = Image.blend(frame(p[0], t - AT[p[0]], p[4]), im, d / mix)
    if name == "again" and d < 0.4:                              # she falls: black, then his face
        im = Image.blend(Image.new("RGB", im.size), im, max(0.0, (d - 0.25) / 0.15))
    if name == "bear" and s > 3.0:                               # the night breaks
        im = Image.blend(im, Image.new("RGB", im.size, (255, 236, 205)), min(1.0, (s - 3.0) / 0.38))
    if name == "dawn" and d < 0.8:
        im = Image.blend(Image.new("RGB", im.size, (255, 236, 205)), im, d / 0.8)
    if t < 0.8:
        im = Image.blend(Image.new("RGB", im.size), im, t / 0.8)
    if t > TOTAL - 0.4:
        im = Image.blend(im, Image.new("RGB", im.size), min(1.0, (t - TOTAL + 0.4) / 0.4))
    for _, a, b, w, words in VOICE:
        if w - 0.05 <= t < w + b - a + 0.15:
            e = min(1.0, (t - w + 0.05) / 0.15, (w + b - a + 0.15 - t) / 0.15)
            im = shadow_text(im, (W / 2, H - 128), words, font("Philosopher-Bold", 50), TEXT, max(0.0, e))
    return im


if __name__ == "__main__":
    n = round(TOTAL * FPS)
    print("%.1f s, %d frames" % (TOTAL, n), {c[0]: round(AT[c[0]] + c[1], 2) for c in CUT})
    if "--sheet" in sys.argv:
        sh = Image.new("RGB", (480 * 4, 270 * 9))
        for j in range(36):
            sh.paste(picture(int((j + 0.5) * n / 36)).resize((480, 270)), (j % 4 * 480, j // 4 * 270))
        sh.save(OUT); sys.exit()
    wav = OUT + ".wav"
    sound(wav)
    if "--sound" in sys.argv:
        sys.exit()
    from multiprocessing import Pool
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "slow", "-crf", "17",
                          "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-shortest", OUT], stdin=subprocess.PIPE)
    with Pool(4) as pool:
        for im in pool.imap(picture, range(n), 4):
            p.stdin.write(im.tobytes())
    p.stdin.close(); p.wait(); os.remove(wav)
