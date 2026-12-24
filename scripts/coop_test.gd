extends "res://scripts/autotest.gd"
## --coop=host|guest|third: two or three games play together by themselves, see tools/coop_test.sh. They meet at points of a plan through small
## files in --sync=<folder>; everything else goes through the relay, as between real players.



var who := ""
var sync := ""
var coop: Coop
var ends := ""
var _own_before := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	who = str(Game.flags.coop)
	sync = str(Game.flags.get("sync", "user://sync")) + "/"
	ends = str(Game.flags.get("end", ""))
	_pictures = DisplayServer.get_name() != "headless" and Game.flags.has("shots")
	_dir = "res://renders/coop/" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir() + "/coop/"
	if _pictures:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	Engine.max_fps = 60
	Game.settings.name = {"host": "Алиса", "guest": "Марк", "third": "Третий"}[who]
	run.call_deferred()


func note(s: String) -> void:
	log_lines.append(s)
	print("COOP ", s)


func shot(n: String) -> void:
	await super(who + "_" + n)


# ------------------------------------------------------------------ meeting points
func tell(k: String, v: Variant = true) -> void:
	var f := FileAccess.open(sync + "%s.%s.tmp" % [who, k], FileAccess.WRITE)
	f.store_string(JSON.stringify(v))
	f.close()
	DirAccess.rename_absolute(sync + "%s.%s.tmp" % [who, k], sync + "%s.%s" % [who, k])


func hear(from: String, k: String, secs := 40.0) -> Variant:
	var p := sync + "%s.%s" % [from, k]
	var t := Time.get_ticks_msec()
	while not FileAccess.file_exists(p):
		if Time.get_ticks_msec() - t > secs * 1000.0:
			check("%s reaches '%s'" % [from, k], false)
			_finish()
			await get_tree().create_timer(100.0).timeout
			return null
		await get_tree().process_frame
	return JSON.parse_string(FileAccess.get_file_as_string(p))


## Both are here.
func meet(k: String, secs := 40.0) -> void:
	tell(k)
	await hear("guest" if who == "host" else "host", k, secs)


func _finish() -> void:
	note("%s, %d checks failed" % ["PASSED" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


# ------------------------------------------------------------------ the plan
func run() -> void:
	coop = world.coop
	match who:
		"host": await _host_begins()
		"guest": await _guest_begins()
		"third":
			await _third()
			_finish()
			return
	_attach_bot()
	await _together()
	if Game.flags.has("race"):
		pass
	elif ends == "" and not Game.flags.has("short"):
		await _story()
	else:
		await _short()
	await _leave()
	_finish()


## Selena has played for a while: the hall, four kills, the greenhouse is open.
func _host_begins() -> void:
	Game.s = Game.fresh()
	Game.s.merge({"intro": true, "kills": 4, "trips": 2, "visited": {"bedroom": true, "hall": true, "outside": true, "forge": true}}, true)
	Game.s.items = {"ammo_moon": 12, "essence_moon": 9, "tuft": 5, "fang": 4, "acorn": 4}
	Game.s.doors = {"INT_door_greenhouse": true}
	Game.save()
	world.show_title()
	await wait(0.3)
	if Game.flags.has("race"):
		await hear("guest", "title")
		await hear("third", "title")
	world.continue_game()
	await until(func(): return world.playing and not world.busy and world.level != null, 60.0)
	await wait(0.5)
	check("her game runs", world.level_id == "hall" and Game.hero_id == "selena")
	await wait(1.5)
	tell("ready")
	check("a partner comes by himself", await until(func(): return Game.paired, 60.0))
	check("her save lies in its own file", FileAccess.file_exists(Game.SAVE))


## He has a game of his own that must stay as it is.
func _guest_begins() -> void:
	Game.s = Game.fresh()
	Game.s.merge({"intro": true, "kills": 1, "wid": "OWNGAME"}, true)
	Game.s.items = {"ammo_moon": 7, "fang": 2}
	Game.save()
	_own_before = FileAccess.get_file_as_string(Game.SAVE)
	if Game.flags.has("race"):
		world.show_title()
		tell("title")
	else:
		await hear("host", "ready", 90.0)
		world.show_title()
	var t := Time.get_ticks_msec()
	check("the question appears", await until(func(): return world.menus.asking(), 30.0), "%d ms after the title" % (Time.get_ticks_msec() - t))
	if not Game.flags.has("race"):
		check("within two seconds", Time.get_ticks_msec() - t < 2500, "%d ms" % (Time.get_ticks_msec() - t))
	await wait(0.4)
	await shot("question")
	if Game.flags.has("race"):
		tell("asked")
		await hear("third", "asked")
	t = Time.get_ticks_msec()
	_press("offer_yes")
	if Game.flags.has("race"):
		await until(func(): return Game.paired or world.menus._note_t > 0.0, 25.0)
		tell("race", Game.paired)
		var other: Variant = await hear("third", "race")
		check("one of two gets in, the other hears about it", Game.paired != other, [Game.paired, other])
		if not Game.paired:
			check("he is back on the title", world.menus.at_title() and world.menus.stack.size() == 1, world.menus._note)
			_finish()
			await get_tree().create_timer(100.0).timeout
	check("he is in her world", await until(func(): return Game.paired and world.playing and not world.busy and world.level != null and world.hero is HeroLeo, 60.0), "%d ms after the answer" % (Time.get_ticks_msec() - t))


func _press(text: String) -> bool:
	for b: Button in world.menus.stack.back().find_children("*", "Button", true, false):
		if b.text.begins_with(Tx.t(text).split("%s")[0]):
			b.pressed.emit()
			return true
	check("a button '%s'" % Tx.t(text), false)
	return false


## A third player finds no game, and is turned away when he knows the code.
func _third() -> void:
	if Game.flags.has("race"):
		world.show_title()
		tell("title")
		await until(func(): return world.menus.asking(), 30.0)
		tell("asked")
		await hear("guest", "asked")
		_press("offer_yes")
		await until(func(): return Game.paired or world.menus._note_t > 0.0, 25.0)
		tell("race", Game.paired)
		note("NOTE the second one hears: " + ("nothing, he is in" if Game.paired else world.menus._note))
		if Game.paired:                            # he was faster: then he is the guest of this run
			who = "guest"
			await until(func(): return world.playing and not world.busy and world.level != null, 60.0)
			_attach_bot()
			await _together()
			await _leave()
		return
	var code: Variant = await hear("host", "code", 120.0)
	world.show_title()
	var got := {"why": "", "offer": false}
	Net.failed.connect(func(w: String): got.why = w)
	Net.offered.connect(func(_o): got.offer = true)
	await wait(4.0)
	check("no question while the two play", not got.offer and not world.menus.asking())
	Net.join(code)
	await until(func(): return got.why != "", 15.0)
	check("a third one is told that the place is taken", got.why == "busy", got.why)
	tell("done")


func _state() -> Dictionary:
	return {"p": Net.cm(hero.global_position), "lv": world.level_id, "hp": roundi(hero.health)}


## The first minute: both see each other where they are.
func _together() -> void:
	await until(func(): return coop.together(), 15.0)
	check("both are in one room", coop.together() and coop.their_level == world.level_id, coop.their_level)
	if who == "host":
		tell("code", Net.code)
	check("the pair is announced", await until(func(): return world.ui._big.modulate.a > 0.0 or world.ui._big.get_child_count() > 0, 8.0))
	var gap := hero.global_position.distance_to(coop.mate.global_position)
	check("he stands beside her", gap > 0.6 and gap < 6.0, "%.1f m" % gap)
	await meet("near")
	Game.settings.difficulty = 2 if who == "host" else 0        # she plays on hard, he on easy: the beasts are the easy ones for both
	coop.announce()
	check("both know whose level is the easier one", await until(func(): return Game.mate_level == (0 if who == "host" else 2), 6.0) and is_equal_approx(Game.shared("tough"), 0.6), Game.mate_level)
	await meet("levels")
	Game.settings.difficulty = 1
	coop.announce()
	await until(func(): return Game.mate_level == 1, 6.0)
	await meet("levels2")
	await wait(0.6)
	await shot("pair")
	if who == "guest":
		check("the task and the world are hers", Game.door_open("INT_door_greenhouse") and int(Game.s.kills) == 4, Game.s.kills)
		check("the level lives on her side", not coop.owner_here and world.felix.led)
		hero.cam_yaw = 0.3
		bot.move = Vector2(0, 1)
		await wait(1.2)
		bot.move = Vector2.ZERO
		await wait(0.8)
		tell("walked", _state())
	else:
		check("she keeps the level", coop.owner_here)
		var s: Variant = await hear("guest", "walked")
		await wait(0.5)
		check("his body walks where he walks", coop.mate.global_position.distance_to(Net.vec(s.p)) < 0.3, "%.2f m off" % coop.mate.global_position.distance_to(Net.vec(s.p)))
	await meet("walked2")


func _go(target: String) -> void:
	for d in world.layout.doors:
		if d.target == target:
			world._use_door(d)
			break
	check("goes to the " + target, await until(func(): return world.level_id == target and not world.busy, 40.0), world.level_id)
	await wait(0.4)


# ------------------------------------------------------------------ the long play
func _story() -> void:
	await _apart()
	await _shop()
	await _forest_two()
	await _armor()
	if Game.flags.has("shots"):
		await _portrait()
	await _help()
	await _broken_line()
	if Game.flags.has("third") and who == "host":
		await hear("third", "done", 60.0)


## Different rooms, the owner changes, the castle is shared.
func _apart() -> void:
	if who == "host":
		await _go("forge")
		await meet("apart")
		check("she sees where he is", coop.their_level == "hall" and coop.mate.away, coop.their_level)
		check("and owns her new room", coop.owner_here)
		await meet("apart2")
		check("a lamp he has lit shines in her world", await until(func(): return Game.lit_count("greenhouse") == 1, 8.0), Game.s.lit)
		check("the plant he has found opens a recipe for her", await until(func(): return Game.ammo_known("ammo_fire"), 8.0))
		await meet("apart3")
		check("he has come into her room", await until(func(): return coop.together(), 20.0))
	else:
		await hear("host", "apart")
		await until(func(): return coop.their_level == "forge", 5.0)
		check("the hall is his now", await until(func(): return coop.owner_here and coop.mate.away and coop.felix_lives(), 5.0), [coop.their_level, coop.owner_here])      # word of the owner comes a moment later
		tell("apart")
		await meet("apart2")
		await _go("greenhouse")
		var l: Dictionary = world.layout.lights[0]
		world.light(l.name)
		Game.s.stations["INT_station_fireflower"] = true
		await meet("apart3")
		await _go("hall")
		await _go("forge")
		check("she was there first", not coop.owner_here and await until(func(): return coop.together(), 10.0))
	await meet("forge")


## Doors and runes are paid once, whoever pays; potions are brewed and thrown.
func _shop() -> void:
	var st := {}
	for s in world.layout.stations:
		st[s.name] = s
	if who == "host":
		await use("station", "INT_station_cauldron", LevelBuilder.v3(st.INT_station_cauldron.stand))
		await wait(0.3)
		check("an open panel does not stop the partner", world.menus.is_open() and not get_tree().paused)
		for r in Game.loot.recipes:
			if r.id == "heal":
				world.menus._craft(world.menus.stack.back(), "cauldron", st.INT_station_cauldron, r, 1)
		check("healing potions are brewed", Game.count("potion_heal") == 2, Game.count("potion_heal"))
		await wait(0.6)
		await shot("cauldron")
		world.menus._potions = true
		world.menus.refresh_station()
		await wait(0.2)
		await shot("cauldron_potions")
		world.menus.back()
		world.pause()
		await wait(0.2)
		check("the pause does not stop him either", world.menus.is_open() and not get_tree().paused)
		await shot("pause")
		world.menus.back()
		await wait(0.8)
		# she throws a potion to the wounded one
		hero.teleport(Vector3(0, 0.05, 1.5) + _free_spot(), 0)
		tell("stand", _state())
		var there: Variant = await hear("guest", "stand")
		await until(func(): return coop.mate.global_position.distance_to(Net.vec(there)) < 0.4 and coop.mate_speed().length() < 0.3, 5.0)      # she throws at what she sees
		_look_at(coop.mate.global_position)
		Game.s.potion = "potion_heal"
		bot.press("throw")
		await wait(0.4)
		await shot("throw")
		await hear("guest", "healed")
		check("one potion is gone", Game.count("potion_heal") == 1, Game.count("potion_heal"))
		await wait(0.5)
		_look_at(coop.mate.global_position, PI)      # and one behind her, onto the floor
		bot.press("throw")
		await wait(2.2)
		check("a miss stays on the floor", coop.flasks.list.size() == 1 and Game.count("potion_heal") == 0, coop.flasks.list)
		tell("missed")
		await hear("guest", "picked")
		await wait(0.6)
		check("only one of the two has picked it up", coop.flasks.list.is_empty() and Game.count("potion_heal") == 0)
		# the library: both pay at the same moment
		await _go("hall")
		Game.give("tuft", 4)
		await meet("door")
		_buy_library()
		await wait(2.5)
		check("one door, one price", Game.door_open("INT_door_library"))
		tell("paid", Game.count("essence_moon"))
	else:
		var s: Variant = await hear("host", "stand")
		hero.teleport(Net.vec(s.p) + Vector3(0, 0.05, 3.2), 180)
		hero.health = 30.0
		await wait(0.4)
		var before := Game.count("potion_heal")
		tell("stand", Net.cm(hero.global_position))
		check("the thrown potion heals him", await until(func(): return hero.health >= 89.0, 6.0), hero.health)
		check("without going into his bag", Game.count("potion_heal") == before)
		tell("healed")
		await hear("host", "missed")
		check("he sees the other one lying", coop.flasks.list.size() == 1, coop.flasks.list)
		if coop.flasks.list.size() == 1:
			hero.teleport(coop.flasks.list.values()[0].pos + Vector3.UP * 0.05, 0)
		check("and picks it up", await until(func(): return Game.count("potion_heal") == mini(3, before + 1) and coop.flasks.list.is_empty(), 5.0), Game.count("potion_heal"))
		tell("picked")
		await _go("hall")
		Game.give("essence_moon", 5)
		Game.give("tuft", 4)
		var had := Game.count("essence_moon")
		await meet("door")
		_buy_library()
		await wait(2.5)
		check("the door is open for both", Game.door_open("INT_door_library"))
		var hers: Variant = await hear("host", "paid")
		var left := Game.count("essence_moon")
		check("the price is paid once", (left == had) != (int(hers) == 8), "he %d -> %d, she 8 -> %d" % [had, left, int(hers)])
	await meet("shop")


func _buy_library() -> void:
	for d in world.layout.doors:
		if d.name == "INT_door_library" and not Game.door_open(d.name):
			world._use_door(d)


## A place in the forge with room around it.
func _free_spot() -> Vector3:
	return (world.level.find_child("MARK_spawn", true, false) as Node3D).global_position


func _look_at(p: Vector3, more := 0.0) -> void:
	var d := p - hero.global_position
	hero.cam_yaw = atan2(-d.x, -d.z) + more
	hero.model.rotation.y = atan2(d.x, d.z) + more


func _beasts() -> Dictionary:
	var o := {}
	for b: Beast in world.beasts:
		if is_instance_valid(b) and b.state != Beast.DEAD:
			o[str(b.nid)] = Net.cm(b.global_position) + [int(b.armor), roundi(b.hp / b.hp_max * 100) if not b.remote else roundi(b.hp * 100)]
	return o


func _rest_all() -> void:
	for b: Beast in world.beasts:
		if is_instance_valid(b) and not b.remote:
			b._go(Beast.REST, 900.0)
			b.hero = null


## The forest: the same beasts for both, more of them, kills and loot.
func _forest_two() -> void:
	if who == "host":
		await _go("outside")
		check("the forest is hers", coop.owner_here and world.beasts.size() >= 18, world.beasts.size())
		var tough: int = world.beasts.filter(func(b): return b.paired and b.hp_max > 1.5).size()
		check("its beasts are tougher", tough == world.beasts.size(), tough)
		tell("out")
	else:
		await hear("host", "out", 60.0)
		await _go("outside")
		check("he follows in her forest", not coop.owner_here)
	await meet("out2", 60.0)
	hero.teleport(Vector3(-1.5 if who == "host" else 1.5, 0.6, 46), 0)
	var m := [Net.bytes_out, Net.bytes_in, Net.msgs_out, Time.get_ticks_msec()]      # both run, every beast is awake and hunts
	hero.max_health = 9000.0
	hero.health = 9000.0
	var run := {"t": 0.0}
	await until(func():
		run.t += get_process_delta_time()
		hero.cam_yaw = run.t * 0.9 * (1.0 if who == "host" else -1.0)
		bot.move = Vector2(0, 1)
		bot.sprint = true
		return run.t > 15.0, 16.0)
	bot.clear()
	hero.max_health = 100.0
	hero.health = 100.0
	var s: float = (Time.get_ticks_msec() - m[3]) / 1000.0
	note("traffic with everybody on the move: %.1f kB/s out, %.1f kB/s in, %.0f messages/s, bites %s" % [(Net.bytes_out - m[0]) / s / 1024.0, (Net.bytes_in - m[1]) / s / 1024.0, (Net.msgs_out - m[2]) / s, coop.stats])
	await shot("run")
	hero.teleport(Vector3(-1.5 if who == "host" else 1.5, 0.6, 31), 0)
	await wait(1.5)
	if who == "host":
		await _follow_check()
		for b: Beast in world.beasts:              # stand still for the comparison
			b.set_process(false)
		await wait(2.6)
		tell("beasts", _beasts())
		await hear("guest", "compared")
		for b: Beast in world.beasts:
			if is_instance_valid(b):
				b.set_process(true)
	else:
		await _follow_check()
		var hers: Variant = await hear("host", "beasts")
		await wait(0.6)
		var mine := _beasts()
		var off := 0.0
		var worst := ""
		for k in hers:
			if mine.has(k):
				var d: Vector3 = Net.vec(mine[k].slice(0, 3)) - Net.vec(hers[k].slice(0, 3))
				if d.length() > off:
					off = d.length()
					worst = "%s %s %s" % [k, coop.find(int(k)).kind, d]
		check("both see the same beasts", mine.size() == hers.size() and hers.keys().all(func(k): return mine.has(k)), "%d and %d" % [mine.size(), hers.size()])
		tell("compared")
		check("in the same places", off < 0.1, "at most %.2f m off, %s" % [off, worst])
	await meet("same")
	await _teeth()
	# a small task together: one beast each
	var t0 := [Net.bytes_out, Net.bytes_in, Net.msgs_out, Time.get_ticks_msec()]
	var kills := int(Game.s.kills)
	if who == "host":
		var b := beast("ZONE_hare_1")
		await _face_beast(b, 14.0)
		b._go(Beast.REST, 900.0)
		check("she shoots one", await hunt(b, 30.0))
		tell("shot")
		await hear("guest", "cut", 90.0)
		var w := beast("ZONE_fox_1")
		w.armor = false
		w.hp = 0.9
		tell("fox", w.nid)
		check("he cuts down one of hers", await until(func(): return int(Game.s.kills) == kills + 2, 60.0), Game.s.kills)
	else:
		check("her kill counts for him", await until(func(): return int(Game.s.kills) == kills + 1, 60.0), Game.s.kills)
		await hear("host", "shot")
		tell("cut")
		var nid: Variant = await hear("host", "fox")
		var b := coop.find(int(nid))
		check("he sees the fox", b != null)
		if b:
			await _fight(b)
			check("his sword kills on her side", await until(func(): return int(Game.s.kills) == kills + 2, 20.0), "%s, blows heard %s" % [Game.s.kills, coop.sent])
	await wait(1.0)
	check("loot falls for each", not world.drops.is_empty() or Game.s.trip.size() > 0, [world.drops.size(), Game.s.trip])
	await meet("killed")
	var secs: float = (Time.get_ticks_msec() - t0[3]) / 1000.0
	note("traffic in the fight: %.1f kB/s out, %.1f kB/s in, %.0f messages/s, round trip %d ms, the picture is %d ms behind" % [(Net.bytes_out - t0[0]) / secs / 1024.0, (Net.bytes_in - t0[1]) / secs / 1024.0, (Net.msgs_out - t0[2]) / secs, Net.rtt, Net.delay_ms()])


## How well he sees moving beasts: her positions with her clock against what he shows at the same moment of that clock.
func _follow_check() -> void:
	var seen := {}
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 8000:
		var ms := Net.now() * 1000.0 if who == "host" else Net.play_ms()
		for b: Beast in world.beasts:
			if is_instance_valid(b) and b.state != Beast.DEAD and (who == "host" or b.remote):
				if not seen.has(str(b.nid)):
					seen[str(b.nid)] = []
				seen[str(b.nid)].append([ms, b.global_position.x, b.global_position.z])
		await get_tree().process_frame
	if who == "host":
		tell("ways", seen)
		return
	var hers: Variant = await hear("host", "ways")
	var gaps := []
	for k in seen:
		var way: Array = hers.get(k, [])
		var i := 0
		for s in seen[k]:
			while i < way.size() - 1 and way[i + 1][0] < s[0]:
				i += 1
			if i >= way.size() - 1 or way[i][0] > s[0]:
				continue
			var p := Vector2(way[i][1], way[i][2])
			var v := (Vector2(way[i + 1][1], way[i + 1][2]) - p).length() / maxf(1.0, way[i + 1][0] - way[i][0]) * 1000.0
			if v > 0.5:
				gaps.append(p.distance_to(Vector2(s[1], s[2])))
	gaps.sort()
	if gaps.size() < 100:
		note("NOTE too few beasts were moving to measure: %d" % gaps.size())
		return
	var mid: float = gaps[gaps.size() / 2]
	var bad: float = gaps[int(gaps.size() * 0.95)]
	check("moving beasts are where she sees them", mid < 0.25 and bad < 1.0, "half of the time within %.2f m, 95%% within %.2f m, worst %.2f m" % [mid, bad, gaps[-1]])


## A wolf of hers bites him: his side takes the wound, and only his.
func _teeth() -> void:
	if who == "host":
		var w := beast("ZONE_wolf_1")
		hero.teleport(Vector3(0, 0.6, 31), 0)
		tell("den", {"p": Net.cm(w.home)})
		await hear("guest", "bitten")
		check("the bites have not touched her", hero.health >= 99.0, hero.health)
	else:
		var den: Variant = await hear("host", "den")
		hero.health = 100.0
		hero.teleport(Net.vec(den.p) + Vector3(0, 0.6, -6), 0)      # among them: they do the rest themselves
		var before: int = coop.stats.bites
		var ok := await until(func(): return hero.health < 99.0 or not hero.alive, 40.0)
		check("beasts of her side bite him", ok and coop.stats.bites > before, [hero.health, coop.stats])
		hero.teleport(Vector3(1.5, 0.6, 31), 0)
		await wait(1.0)
		if hero.down:
			hero.rise(1.0)
		hero.health = 100.0
		tell("bitten")
	await meet("teeth2")


func _face_beast(b: Beast, gap: float) -> void:
	var side := b.look.weak_position() - b.global_position
	side.y = 0.0
	if side.length() < 0.05:
		side = Vector3.BACK
	var space := hero.get_world_3d().direct_space_state
	for i in 48:                                   # nothing may stand between her eyes and the weak spot; nearer when there is no such place
		var at := b.global_position + side.normalized().rotated(Vector3.UP, i * 0.5) * gap * (1.0 - 0.2 * (i / 12))
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.DOWN * 12.0, Hero.LAYER_WORLD)
		var h := space.intersect_ray(q)
		if h and b.weak_visible(h.position + Vector3.UP * 1.5) and absf(h.position.y - b.global_position.y) < 1.5:
			var eye: Vector3 = h.position + Vector3.UP * 1.6
			var right: Vector3 = (b.global_position - h.position).normalized().cross(Vector3.UP) * 0.6
			if [eye, eye + right, eye - right].any(func(e): return not space.intersect_ray(PhysicsRayQueryParameters3D.create(e, b.look.weak_position(), Hero.LAYER_WORLD)).is_empty()):
				continue
			hero.teleport(h.position + Vector3.UP * 0.1, 0)
			break
	_look_at(b.global_position)
	await wait(0.3)


func _fight(b: Beast) -> void:
	var brain = load("res://scripts/duel_brain.gd").new()
	brain.hero = hero
	brain.bot = bot
	var d := (hero.global_position - b.global_position) * Vector3(1, 0, 1)
	hero.teleport(b.global_position + d.normalized() * 3.0 + Vector3.UP * 0.4, 0)
	var t := {"pic": false}
	await until(func():
		if not is_instance_valid(b) or b.state == Beast.DEAD or b.has_meta("dying"):
			return true
		brain.step(b, get_process_delta_time())
		return not hero.alive, 40.0)
	bot.clear()


func _freeze(on: bool) -> void:
	for b: Beast in world.beasts:
		if is_instance_valid(b) and not b.remote and b.state != Beast.DEAD:
			b.set_process(not on)


## The two of them, for the README, and the gestures.
func _portrait() -> void:
	if who == "host":
		for b: Beast in world.beasts:
			b.set_process(false)
		hero.teleport(Vector3(-0.6, 0.6, 41), 0)
	else:
		hero.teleport(Vector3(1.5, 0.6, 43), 0)
		hero.charge(6.0)
	await meet("portrait")
	await wait(1.6)
	await shot("portrait")
	world.ui.pair.toggle()
	await wait(0.3)
	await shot("gestures")
	world.ui.pair.toggle()
	hero.buffs.clear()
	await meet("portrait2")
	if who == "host":
		for b: Beast in world.beasts:
			if is_instance_valid(b):
				b.set_process(true)


## A crust: arrows of the owner see it break under his heavy blow.
func _armor() -> void:
	if who == "host":
		var b := beast("ZONE_boar")
		b.armor = true
		b._go(Beast.REST, 900.0)
		hero.teleport(b.global_position + Vector3(6, 0.4, 0), 0)
		_look_at(b.global_position)
		await wait(0.6)
		await shot("crust")
		tell("boar", b.nid)
		check("his heavy blow breaks the crust", await until(func(): return not is_instance_valid(b) or not b.armor, 30.0))
		await shot("crust_broken")
		if is_instance_valid(b):
			b.hp = 0.01
			b.damage(5.0, hero.global_position)
	else:
		var nid: Variant = await hear("host", "boar")
		var b := coop.find(int(nid))
		await until(func(): return b.armor, 4.0)
		check("he sees the crust", b != null and b.armor)
		var d := Vector3(0, 0, -2.0)
		for i in 6:
			if not is_instance_valid(b) or not b.armor or b.state == Beast.DEAD:
				break
			hero.teleport(b.global_position + d + Vector3.UP * 0.4, 0)
			_look_at(b.global_position)
			await wait(0.2)
			bot.press("heavy")
			await wait(1.6)
	await meet("armor")
	await wait(1.0)


## The shot into the raised sword, marks, the fall and the hand.
func _help() -> void:
	var spot := Vector3(0, 0.6, 38)
	_freeze(true)                                # this is about the two, not about wolves
	if who == "host":
		_rest_all()
		hero.teleport(spot, 0)
		hero.health = 100.0
		await meet("sword")
		await wait(1.0)
		_look_at(coop.mate.global_position)
		Game.s.ammo = "ammo_moon"
		Game.give("ammo_moon", 6)
		bot.aim = true
		var lit := {"n": 0}
		hero.lit_sword.connect(func(_l): lit.n += 1)
		var ok := await until(func():
			aim_at(coop.mate.sword_spot(), 0.6)
			if hero.aim_blend > 0.95 and hero.shot_t <= 0.0 and lit.n == 0:
				bot.press("fire")
			return lit.n > 0, 12.0)
		bot.aim = false
		check("her shot hits the raised sword", ok)
		await hear("guest", "glows")
		await wait(0.3)
		await shot("sword_glow")
		check("she sees it shine", await until(func(): return coop.mate.glowing(), 3.0))
		coop.mark("here")
		await hear("guest", "marked")
		await wait(0.8)
		await shot("marks")
		# she falls and he raises her
		var trip: Dictionary = Game.s.trip.duplicate()
		hero.invulnerable = 0.0
		hero.hurt(999.0, hero.global_position + Vector3.BACK)
		var where := hero.global_position
		check("she is down, not dead", hero.down and not world.busy)
		await wait(1.0)
		check("she lies where she fell", hero.global_position.distance_to(where) < 2.0, [Net.cm(where), Net.cm(hero.global_position), Net.cm(spot)])
		await shot("down")
		tell("down", _state())
		check("he raises her", await until(func(): return hero.alive and not hero.down, 15.0), coop.down_t)
		check("with a part of her health and all her loot", hero.health >= 39.0 and Game.s.trip == trip and Game.s.deaths == 0, hero.health)
		tell("up")
		# he falls and nobody comes
		await hear("guest", "fell")
		check("she sees him lie", await until(func(): return coop.mate.down, 5.0))
		await wait(0.5)
		await shot("mate_down")
		await hear("guest", "bed", 60.0)
		check("he is in the castle, she stays", coop.their_level == "bedroom" and world.level_id == "outside", coop.their_level)
		check("she sees where his things lie", not Game.s.cache.is_empty() and Game.s.cache.get("items", {}).is_empty() and world.cache_node != null, Game.s.cache)
		world.take_cache()
		tell("cache")
	else:
		hero.teleport(spot + Vector3(0, 0, 7), 180)
		hero.health = 100.0
		await meet("sword")
		bot.aim = true
		check("the sword is charged", await until(func(): return hero.glowing(), 20.0))
		bot.aim = false
		tell("glows")
		check("and hits twice as hard", HeroLeo.damage_of("slash_1", true) > HeroLeo.damage_of("slash_1", false) * 1.4)
		check("her mark is seen", await until(func(): return coop.marks.any(func(m): return not m.mine and m.kind == "here"), 6.0))
		await wait(0.6)
		coop.mark("thanks")
		tell("marked")
		var s: Variant = await hear("host", "down")
		check("he sees her fall", await until(func(): return coop.mate.down, 5.0))
		hero.teleport(Net.vec(s.p) + Vector3(0.9, 0.05, 0.3), 0)
		_look_at(Net.vec(s.p))
		await wait(0.4)
		check("the prompt to raise her", world.use.get("kind", "") == "raise", world.use)
		await shot("raise")
		bot.press("interact")
		await hear("host", "up")
		await wait(1.5)
		Game.give("fang", 2, true)
		hero.invulnerable = 0.0
		hero.hurt(999.0, hero.global_position + Vector3.BACK)
		check("he is down", hero.down)
		tell("fell")
		await wait(2.0)
		bot.press("interact")                         # does not want to wait
		check("he wakes up in the bedroom", await until(func(): return world.level_id == "bedroom" and not world.busy, 40.0), world.level_id)
		await until(func(): return not hero.frozen, 12.0)
		check("his loot stayed in the forest", Game.s.trip.is_empty() and int(Game.s.cache.get("items", {}).get("fang", 0)) >= 2, Game.s.cache)
		var fangs := Game.count("fang")
		tell("bed")
		await hear("host", "cache")
		check("she brings it back", await until(func(): return Game.count("fang") >= fangs + 2 and Game.s.cache.is_empty(), 6.0), "%d -> %d" % [fangs, Game.count("fang")])
	await meet("help")
	_freeze(false)


## The line breaks for some seconds. Nothing is lost and nothing happens twice.
func _broken_line() -> void:
	var kills := int(Game.s.kills)
	if who == "host":
		await hear("guest", "cutting")
		check("she hears that he has gone", await until(func(): return Net.st == Net.LOST, 30.0))
		await wait(0.5)
		await shot("line_lost")
		check("and plays on, her forest is still hers", coop.owner_here and Game.paired and not get_tree().paused)
		var b := beast("ZONE_")
		b.armor = false
		b.damage(9.0, hero.global_position)
		Game.s.stations["INT_station_burstpod"] = true
		check("the line comes back", await until(func(): return Net.st == Net.PAIR, 40.0))
		check("what he did meanwhile has arrived", await until(func(): return Game.s.pages.has("3"), 8.0), Game.s.pages)
		await wait(2.0)
		check("once", int(Game.s.kills) == kills + 1, Game.s.kills)
		tell("kills", int(Game.s.kills))
	else:
		tell("cutting")
		var srv: String = Net._server
		Net._server = "ws://127.0.0.1:9"
		Net._room.close()
		check("he hears it at once", await until(func(): return Net.st == Net.LOST, 5.0))
		Game.s.pages.append("3")
		await wait(6.0)
		check("he waits for her", Net.st == Net.LOST and Game.paired)
		Net._server = srv
		check("the line comes back", await until(func(): return Net.st == Net.PAIR, 30.0))
		var n: Variant = await hear("host", "kills")
		check("her kill has arrived, once", await until(func(): return int(Game.s.kills) == int(n), 8.0) and int(Game.s.kills) == kills + 1, [kills, Game.s.kills, n])
		check("and what she found", Game.s.stations.has("INT_station_burstpod"))
		note("line: %s" % [coop.sent])
	await meet("line")
	# a phone that slept for longer than the patience of the other side
	if who == "guest":
		Net.set_process(false)
		coop.set_process(false)
		await wait(23.0)
		coop.set_process(true)
		Net.set_process(true)
	else:
		check("silence is noticed", await until(func(): return Net.st == Net.LOST, 40.0))
		check("and forgiven", await until(func(): return Net.st == Net.PAIR, 40.0))
	await wait(1.0)
	await meet("slept", 60.0)
	check("both are back", Net.st == Net.PAIR and coop.mate != null)


# ------------------------------------------------------------------ the short one
func _short() -> void:
	if who == "guest":
		Game.give("tuft", 5)
		Game.give("essence_moon", 3)
		Game.save()
	if Game.flags.has("short"):
		await _forest_short()
	await meet("short")


func _forest_short() -> void:
	if who == "host":
		await _go("outside")
		tell("out")
		await hear("guest", "out", 60.0)
		_rest_all()
		var b := beast("ZONE_hare_1")
		await _face_beast(b, 14.0)
		b._go(Beast.REST, 900.0)
		tell("aim", int(Game.s.kills))
		check("she shoots one", await hunt(b, 30.0))
	else:
		await hear("host", "out", 60.0)
		await _go("outside")
		tell("out")
		var n: Variant = await hear("host", "aim", 60.0)
		check("her kill counts for him", await until(func(): return int(Game.s.kills) == int(n) + 1, 40.0), Game.s.kills)
	note("traffic: %.0f kB out, %.0f kB in, round trip %d ms, the picture is %d ms behind" % [Net.bytes_out / 1024.0, Net.bytes_in / 1024.0, Net.rtt, Net.delay_ms()])


# ------------------------------------------------------------------ every way of leaving
func _leave() -> void:
	await meet("leave")
	var e := ends if ends != "" else "host_bye"
	var kills := int(Game.s.kills)
	var goes := e.begins_with(who) or e == "both"
	if goes and e.ends_with("killed"):
		await wait(0.5)
		note("PASSED, killed as planned, %d failed" % fails)
		OS.kill(OS.get_process_id())
		return
	if goes and e.ends_with("closed"):
		await wait(0.5)
		note("PASSED, closed as planned, %d failed" % fails)
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		await get_tree().create_timer(3.0).timeout
		get_tree().quit()
		return
	if goes:
		if e.ends_with("menu"):
			world.to_menu()
		else:
			world.pause()
			await wait(0.2)
			await shot("pause_pair")
			_press("say_bye")
			await wait(0.2)
			_press("yes")
		await wait(0.5)
		check("the pair is over at once", not Game.paired and not Net.paired_up())
	else:
		var t := Time.get_ticks_msec()
		check("the other one hears it", await until(func(): return not Game.paired, 95.0), "after %.1f s" % ((Time.get_ticks_msec() - t) / 1000.0))
	await wait(1.0)
	if who == "host":
		check("her own save has the common kills", int(JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE)).kills) == kills, kills)
		if world.playing:
			check("she plays on alone", not get_tree().paused and world.hero.alive and world.hero is HeroSelena and Game.ring_need() == 12)
			if world.level_id == "outside":
				check("the crusts are gone", world.beasts.all(func(b): return not is_instance_valid(b) or not b.armor))
			await shot("alone_again")
		if e == "host_bye":
			check("he will not be offered this game again", Net.me.banned.size() == 1)
		return
	# the guest
	check("his own game was not touched", FileAccess.get_file_as_string(Game.SAVE) == _own_before)
	var p := CoopFiles.adventures()
	check("the adventure is kept with her name", p.size() == 1 and p[0].name == "Алиса" and p[0].kills == kills, p)
	if world.playing:
		check("he is asked how to go on", world.menus.stack.size() == 1 and world.menus.is_open())
		await shot("left_alone")
		if e == "host_killed" or ends == "":
			_press("alone_on")
			await wait(1.0)
			check("he goes on here as Selena", world.hero is HeroSelena and Game.hero_id == "selena" and not world.menus.is_open() and not Game.paired and int(Game.s.kills) == kills)
			check("in a file of its own", CoopFiles.adventures().size() == 2 and FileAccess.get_file_as_string(Game.SAVE) == _own_before, Game.slot)
			check("and can walk and be found", not world.hero.frozen and Net.hosting)
			await shot("as_selena")
			world.to_menu()
			await wait(0.5)
		else:
			_press("alone_own")
	await wait(0.5)
	if world.menus.at_title():
		coop.own_game()
		await shot("title_after")
		world.menus.together()
		await wait(0.3)
		await shot("together")
		world.menus.back()
		world.continue_game()
	check("his own game opens", await until(func(): return world.playing and not world.busy and world.level != null and Game.s.wid == "OWNGAME", 40.0), Game.s.wid)
	await wait(0.6)
	if ends != "":
		check("the loot of the walk has come home, once", Game.count("tuft") == 4 and Game.count("essence_moon") == 2 and Game.count("ammo_moon") == 7 and not FileAccess.file_exists(CoopFiles.GIFT), Game.s.items)
	var n := Game.count("tuft")
	world.to_menu()
	await wait(0.3)
	coop.own_game()
	world.continue_game()
	await until(func(): return world.playing and not world.busy and world.level != null, 40.0)
	await wait(0.5)
	check("and does not come again", Game.count("tuft") == n, n)
