"""Adds or replaces lines of texts.json, felix_lines.json and lore.json from tools/text/*.py (python dictionaries, one file per place).
python tools/add_texts.py        A file sets T = {key: (ru, en)}, F = {group: [(ru, en), ...]}, L = {letter: (title ru, title en, ru, en)}, P = [(ru, en)] more pages of the book,
S = {line of a scene: (who, ru, en)}, LEO = {group: lines for Leo alone}."""
import glob, json, os
D = "assets/data/"
rd = lambda n: json.load(open(D + n, encoding="utf8"))


def wr(n, d):
    open(D + n, "w", encoding="utf8", newline="\n").write(json.dumps(d, ensure_ascii=False, indent=1))


t, f, l = rd("texts.json"), rd("felix_lines.json"), rd("lore.json")
l.setdefault("letters", {})
l["pages"] = l["pages"][:6]
leo = {}
for p in sorted(glob.glob("tools/text/*.py")):
    v = {}
    exec(open(p, encoding="utf8").read(), v)
    for k, (ru, en) in v.get("T", {}).items():
        t[k] = {"ru": ru, "en": en}
    for g, lines in v.get("F", {}).items():
        f[g] = [{"id": "%s_%d" % (g, i + 1), "ru": ru, "en": en} for i, (ru, en) in enumerate(lines)]
    for k, (who, ru, en) in v.get("S", {}).items():
        t[k] = {"who": who, "ru": ru, "en": en}
    leo.update(v.get("LEO", {}))
    for k, (a, b, ru, en) in v.get("L", {}).items():
        l["letters"][k] = {"title_ru": a, "title_en": b, "ru": ru, "en": en}
    l["pages"] += [{"ru": ru, "en": en} for ru, en in v.get("P", [])]
known = {x["id"]: x for g, lines in f.items() if not g.endswith("_leo") for x in lines}
for g, lines in leo.items():                  # what Felix says to Leo alone: own lines, and those of hers that fit him too
    f[g + "_leo"] = [known[x] if isinstance(x, str) else {"id": "%s_leo_%d" % (g, i + 1), "ru": x[0], "en": x[1]} for i, x in enumerate(lines)]
ids = [x["id"] for g, lines in f.items() for x in lines if not (g.endswith("_leo") and x["id"] in known)]
assert len(ids) == len(set(ids)), "two lines of Felix with one id"
wr("texts.json", t); wr("felix_lines.json", f); wr("lore.json", l)
print(len(t), "texts,", len(ids), "lines of Felix,", len(l["letters"]), "letters,", len(l["pages"]), "pages")
