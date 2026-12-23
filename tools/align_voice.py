"""Finds the lines of the game in one long take without word times: pauses against the length of the phrases (dynamic programming).
python tools/align_voice.py take.mp3 ru key key ...   prints key@start-end for tools/cut_voice.py"""
import json, re, subprocess, sys
take, lang, keys = sys.argv[1], sys.argv[2], sys.argv[3:]
lines = {}
def walk(o):
    if isinstance(o, dict):
        if "ru" in o and "id" in o: lines[o["id"]] = o[lang]
        else: [walk(x) for x in o.values()]
    elif isinstance(o, list): [walk(x) for x in o]
walk(json.load(open("assets/data/felix_lines.json", encoding="utf8")))
lines |= {k: v[lang] for k, v in json.load(open("assets/data/texts.json", encoding="utf8")).items() if k in keys}
r = subprocess.run(["ffmpeg", "-hide_banner", "-i", take, "-af", "silencedetect=n=-36dB:d=0.13", "-f", "null", "-"], capture_output=True, text=True, errors="replace").stderr
h, m, s = re.search(r"Duration: (\d+):(\d+):([\d.]+)", r).groups()
end = int(h) * 3600 + int(m) * 60 + float(s)
st = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", r)]; en = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", r)]
P, at = [], 0.0
for i, a in enumerate(st):
    if a - at > 0.05: P.append((at, a))
    at = en[i] if i < len(en) else end
if end - at > 0.05: P.append((at, end))
F = []                                                   # (length in letters, line, last of the line, last of a sentence)
for k in keys:
    ph = [x for x in re.findall(r"[^.,:;?!—…]+[.,:;?!—…]*", lines[k]) if re.search(r"\w", x)]
    F += [(len(re.sub(r"\W", "", x)) + 1.5, k, i == len(ph) - 1, bool(re.search(r"[.?!…]\s*$", x))) for i, x in enumerate(ph)]
rate = sum(b - a for a, b in P) / sum(f[0] for f in F)
INF = 1e9; best = {(0, 0): (0.0, None)}
for i in range(len(F) + 1):
    for j in range(len(P) + 1):
        if (i, j) not in best: continue
        c0 = best[(i, j)][0]
        for m in range(1, 7):
            for n in range(1, 7):
                if (m > 1 and n > 1) or i + m > len(F) or j + n > len(P): continue
                d = sum(b - a for a, b in P[j:j + n]); w = sum(f[0] for f in F[i:i + m]) * rate
                c = (d - w) ** 2 / (0.15 + w * 0.25)
                for x in range(i, i + m - 1): c += 3.0 if F[x][2] else (0.5 if F[x][3] else 0.05)     # a pause is missing where one belongs
                for x in range(j, j + n - 1): c += 0.1 + 3.0 * (P[x + 1][0] - P[x][1])                 # a pause where none belongs
                if j + n < len(P):                                                                    # long pauses belong between lines
                    g = P[j + n][0] - P[j + n - 1][1]; c += 0.6 * abs(g - (0.42 if F[i + m - 1][3] else 0.2))
                k = (i + m, j + n)
                if k not in best or c0 + c < best[k][0]: best[k] = (c0 + c, (i, j))
k = (len(F), len(P)); print("cost %.2f" % best[k][0], len(P), "parts", len(F), "phrases", "%.3f s a letter" % rate, file=sys.stderr)
path = []
while best[k][1] is not None: path.append((best[k][1], k)); k = best[k][1]
a0, out = {}, {}
for (i, j), (i2, j2) in reversed(path):
    a0.setdefault(F[i][1], P[j][0]); out[F[i2 - 1][1]] = P[j2 - 1][1]
    if len({F[x][1] for x in range(i, i2)}) > 1: print("two lines without a pause:", [F[x][1] for x in range(i, i2)], file=sys.stderr)
for q in keys:
    n = len(re.sub(r"\W", "", lines[q])); d = out[q] - a0[q]
    print(f"{q}@{a0[q]:.2f}-{out[q]:.2f}", end=" "); print(f"{q:22} {d:.2f} s  {d / n:.3f} s a letter", file=sys.stderr)
