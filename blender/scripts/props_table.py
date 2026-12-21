"""Rewrites the size tables in props_list.md from blender/*_stats.json (system Python)."""
import json
import os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
L = lambda f: json.load(open(os.path.join(ROOT, "blender", f)))
o = ["<!-- TABLES -->", "## Props (Tripo), `assets/props/<name>.gltf`", "",
     "| Name | Locations | W × D × H, m | Tris | Pivot | Collision | Lights | Flames |", "|---|---|---|---|---|---|---|---|"]
for n, s in L("props_stats.json").items():
    o.append("| %s | %s | %.2f × %.2f × %.2f | %d | %s | %s | %s | %s |" % (n, s["group"].replace(",", ", "), *s["size"], s["tris"], s["pivot"], s["col"], ", ".join(s["lights"]) or "–", s["flames"] or "–"))
o += ["", "## Castle kit and exterior (Blender), `assets/architecture/<name>.gltf`", "", "| Name | Location | W × D × H, m | Tris | Special nodes |", "|---|---|---|---|---|"]
for f, g in (("kit_stats.json", None), ("exterior_stats.json", "outside")):
    for n, s in L(f).items():
        o.append("| %s | %s | %.2f × %.2f × %.2f | %d | %s |" % (n, g or s["group"], *s["size"], s["tris"], ", ".join(s["nodes"]) or "–"))
p = os.path.join(ROOT, "props_list.md")
t = open(p, encoding="utf-8").read().split("<!-- TABLES -->")[0]
open(p, "w", encoding="utf-8", newline="\n").write(t + "\n".join(o) + "\n")
