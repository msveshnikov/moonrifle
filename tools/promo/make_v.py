#!/usr/bin/env python3
"""Cuts the vertical trailer (9:16, English) from the clips of promo_v.gd: make_v.py <folder of the clips> <out.mp4> [--sheet | --sound | --at=<second>]
The cuts lie on the beats of boss_2 (150 a minute, 0.4 s): the fight begins on one of its strong bars, her last shot falls on its last chord."""
import functools, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make as M

SRC, OUT = sys.argv[1], sys.argv[2]
ROOT, FPS, W, H, R = M.ROOT, 30, 1080, 1920, 48000
GOLD, TEXT, CORAL = (246, 206, 122), (250, 246, 238), (255, 150, 132)

# when, clip, first second of it, gamma, zoom that springs back at the cut
CUT = [(0.0, "moon", 0.0, 1.0, 0), (3.9, "castle", 0.0, 1.15, .10), (5.9, "bridge", 0.0, 1.0, 0),
       (8.8, "play", 0.0, 1.3, .12), (12.0, "wolves", 0.0, 1.15, .06), (13.2, "shot", 0.0, 1.1, .10), (14.0, "burst", 0.2, 1.1, .10),
       (14.8, "leshy", 0.26, 1.1, .12), (16.0, "mire", 0.25, 1.1, .12), (17.2, "knight", 0.4, 1.1, .12),
       (18.4, "cat", 0.0, 1.1, 0),
       (22.4, "hall", 0.0, 1.0, .10), (24.0, "forge", 0.1, 1.0, .08), (24.8, "greenhouse", 0.2, 1.05, .08), (25.6, "library", 0.2, 1.05, .08), (26.4, "observatory", 0.2, 1.05, .08),
       (27.2, "leo", 0.5, 1.05, .10), (28.8, "combo", 0.0, 1.15, .10), (30.4, "pair", 0.0, 1.05, .10),
       (32.0, "shooter", 0.0, 1.05, .08), (33.2, "beam", 0.0, 1.15, .08), (35.2, "darkness", 0.1, 1.25, .12), (36.4, "face", 0.0, 1.0, 0), (37.6, "final", 0.0, 1.0, .06),
       (38.9, "dawn", 0.0, 1.0, 0), (42.3, "home", 0.0, 1.0, 0)]
TOTAL = 47.4
MIX = {"bridge": 0.3, "home": 0.4}                         # dissolves; everything else is a hard cut
HIT = 38.4                                                 # her last shot
SHAKE = [(3.9, 14, .35), (8.8, 12, .3), (10.43, 16, .3), (13.6, 14, .25), (14.2, 26, .45), (15.6, 34, .45), (16.05, 16, .5), (18.2, 20, .2), (27.25, 12, .3),
         (28.9, 9, .18), (29.3, 9, .18), (29.65, 14, .25), (34.8, 24, .4), (HIT, 26, .5)]

# file, from, to, when, speaker, words
VOICE = [("lore_2", 0, 2.45, 0.35, "Felix", "The rifle's first owner\nshot at the moon."), ("lore_2", 2.70, 3.60, 3.0, "Felix", "And hit it."), ("lore_2", 3.86, 5.62, 4.15, "Felix", "It's been dark\never since."),
         ("gate_leave_1", 0, .56, 6.0, "Felix", "Go on."), ("gate_leave_1", .70, 1.80, 6.62, "Felix", "I'll guard the bridge."), ("gate_leave_1", 2.12, 2.95, 7.95, "Felix", "Lying down."),
         ("gate_leave_3", 0, .88, 9.15, "Felix", "Shoot once."), ("gate_leave_3", 1.04, 3.40, 10.75, "Felix", "Shooting twice is for\npeople who missed."),
         ("again_4", 0, 1.52, 18.75, "Felix", "Nine lives are my thing."), ("again_4", 1.70, 3.34, 20.5, "Felix", "You seem to have\na subscription."),
         ("hall_1", 0, 1.98, 22.6, "Felix", "The castle is bigger\non the inside."), ("hall_1", 2.24, 3.48, 24.85, "Felix", "So is the cleaning."),
         ("pair_2", 0, 2.96, 28.7, "Felix", "Now there are two of you\nand the same amount of fish."),
         ("hint_shooter_1", 0, 1.54, 32.05, "Felix", "If you can see the red beam,"), ("hint_shooter_1", 1.68, 3.62, 33.65, "Felix", "you should be behind\na stone already."),
         ("s_m_4", 0, 1.18, 36.45, "Selena", "Get away from her."),
         ("dawn_1", 0, .70, 39.35, "Felix", "Dawn."), ("dawn_1", .98, 3.22, 40.25, "Felix", "I'm not crying,\nit's the pollen.")]
# from, to, big words
BIG = [(8.8, 11.9, "ONE\nPERFECT SHOT"), (12.0, 14.7, "15 KINDS\nOF BEASTS"), (14.8, 17.1, "4 BOSSES"), (22.4, 27.1, "A CASTLE\nTO WAKE UP"), (27.2, 31.9, "SOLO\nOR CO-OP")]

SFX = [("amb_forest", 0, .35), ("crust", 3.86, .8), ("explosion", 3.88, .55), ("boss_wakes", 3.9, .45), ("wolf_howl", 4.6, .2), ("gate", 5.75, .5), ("amb_forest", 5.9, .3), ("purr", 7.5, .5),
       ("slam", 8.8, .9), ("shot_moon", 10.42, 1.1), ("hit_weak", 10.47, .9), ("curse_lift", 10.6, .5),
       ("wolf_growl", 11.95, .8), ("wolf_attack_1", 12.75, 1.0), ("wolf_attack_3", 12.95, .7), ("shot_fire", 13.6, 1.1), ("shot_burst", 14.12, .7), ("explosion", 14.2, 1.1),
       ("boss_roar", 14.8, .7), ("slam", 15.58, 1.2), ("splash", 16.0, 1.0), ("boss_roar", 16.35, .65), ("knight_1", 17.25, .8), ("swing_heavy", 17.95, 1.0), ("thud", 18.4, 1.1), ("hurt", 18.33, .7),
       ("fire_loop", 18.7, .35), ("purr", 18.6, .35), ("slam", 22.4, .6), *[("ignite", 22.55 + i * .3, .6) for i in range(4)], ("brew", 24.0, .7), ("cauldron_loop", 24.0, .4), ("fountain_loop", 24.8, .5), ("page", 25.6, .7), ("room_lit", 26.4, .5),
       ("shield_up", 27.2, .8), ("shot_moon", 27.22, .9), ("sword_charged", 27.27, 1.0), ("swing_1", 28.86, .9), ("sword_body", 29.0, .9), ("swing_2", 29.2, .9), ("sword_body", 29.36, .9), ("swing_3", 29.55, 1.0), ("sword_heavy", 29.75, 1.0), ("curse_lift", 30.2, .6),
       ("raise", 30.4, .6), ("shooter", 32.0, .6), ("shot_boss", 34.8, 1.2), ("explosion", 34.84, .5), ("darkness", 35.2, .9), ("wail", 35.3, .5), ("recharge", 37.6, .7),
       ("shot_moon", HIT, 1.3), ("explosion", HIT, .8), ("dawn", 38.8, .7), ("amb_dawn", 38.9, .7), ("quest", 42.75, .5), ("purr", 44.0, .5), ("meow_1", 46.2, .7)]
# track, from second, when, until, gain, fade in, fade out
MUSIC = [("menu_1", 0.0, 0.0, 8.85, 1.15, .4, .08), ("boss_2", 73.71, 8.8, 18.42, .95, .005, .04), ("boss_2", 100.11, 22.4, 39.9, .95, .005, 1.1), ("dawn_1", 12.05, 39.0, TOTAL, 1.0, .1, 1.6)]
MUFFLED = [(36.35, 37.6)]                                  # the music goes behind a door for her words


# ------------------------------------------------------------------ sound
def low(x, hz):
    X = np.fft.rfft(x, axis=0); f = np.fft.rfftfreq(len(x), 1 / R)
    return np.fft.irfft(X / (1 + (f[:, None] / hz) ** 4), len(x), axis=0).astype(np.float32)


def sound(path):
    n = int(TOTAL * R)
    voice, fx, music = (np.zeros((n, 2), np.float32) for _ in range(3))
    duck = np.zeros(n, np.float32)
    for f, a, b, w, who, _ in VOICE:
        x = M.load(f"{ROOT}/assets/audio/voice/en/{f}.mp3")[int(a * R):int(b * R)]
        x = M.ramp(x, .012, .05); x = x * (.13 / max(.02, float(np.sqrt((x ** 2).mean()))))     # all lines equally loud
        M.put(voice, x, w)
        duck[max(0, int((w - .06) * R)):int((w + b - a) * R)] = 1
    duck = M.smooth(duck, int(.14 * R))
    ends = [c[0] for c in CUT[1:]] + [TOTAL]
    for f, w, g in SFX:
        x = M.load(f"{ROOT}/assets/audio/sfx/{f}.ogg")
        if f.startswith("amb") or f.endswith("loop") or f == "purr":
            end = min(TOTAL, [e for e in ends if e > w + .3][0] + .2)
            x = np.tile(x, (int((end - w) * R / len(x)) + 1, 1))[:int((end - w) * R)]
            x = M.ramp(x, .15, .3)
        M.put(fx, x, w, g * .7)
    for f, a, w, e, g, i, o in MUSIC:
        M.put(music, M.ramp(M.load(f"{ROOT}/assets/audio/music/{f}.ogg")[int(a * R):int((a + e - w) * R)], i, o), w, g)
    for a, b in MUFFLED:
        s = slice(int(a * R), int(b * R)); m = M.ramp(np.ones((s.stop - s.start, 1), np.float32), .06, .01)
        music[s] = music[s] * (1 - m) + low(music, 320)[s] * .75 * m
    out = voice * 1.15 + fx * (1 - .35 * duck[:, None]) * 1.05 + music * (1 - .48 * duck[:, None]) * 1.05
    out = np.tanh(out * .72)
    raw = path + ".f32"; out.astype(np.float32).tofile(raw)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(R), "-ac", "2", "-i", raw, "-af", f"loudnorm=I=-14:TP=-1.2:LRA=11,afade=t=out:st={TOTAL - .4}:d=0.4", "-ar", str(R), path], check=True)
    os.remove(raw)


# ------------------------------------------------------------------ picture
@functools.lru_cache(64)
def words(text, face, size, color, spacing=0, name=""):
    """The words on glass, as large as the picture is wide: outline, soft shadow, letters."""
    f = M.font(face, size); lines = text.split("\n"); lh = int(size * 1.16); top = 70 if name else 0
    im = Image.new("RGBA", (W, lh * len(lines) + size + top)); sh = Image.new("RGBA", im.size)
    from PIL import ImageFilter
    for lay, pas in ((sh, 0), (im, 1)):
        d = ImageDraw.Draw(lay)
        rows = [(l, f, spacing, size // 4 + top + i * lh, color) for i, l in enumerate(lines)]
        if name:
            rows.insert(0, (name.upper(), M.font("Philosopher-Bold", 40), 6, size // 4, GOLD if name == "Felix" else CORAL))
        for l, ft, sp, y, col in rows:
            w = sum(d.textlength(c, font=ft) + sp for c in l) - sp; x = (W - w) / 2
            if not sp:
                x = (W - d.textlength(l, font=ft)) / 2
            for c in (l if sp else [l]):
                if pas == 0:
                    d.text((x, y + 4), c, font=ft, fill=(0, 0, 8, 255), stroke_width=10, stroke_fill=(0, 0, 8, 255))
                else:
                    d.text((x, y), c, font=ft, fill=col + (255,), stroke_width=max(3, ft.size // 18), stroke_fill=(10, 8, 22, 255))
                x += d.textlength(c, font=ft) + sp
    return Image.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)), im)


def lay(im, w, cx, cy, alpha, scale=1.0):
    if alpha <= 0.01:
        return
    if abs(scale - 1) > .003:
        w = w.resize((round(w.width * scale), round(w.height * scale)), Image.BICUBIC)
    a = w.getchannel("A")
    if alpha < .99:
        a = a.point(lambda v: int(v * alpha))
    im.paste(w.convert("RGB"), (round(cx - w.width / 2), round(cy - w.height / 2)), a)


VIG = None
def vignette(im, power):
    global VIG
    if VIG is None:
        y, x = np.mgrid[-1:1:H * 1j, -1:1:W * 1j]
        VIG = np.clip((x ** 2 * .55 + y ** 2 * .75) - .35, 0, 1)
    return Image.composite(Image.new("RGB", im.size, (4, 3, 14)), im, Image.fromarray((VIG * 255 * power).astype(np.uint8)))


def frame(name, s, gamma):
    n = len(os.listdir(f"{SRC}/{name}"))
    im = Image.open(f"{SRC}/{name}/{min(n, max(1, round(s * FPS) + 1)):04d}.jpg").convert("RGB")
    if im.size != (W, H):
        im = im.resize((W, H), Image.LANCZOS)
    return im.point([round(255 * (i / 255) ** (1 / gamma)) for i in range(256)] * 3) if gamma != 1 else im


def ease(k):
    k = min(1.0, max(0.0, k)); return 1 - (1 - k) ** 3


def white(im, k, col=(255, 240, 214)):
    return Image.blend(im, Image.new("RGB", im.size, col), min(1.0, max(0.0, k)))


def picture(i):
    t = i / FPS + 1e-6
    k = max(j for j, c in enumerate(CUT) if t >= c[0])
    at, name, a, g, zoom = CUT[k]
    d = t - at
    im = frame(name, a + d, g)
    if name in MIX and d < MIX[name]:
        p = CUT[k - 1]; im = Image.blend(frame(p[1], p[2] + t - p[0], p[3]), im, d / MIX[name])
    # the camera of the edit: springs back from the cut, trembles after a blow
    z = 1 + zoom * (1 - ease(d / .3)); dx = dy = 0.0
    for w, amp, dur in SHAKE:
        if w <= t < w + dur:
            e = amp * (1 - (t - w) / dur) ** 1.5
            dx += e * np.sin(i * 2.9 + w); dy += e * np.cos(i * 3.7 + w * 2); z = max(z, 1 + 2.4 * amp / W)
    if z > 1.001:
        w2, h2 = W / z, H / z; cx, cy = W / 2 + dx, H / 2 + dy
        cx = min(W - w2 / 2, max(w2 / 2, cx)); cy = min(H - h2 / 2, max(h2 / 2, cy))
        im = im.resize((W, H), Image.BICUBIC, (cx - w2 / 2, cy - h2 / 2, cx + w2 / 2, cy + h2 / 2))
    if name != "home":
        im = vignette(im, .55 if name != "dawn" else .25)
    if name == "castle":
        im = white(im, .85 - d / .28, (225, 235, 255))
    if name == "play":
        im = white(im, .7 - d / .2, (255, 255, 255))
    if name == "knight" and d > 1.08:                      # it hits: black
        im = white(im, (d - 1.08) / .07, (90, 0, 0) if d < 1.13 else (0, 0, 0))
    if name == "cat":
        im = white(im, 1 - (d - .12) / .25, (0, 0, 0))
    if name == "hall":
        im = white(im, .5 - d / .25)
    if name == "final" and t > HIT:
        im = white(im, .25 + (t - HIT) / .22, (235, 244, 255))
    if name == "dawn":
        im = white(im, 1 - d / .9)
    if t < .35:
        im = white(im, 1 - (t + .12) / .35, (0, 0, 0))
    # the big words
    for a0, b0, s in BIG:
        if a0 <= t < b0:
            q = ease((t - a0) / .28); out = min(1.0, (b0 - t) / .15)
            size = 128 if max(map(len, s.split("\n"))) <= 10 else 112
            lay(im, words(s, "Forum-Regular", size, GOLD, 6), W / 2, 400, q * out, 1.35 - .35 * q + .012 * (t - a0))
    # what they say
    for _, a0, b0, w, who, s in VOICE:
        if w - .03 <= t < w + b0 - a0 + .12:
            q = ease((t - w + .03) / .14); out = min(1.0, (w + b0 - a0 + .12 - t) / .1)
            lay(im, words(s, "Philosopher-Bold", 68, TEXT, 0, who), W / 2, 1400, min(q, out), .9 + .1 * q)
    if name == "home":
        shade = Image.fromarray((np.clip(np.linspace(1.15, -.75, H), 0, 1)[:, None].repeat(W, 1) * 255 * .6 * ease((d - .3) / .6)).astype(np.uint8))
        im = Image.composite(Image.new("RGB", im.size, (20, 14, 40)), im, shade)
        f = lambda w: ease((d - w) / .4)
        lay(im, words("MOONRIFLE", "Forum-Regular", 168, GOLD, 8), W / 2, 380, f(.45), 1.3 - .3 * f(.45) + .006 * d)
        lay(im, words("A witch, a rifle\nand a very sarcastic cat", "Philosopher-Regular", 58, TEXT), W / 2, 590, f(.9))
        lay(im, words("PLAY FREE IN YOUR BROWSER", "Philosopher-Bold", 58, TEXT, 1), W / 2, 830, f(1.4))
        lay(im, words("maxims.top/moonrifle", "Philosopher-Bold", 82, GOLD), W / 2, 930, f(1.6), 1.15 - .15 * f(1.6) + .012 * np.sin(max(0, d - 2.2) * 3.2))
        lay(im, words("Windows, Android, no ads", "Philosopher-Regular", 48, TEXT), W / 2, 1035, f(1.9))
    if t > TOTAL - .3:
        im = white(im, (t - TOTAL + .3) / .3, (0, 0, 0))
    return im


if __name__ == "__main__":
    n = round(TOTAL * FPS)
    one = [a[5:] for a in sys.argv if a.startswith("--at=")]
    if one:
        picture(int(float(one[0]) * FPS)).save(OUT); sys.exit()
    from multiprocessing import Pool
    if "--sheet" in sys.argv:                              # four pictures of every second and a half
        ts = [x for x in np.arange(.25, TOTAL, .8)]
        with Pool(4) as pool:
            ps = [p.resize((216, 384)) for p in pool.map(picture, [int(x * FPS) for x in ts])]
        sh = Image.new("RGB", (216 * 10, 384 * ((len(ps) + 9) // 10)))
        for j, p in enumerate(ps):
            ImageDraw.Draw(p).text((4, 4), "%.2f" % ts[j], fill="white"); sh.paste(p, (j % 10 * 216, j // 10 * 384))
        sh.save(OUT); sys.exit()
    wav = OUT + ".wav"
    sound(wav)
    if "--sound" in sys.argv:
        sys.exit()
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-vf", "scale=out_color_matrix=bt709",
                          "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-shortest", OUT], stdin=subprocess.PIPE)
    with Pool(4) as pool:
        for im in pool.imap(picture, range(n), 4):
            p.stdin.write(im.tobytes())
    p.stdin.close(); p.wait(); os.remove(wav)
