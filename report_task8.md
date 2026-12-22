# Task 8: beasts, bosses, the mother and the things of the new places

## Built
- **Eight beasts** (11 to 15 thousand triangles, 18 to 35 bones), each with idle, walk, run or fly, attack, hurt, death and moves of its own: stag (charge), lynx (pounce), owl (dive, screech), drowned man (rises, holds),
  giant toad (tongue, leap), crawler (burrows, comes up), stone knight (statue, wakes), shade (melts, appears). Weak spot, curse, what the dawn does to them, numbers in `creatures.json`.
- **Four bosses** (28 to 33 thousand triangles): Leshy, Mother Mire, the First Shooter with his moon gun, the darkness with six arms. Three phases each in `bosses.json`: hits, weak spots, when they open, plates, attacks with
  wind-up, reach and damage.
- **Crust** of fourteen plates as a mesh of its own, worn by every new beast and boss that has sockets for it, and by the wolves, foxes and boars of task 7. It bursts into its plates.
- **The mother,** awake and asleep (closed eyes, a blanket made from her body), with clips for sleeping, waking, sitting up, opening her arms and holding somebody.
- **30 props and 9 kit parts** for the thicket, the swamp, the Heart, the observatory, the armoury, alchemy, the gallery and the mother's room, **six portraits** that wake up, will-o'-wisps.
- **For task 9:** what to put on the wire is in [docs/protocol.md](docs/protocol.md); lists in [characters_list.md](characters_list.md) and [props_list.md](props_list.md).

## Pictures
`renders/previews/stage2/`: `beasts.jpg`, `bosses.jpg`, `mother.jpg` (next to the concept art of her room), `thicket.jpg`, `swamp.jpg`, `heart.jpg`, `observatory.jpg`, `rooms.jpg`. All scenes are Godot screenshots, the single props Blender renders.

## Checked
- **In Godot, both renderers, by eye:** every beast and boss in three poses, all phases of the bosses, crust whole and broken, the dawn look, tongue, wisps, the mother with her children and in bed, portraits asleep and awake, eight
  example scenes of the new places.
- **By numbers:** every clip exists and moves; walking feet slide less than 7 cm a step (drowned man 12, Leshy 10, hops of the toad 15); every weak spot sits on the skin and is found again by `weak_at` in each phase, every socket of a shell exists; walking heights and collisions of boardwalk,
  ramp, dais, ritual circle, root bridge, stone gate, ruin arch, bed and giant tree.
- **Clips as strips of frames in Blender,** by eye.
- **The old game:** `autotest.sh` passed (121 checks), `autotest.sh leo` passed (95). The seven old beasts look as before on both renderers.
  `coop_test.sh` **failed on the first run and passed on the last one, with the same code.** The part on the bad line ran six times in all: twice one step failed, a different one each time, four times it passed. The last commit before this
  task passed that part three times out of three. So the failures look like chance (see `issues.md`), but it is not proven that they are older than this task.

## Not done, not checked
- **No concept art** for the thicket, the swamp, the Heart and the observatory. The built-in browser refused ChatGPT. Ready prompts for Gemini: [concept/PROMPTS_todo.md](concept/PROMPTS_todo.md). The models follow the design text.
- **Nothing here can be played yet.** The new beasts stand in no level, `beast.gd` does not know their new moves, no code runs the phases. Damage, speeds and wind-ups are first guesses that no fight has tested.
- **No phone was used.** Only the budgets were kept.
- **No sounds and voices** for anything new.
- Moving pictures were judged from single frames, nobody has watched the clips run.
- The effects of boss attacks (rings, walls of roots, moon rain) are numbers and clips only; task 9 draws them.

More in `issues.md` (task 8), choices in `decisions.md`.
