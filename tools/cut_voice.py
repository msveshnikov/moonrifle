"""Cuts one long take of speech into the lines of the game.
python tools/cut_voice.py take.mp3 ru key:parts key:parts ...
python tools/cut_voice.py take.mp3 ru key@start-end ...      by the word times of ElevenLabs (flow run status -> words)
A line is a number of sentences ("parts"): pauses longer than GAP divide the take. Levelled to -18 LUFS, mono mp3, like the lines of task 5."""
import re, subprocess, sys, os
take, lang, keys = sys.argv[1], sys.argv[2], [a.split(":") for a in sys.argv[3:] if ":" in a]
times = [(a.split("@")[0], tuple(float(x) for x in a.split("@")[1].split("-"))) for a in sys.argv[3:] if "@" in a]
db, gap = -38, 0.3
for a in sys.argv[3:]:
    if a.startswith("db="): db = float(a[3:])
    if a.startswith("gap="): gap = float(a[4:])
r = subprocess.run(["ffmpeg", "-hide_banner", "-i", take, "-af", f"silencedetect=n={db}dB:d={gap}", "-f", "null", "-"], capture_output=True, text=True, errors="replace").stderr
h, m, s = re.search(r"Duration: (\d+):(\d+):([\d.]+)", r).groups()
end = int(h) * 3600 + int(m) * 60 + float(s)
st = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", r)]
en = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", r)]
parts, at = [], 0.0
for i, a in enumerate(st):
    if a - at > 0.12: parts.append((at, a))
    at = en[i] if i < len(en) else end
if end - at > 0.12: parts.append((at, end))
print(len(parts), "parts:", " ".join(f"{a:.2f}-{b:.2f}" for a, b in parts))
need = sum(int(n) for _, n in keys)
if keys and need != len(parts): sys.exit(f"the lines need {need} parts")
i = 0
for k, n in keys + times:
    if isinstance(n, tuple):
        a, b = max(n[0] - 0.05, 0), min(n[1] + 0.12, end)
        j = times.index((k, n))
        if j + 1 < len(times): b = min(b, times[j + 1][1][0] - 0.03)
    else:
        a, b = max(parts[i][0] - 0.06, 0), min(parts[i + int(n) - 1][1] + 0.16, end)
        i += int(n)
    out = f"assets/audio/voice/{lang}/{k}.mp3"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a:.3f}", "-to", f"{b:.3f}", "-i", take, "-af",
        f"afade=t=in:d=0.03,areverse,afade=t=in:d=0.1,areverse,loudnorm=I=-18:TP=-2:LRA=7", "-ac", "1", "-ar", "44100", "-b:a", "96k", out], check=True)
    print(f"{k} {b - a:.2f} s")
