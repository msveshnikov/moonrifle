# Moonrifle — concept art and tasks

Исходный диздок: артефакт «Moonrifle — диздок» (claude.ai/artifact/3V42ZSgbYwKgj2YCzrwKLt). Этот файл — его
рабочая версия для пайплайна: стиль-блок, промпты концепт-артов, объём этапа 1, список ассетов и задачи task1–task5.

## Pitch

3D-экшен от третьего лица (метроидвания с компактным миром). Рыжеволосая волшебница **Селена** с длинным магическим
ружьём живёт одна с чёрным котом **Феликсом** в огромном мрачном замке, где внутри больше, чем снаружи. Над лесом
вечная ночь. Она выходит через ворота и мост через ров в проклятый лес, охотится на порченых зверей (у каждого
светящееся слабое место — попадание убивает с одного выстрела), собирает трофеи, в подвальной алхимической кузне
варит эссенцию и заряжает пули, открывает новые комнаты замка и с новыми зарядами идёт в следующее кольцо леса.
Зачищенное кольцо встречает рассвет. Смерть — пробуждение в своей кровати, кот рядом: «Опять?».

Камера: за спиной, при прицеливании — через плечо, ближе, время замедляется. Платформы: ПК (мышь), телефон
(экранный стик + гироскоп), ТВ с геймпадом. Godot 4.8, Mobile renderer (Compatibility в вебе).

## Style block (в начало КАЖДОГО промпта картинки)

```
Game concept art, stylized dark fantasy, hand-painted textures with soft painterly shading, slightly exaggerated
chunky proportions, moody but beautiful, no photorealism, no chibi cartoon, no text, no watermark.
Eternal moonlit night over a cursed forest. Consistent palette: deep indigo night sky, cold silver-blue moonlight,
warm amber candle and torch light, ginger orange accents, dark mossy green, cursed crimson glow.
Moonlight rim light against warm firelight pools, readable silhouettes, three-quarter view from slightly above, 16:9.
```

Для Tripo (модели) — короткий стиль-хвост в каждом промпте:
`stylized dark fantasy game asset, hand-painted look, chunky readable shapes, single object, no base, no pedestal`.

## Mood add-ons

- **Ночь (по умолчанию):** `Night, huge full moon, cold blue moonlight, deep shadows, warm light pools from candles and torches.`
- **Проклятое кольцо:** `Cursed: thin crimson mist between trees, faint red sparks, twisted dead branches.`
- **Рассвет (кольцо зачищено):** `First dawn after endless night: pale pink-gold sky on the horizon, mist turning gold, the forest calm and alive.`
- **Тёмная комната (ещё не освещена):** `The room is dark and abandoned, only thin moonbeams through narrow windows, cobwebs, cold candles.`

## Концепт-арты — бюджет 6–8 картинок

ChatGPT больше не безлимитный: заказываем только то, что реально ведёт моделирование. Порядок важен — первая
картинка задаёт стиль, остальные идут с ней как с референсом («keep exactly the same art style as the reference image»).
Если лимит кончится — промпты ниже отдаются Максу для Gemini (AI Studio) или другого аккаунта.

| # | Файл | Что |
|---|---|---|
| 1 | concept/locations/castle_exterior_night.png | Замок со стороны леса: ров, мост, ворота (ключевой арт, задаёт стиль, фон титула) |
| 2 | concept/locations/great_hall_night.png | Главный холл-хаб: винтовые лестницы, галереи, много дверей в комнаты |
| 3 | concept/locations/forest_edge_night.png | Опушка (кольцо 1) с проклятыми зверями и Селеной |
| 4 | concept/locations/forge_basement.png | Подвал: алхимическая кузня — котёл и рунная наковальня |
| 5 | concept/locations/bedroom.png | Спальня Селены, кот на кровати |
| — | (не нужен) | Феликс сделан в Tripo по тексту — вышел сразу хорошо |
| 7 | concept/locations/greenhouse.png | Оранжерея (огненные/разрывные травы) — по возможности |
| 8 | concept/locations/library.png | Библиотека — по возможности |

Сделаны все: 1–5 в ChatGPT, оранжерея и библиотека — Макс в Gemini, плюс бонус `concept/locations/secret_room.png` (тайная комната — задел для запертой комнаты наверху/финала, не в этапе 1).

Пустые версии локаций не заказываем (экономия): task3 строит уровни по этим же картинкам, игнорируя персонажей.
Карта мира не заказывается: мир этапа 1 маленький, раскладка задаётся в task3 кодом, карта рендерится из уровня.

### 1. Castle exterior (key art)
```
<style block> <Night>
View from the edge of a dark enchanted forest across a wide black moat to a huge gloomy gothic castle on a rocky
hill: many tall slender towers with pointed slate roofs, one tall observatory tower with a brass telescope dome,
tall narrow lancet windows — most of them dark, a few glowing warm amber. A long stone bridge with low parapets and
iron lanterns crosses the moat to a massive arched main gate with heavy wooden doors and iron bands, the doors
slightly open with warm light inside. A small black cat sits on the bridge parapet near the gate. Twisted old trees
and ferns in the foreground, faint crimson mist deep in the forest behind the viewer, huge full moon behind the
towers, reflections in the moat water.
```

### 2. Great hall (hub)
```
<style block> <Night>
Interior of the great hall of a magical gothic castle, bigger inside than outside: a tall vaulted stone hall several
floors high, two spiral staircases winding up to wooden galleries, many different doors on every floor — some lit
with candles beside them, some dark and locked with glowing runes. Black and white worn stone floor, a huge cold
fireplace, iron chandeliers with candles, long strips of moonlight from tall narrow windows, portraits of stern
ancestors in dark frames, a staircase going down to a cellar door with orange glow from below. Empty of people, a
black cat walking across the floor.
```

### 3. Forest edge (ring 1)
```
<style block> <Night> <Cursed, light version>
The first ring of a cursed forest just outside a castle moat: an open clearing with silver moonlight, tall dark pines
and old oaks, ferns, mossy rocks, fallen logs, a winding dirt path leading deeper into darker woods. Cursed forest
animals: a wolf, a fox, a wild boar and a bear with dark smoky fur, glowing red eyes and one glowing crimson weak
spot each (on the chest, the head or the back). In the foreground a young red-haired witch in a pointed hat and a
dark coat aims a long ornate steampunk rifle with a glowing silver-blue muzzle. The castle towers are visible behind
the trees.
```

### 4. Forge basement
```
<style block> <Night>
A vaulted stone cellar under a gothic castle turned into an alchemical forge: a big black iron cauldron on a fire
with glowing silver-blue essence bubbling, a heavy rune anvil with carved glowing runes, a rack of magic bullets in
glass vials, shelves with jars of ingredients, animal trophies (fangs, claws, crimson crystals), bellows, chains,
wall torches, a narrow window high up with a moonbeam, stone stairs leading up. Warm orange fire light, blue magic
glow. Empty of people.
```

### 5. Bedroom
```
<style block> <Night>
A cozy but gloomy bedroom in a gothic castle tower: a big dark wooden canopy bed with deep red curtains, a black cat
sitting on the pillow, a tall narrow window with moonlight falling on the floor, a wardrobe, a writing desk with
candles, books and a map of the forest, a rifle rack on the wall, a round rug, stone walls, a small fireplace.
Warm candle light against cold moonlight. Empty of people.
```

### 6. Felix the cat (character sheet)
```
<style block, but: neutral grey background, character sheet>
Full body character concept of Felix, a big fluffy black cat with a sarcastic lazy expression, half-closed bright
amber-yellow eyes, a slightly torn left ear, a long bushy tail, a thin silver collar with a small crescent-moon
charm. Front view and side view, standing on four legs, plus a small sitting pose. Stylized dark fantasy, hand-painted.
```

### 7. Greenhouse
```
<style block> <Night>
A glass-domed greenhouse built into a castle tower: iron frame with gothic arches, moonlight through dusty glass
panes, overgrown with magical plants — fire-red flowers with glowing orange cores, spiky purple pods that look ready
to burst, hanging vines, clay pots, a stone fountain, a workbench with gardening tools and seed jars. Half of the
greenhouse is lit by lanterns, the other half dark and wild.
```

### 8. Library
```
<style block> <Night>
A tall gothic castle library: bookshelves three floors high connected by narrow wooden walkways and a spiral
staircase, rolling ladders, a reading lectern with a huge open spellbook with glowing runes, a rune workbench where
a rifle lies with glowing rune inserts, floating candles, globes, scrolls, a black cat sleeping on a pile of books,
tall stained-glass window in moonlight.
```

## Этап 1 — объём вертикального среза

- **Селена:** движение (бег/спринт/прыжок), камера за спиной, прицеливание через плечо с замедлением времени, стрельба
  дефицитными зарядами, толчок волной, здоровье, смерть и пробуждение в спальне, тайник трофеев на месте смерти.
- **Замок:** главный холл (хаб) + спальня + подвал с кузней (открыты сразу), оранжерея и библиотека (заперты,
  открываются за трофеи/эссенцию). Ворота, мост через ров. Каждая дверь — отдельная сцена-комната.
- **Кольцо 1 — опушка:** все шесть зверей из Forest Friends (волк, лиса, медведь, заяц, белка, ёж) в проклятом виде + кабан (Tripo). Новых зверей не генерируем, кроме кабана.
- **Цикл:** охота → трофеи → кузня (котёл → эссенция, наковальня → заряды) → открыть комнату → новый тип заряда.
  Заряды этапа 1: лунный (кузня), огненный и разрывной (оранжерея).
- **Феликс:** встречает у ворот ехидной фразой, сидит у кровати после смерти («Опять?»), подсказки и кусочки лора.
- **Управление:** клавиатура+мышь, геймпад (лёгкий аим-ассист), тач + гироскоп (лёгкий аим-ассист).
- Код игрока и сети пишется так, чтобы второй игрок (Лео, этап 2) добавлялся без переписывания: ввод отделён от
  персонажа (`PlayerInput` → `Hero`), состояние мира в одном `GameState`, никаких синглтонов «единственный игрок».

## Ассеты — откуда

| Что | Откуда |
|---|---|
| Селена + ружьё | Tripo, модель `01a2989d-…` (риг 79 костей) + анимации; готовые клипы из артефакта «Рыжая ведьма-стрелок» |
| Феликс | Tripo (text→model, риг quadruped; анимации — пресет walk Tripo + процедурные как в Forest Friends) |
| Кабан | Tripo (quadruped), анимации — `animals.py` из Forest Friends |
| Волк, лиса, медведь, заяц, белка, ёж | `C:\My-progs\Godot\forest` (Tripo-модели с анимациями, скопированы в assets/characters/animals) + шейдер порчи и частицы |
| Мебель и обстановка замка | Tripo, по одному объекту (см. task1) |
| Стены, полы, лестницы, башни, ров, мост, ландшафт, деревья | Blender-скрипты (пайплайн) |
| Голос Феликса, звуки | ElevenLabs (дизайн голоса «ленивый, хрипловатый, саркастичный»), эффекты |
| Музыка | Suno |

## Задачи

task1.md … task5.md в корне — запускаются по очереди, каждая в своей сессии.
