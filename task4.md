# Task 4: Population and effects — Moonrifle, stage 1

## Mode: fully autonomous
(same rules as task1.md: no questions, decisions.md, issues.md, never stop early, report_task4.md, look at renders)

## Steps
1. **Felix**: posts per level (gate on the bridge parapet, beside the bed, on the forge stairs, on a pile of books
   in the library); behaviour per post (sit, idle, walk a short loop, follow Selena a few metres in the hall).
   He never goes outside the gate.
2. **Cursed beasts** in `outside`: spawn zones and counts for ring 1 — near the gate: hare ×3, squirrel ×2,
   hedgehog ×2 (mostly flee/skittish, attack only when cornered); mid: fox ×3, wolf ×3 (pack of 2–3, circle and
   lunge); far: boar ×2 (charge), bear ×1 (slow, heavy, the ring's "mini-boss"). Respawn rules (a zone refills
   after N minutes or after returning from the castle). Curse strength per zone (deeper = stronger: deer-like
   calm near the edge, aggressive deeper — the design doc rule).
3. **Trophies** per kind (fang, pelt tuft, crimson crystal, bristle, quill, glowing acorn...) and drop tables; what
   each crafts (moon essence, fire essence, burst essence) — write assets/data/loot.json.
4. **Effects** as data for Godot particles: crimson mist in the forest (thicker near ring 2), drifting embers and
   moon motes, smoke/sparks on cursed beasts, fireflies at dawn, cauldron bubbles and steam, anvil rune sparks,
   candle and torch flames, moonbeams through windows, the moat's mist, the "room lights up" sweep.
5. Check every level in every preset against the art; fix style mismatches.
6. Export `assets/levels/<id>_population.json` (who/what, marker, facing, behaviour, schedule/trigger, fx) and
   describe the structure in README.md.

## Result
Population JSONs, loot.json, renders, README section, report_task4.md. Commit.
