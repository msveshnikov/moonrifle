# Task 10: the whole game — release 1.0

## Mode: fully autonomous
No questions; append choices to `decisions.md`, problems to `issues.md`, finish with the report file, never stop early. Load the
`game-pipeline` skill first. Read `Moonrifle — stage 2.md` (the design, binding), `decisions.md`, `issues.md` and the latest reports.
Look at rendered pictures of everything you make. Other limits: no signed Tripo URLs or secrets in files; 3D MSAA off on
Android only, also in every SubViewport; old saves must keep loading; the single-player game must keep passing `tools/autotest.sh`.
All text and speech in Russian and English. Check Russian stress in speech as in task 5.

## Steps
1. Finish and balance the fights of the new beasts and the four bosses, which task 9 made work, alone and for two. Every boss can be beaten
   by Selena alone, Leo alone and by the pair.
2. Pierce charge, moon shards, sword and jacket upgrades, new recipes and loot; the quest chain with markers for all rings.
3. Story from the design: portraits, letters, lore pages, Felix lines, short in-engine scenes that can be skipped, finale, credits,
   free play after it, new game as Leo.
4. Length: a first playthrough of 2–3 hours. Extend the economy simulation to the whole game, and measure the time per ring with bots
   slowed to human speed. No grinding: if a stretch only repeats, add an event or cut the price.
5. Music for each new place and boss (Suno), voice for new Felix lines and, if the plan allows, the mother (ElevenLabs), sounds.
   Keep CREDITS.md exact.
6. Performance settings and texture sizes for phones, download size of the web build, loading screens.
7. Bots play the whole game alone and as a pair, from a new save and from a 0.2 save. Tour and contact sheet.
8. Ship 1.0: builds, deploy, push, GitHub release, README with new pictures.

## Result
Version 1.0 online, `report_task10.md` with the measured length, and a list of what people must check by hand.
