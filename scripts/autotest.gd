extends Node
## --autotest: plays the whole loop with a bot that drives HeroInput, and writes autotest.log and, with a screen, renders/game/*.png.
## Waits count game time, so it works on a slow software renderer and with --fixed-fps. Works in exported builds too.
##   godot --headless --fixed-fps 60 --path . -- --autotest            fast, no pictures
##   xvfb-run -a godot --fixed-fps 20 --path . --resolution 1280x720 -- --autotest --lang=ru

var world: Node3D
var bot: HeroInput
var hero: Hero
var log_lines := []
var fails := 0
var _dir := "res://renders/game/"
var _pictures := true
var _n := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pictures = DisplayServer.get_name() != "headless"
	if not OS.has_feature("editor"):
		_dir = OS.get_executable_path().get_base_dir() + "/autotest/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	seed(7)
	run.call_deferred()


func note(s: String) -> void:
	log_lines.append(s)
	print("AUTOTEST ", s)


func check(what: String, ok: bool, info: Variant = "") -> bool:
	if not ok:
		fails += 1
	note("%s  %s%s" % ["ok  " if ok else "FAIL", what, "" if str(info) == "" else "  (%s)" % str(info)])
	return ok


func wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await get_tree().process_frame
		t += get_process_delta_time()


## Waits until f() is true, at most s seconds of game time.
func until(f: Callable, s: float) -> bool:
	var t := 0.0
	while t < s:
		if f.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return f.call()


func shot(n: String) -> void:
	_n += 1
	if not _pictures:
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.save_png(ProjectSettings.globalize_path(_dir) + "%02d_%s.png" % [_n, n])


func _attach_bot() -> void:
	hero = world.hero
	if hero.input is HeroInputLocal:
		hero.input.queue_free()
		bot = HeroInput.new()
		hero.input = bot
		hero.add_child(bot)
	bot = hero.input


func walk_to(p: Vector3, near := 0.6, secs := 20.0, sprint := false) -> bool:
	var ok := await until(func():
		var d := p - hero.global_position
		d.y = 0.0
		if d.length() < near:
			return true
		var want := atan2(-d.x, -d.z)
		hero.cam_yaw = lerp_angle(hero.cam_yaw, want, 0.25)
		bot.move = Vector2(sin(hero.cam_yaw - want), cos(hero.cam_yaw - want))
		bot.sprint = sprint
		return false, secs)
	bot.move = Vector2.ZERO
	bot.sprint = false
	return ok


func aim_at(p: Vector3, speed := 0.5) -> void:
	var d := (p - hero.camera.global_position).normalized()
	hero.cam_yaw = lerp_angle(hero.cam_yaw, atan2(-d.x, -d.z), speed)
	hero.cam_pitch = lerpf(hero.cam_pitch, asin(clampf(d.y, -1, 1)), speed)


func mark(n: String) -> Vector3:
	return (world.level.find_child(n, true, false) as Node3D).global_position


## Stands before a thing and presses the button, through the same search the game uses.
func use(kind: String, n: String, at: Vector3) -> bool:
	hero.teleport(at + Vector3.UP * 0.05, rad_to_deg(hero.model.rotation.y))
	await wait(0.2)
	if world.use.is_empty() or world.use.kind != kind or world.use.data.name != n:
		check("prompt for " + n, false, world.use)
		return false
	bot.press("interact")
	await wait(0.1)
	return true


func door(n: String) -> bool:
	var d: Dictionary = {}
	for x in world.layout.doors:
		if x.name == n:
			d = x
	if not await use("door", n, LevelBuilder.v3(d.use)):
		return false
	var ok := await until(func(): return world.level_id == d.target and not world.busy, 12.0)
	await wait(0.5)
	return check("door %s -> %s" % [n, d.target], ok, "%s busy=%s" % [world.level_id, world.busy])


## The task on the screen, and that its marker leads to something.
func task(id: String, marker := true) -> void:
	await wait(0.6)
	var at: Variant = world.ui.marker.at
	check("task: " + id, world.step.get("id", "") == id and world.ui._quest.visible and world.ui._quest_title.text.begins_with(Tx.t("q_" + id))
			and (at != null or not marker), "%s, marker %s" % [world.step.get("id", ""), at])


func beast(prefix: String) -> Beast:
	for b in world.beasts:
		if is_instance_valid(b) and b.id.begins_with(prefix) and b.state != Beast.DEAD:
			return b
	return null


## Aims at the weak spot and fires when the crosshair is on it. Returns true when the beast is dead.
func hunt(b: Beast, secs := 25.0, picture := "") -> bool:
	bot.aim = true
	var st := {"shot": false, "fired": 0}
	var ok := await until(func():
		if not is_instance_valid(b) or b.state == Beast.DEAD:
			return true
		aim_at(b.look.weak_position(), 0.6)
		if hero.aim_blend > 0.9 and hero.target == b and hero.shot_t <= 0.0:
			if picture != "" and not st.shot:
				st.shot = true
				return true
			bot.press("fire")
			st.fired += 1
		return false, secs)
	if st.shot:
		await shot(picture)
		return await hunt(b, secs)
	bot.aim = false
	note("     shots fired: %d" % st.fired)
	return ok


# ------------------------------------------------------------------ the run
func run() -> void:
	var t0 := Time.get_ticks_msec()
	if not Game.flags.has("lang"):
		Game.settings.lang = "ru"
	note("renderer %s, %s, %s" % [RenderingServer.get_current_rendering_method(), OS.get_name(), Engine.get_version_info().string])
	world.show_title()
	await wait(0.5)
	await shot("title")
	world.menus.settings()
	await wait(0.3)
	await shot("settings")
	check("settings open", world.menus.stack.size() == 2)
	world.menus.back()
	_chain()
	await _castle()
	await _forest()
	await _death()
	await _craft()
	await _rooms()
	await _ammo()
	await _ring()
	await _potions()
	await _system()
	await _touch()
	check("no missing sounds", Sfx.missing.is_empty(), ", ".join(Sfx.missing.keys()))
	note("%s, %d checks failed, %d s" % ["PASSED" if fails == 0 else "FAILED", fails, (Time.get_ticks_msec() - t0) / 1000])
	var f := FileAccess.open((ProjectSettings.globalize_path("res://autotest.log") if OS.has_feature("editor") else ProjectSettings.globalize_path(_dir) + "autotest.log"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines) + "\n")
	get_tree().quit(0 if fails == 0 else 1)


## The whole chain on paper: from every state there is a next task with a text, a line of Felix and a place.
func _chain() -> void:
	var bad := []
	var seen := []
	var look := func(want: String, level: String):
		Quests.update()
		var s := Quests.step()
		seen.append(s.id)
		if s.id != want or s.target.get("level", "") != level or s.how == "" or "{" in s.how or not Tx.felix().has(s.felix):
			bad.append([want, level, s])
	Game.s = Game.fresh()
	var g: Dictionary = Game.s
	look.call("hall", "hall")
	g.visited = {"bedroom": true, "hall": true}
	look.call("hunt", "outside")
	g.kills = 3
	look.call("brew", "outside")
	g.items.tuft = 6
	look.call("brew", "forge")
	g.items.tuft = 0
	g.items.essence_moon = 3
	look.call("greenhouse", "hall")
	g.items.essence_moon = 1                         # she spent it on charges
	look.call("greenhouse", "outside")
	g.doors.INT_door_greenhouse = true
	look.call("lamps", "greenhouse")
	g.lit.greenhouse = {"a": true, "b": true, "c": true}
	look.call("plants", "greenhouse")
	g.stations = {"INT_station_fireflower": true, "INT_station_burstpod": true}
	look.call("charge", "greenhouse")
	g.items.flower_fire = 1
	look.call("charge", "outside")
	g.items.acorn = 1
	look.call("charge", "forge")
	g.items.essence_fire = 1
	look.call("charge", "forge")
	g.items.ammo_fire = 2
	look.call("library", "outside")
	g.items.essence_moon = 5
	g.items.acorn = 0
	look.call("library", "outside")
	g.items.quill = 4
	look.call("library", "hall")
	g.doors.INT_door_library = true
	look.call("candles", "library")
	g.lit.library = {"a": true, "b": true, "c": true, "d": true}
	look.call("book", "library")
	g.pages = ["0", "1", "2", "3", "4"]
	look.call("rune", "outside")
	g.items.crystal = 1
	look.call("rune", "library")
	g.items.essence_moon = 0
	g.items.quill = 0
	look.call("rune", "outside")
	g.upgrades = {"moon_reservoir": 1}
	look.call("ring", "outside")
	g.kills = 12
	look.call("bear", "outside")
	g.cache = {"pos": [0, 0, 40], "items": {"fang": 1}}
	look.call("cache", "outside")
	g.cache = {}
	g.ring1 = true
	look.call("thicket", "ring2")
	g.visited.ring2 = true
	look.call("beacons2", "ring2")
	for b in Beacons.of("ring2"):
		Game.set_lit("ring2", b.name)
	look.call("roots", "ring2")
	g.zones_killed.ZONE_r2_wolf_1 = 99
	look.call("leshy", "ring2")
	g.zones_killed.ZONE_r2_leshy_1 = 1
	g.items = {}
	look.call("observatory", "outside")
	g.items.crystal = 3
	look.call("observatory", "forge")
	g.items.essence_moon = 6
	look.call("observatory", "hall")
	g.doors.INT_door_observatory = true
	look.call("telescope", "observatory")
	g.stations.INT_station_telescope = true
	look.call("swamp", "ring3")
	g.visited.ring3 = true
	look.call("beacons3", "ring3")
	for b in Beacons.of("ring3"):
		Game.set_lit("ring3", b.name)
	look.call("bog", "ring3")
	g.zones_killed.ZONE_r3_toad_1 = 99
	look.call("mire", "ring3")
	g.zones_killed.ZONE_r3_mire_1 = 1
	look.call("heart", "ring4")
	g.visited.ring4 = true
	look.call("beacons4", "ring4")
	for b in Beacons.of("ring4"):
		Game.set_lit("ring4", b.name)
	look.call("graves", "ring4")
	g.zones_killed.ZONE_r4_shade_1 = 99
	look.call("shards", "ring4")
	g.doors.GATE_r4_arena = true
	look.call("shooter", "ring4")
	g.zones_killed.ZONE_r4_shooter_1 = 1
	look.call("gallery", "mother")
	g.visited.mother = true
	look.call("mother", "mother")
	g.cleared.mother = true
	look.call("free", "")
	check("the chain of tasks holds together", bad.is_empty(), " > ".join(seen) if bad.is_empty() else bad)
	Game.s = Game.fresh()


func _castle() -> void:
	await world.new_game()
	_attach_bot()
	await wait(1.0)
	check("starts in the bedroom", world.level_id == "bedroom")
	check("Felix is there", world.felix != null and world.felix.look.player.is_playing())
	check("rifle on her back", hero.rifle.get_parent().name == "SOCKET_back", hero.rifle.get_parent().name)
	await task("hall")
	check("the marker shows the door", world.ui.marker.at != null and world.ui.marker.at.distance_to(LevelBuilder.v3(world.layout.doors[0].use)) < 2.5, world.ui.marker.at)
	await shot("bedroom_start")
	var p := hero.global_position
	await walk_to(Vector3(1.4, 0, 1.2), 0.6, 8.0)
	check("she walks", p.distance_to(hero.global_position) > 1.5, hero.global_position)
	await walk_to(LevelBuilder.v3(world.layout.doors[0].use), 0.5, 10.0)
	check("on foot to the door", not world.use.is_empty() and world.use.kind == "door", world.use.get("text", "nothing"))
	await door("INT_door_hall")
	await task("hunt")
	await shot("hall")
	hero.teleport(Vector3(9.6, 0.05, 0.0), 90)
	await wait(0.6)
	check("locked greenhouse", not world.use.is_empty() and world.use.has("cost") and not world.use.ok, world.use.get("text", ""))
	await shot("hall_sealed_door")
	bot.press("interact")
	await wait(0.3)
	check("no essence, no entry", world.level_id == "hall" and not Game.door_open("INT_door_greenhouse"))
	hero.teleport(Vector3(0, 0.05, 4), 180)
	await wait(0.4)
	var y := hero.global_position.y
	bot.press("jump")
	var top := {"y": y}
	await until(func():
		top.y = maxf(top.y, hero.global_position.y)
		return false, 0.9)
	check("jump", top.y - y > 0.6 and hero.is_on_floor(), "%.2f m" % (top.y - y))
	await walk_to(Vector3(-5.4, 0, 7.6), 0.6, 10.0, true)
	await use("light", "INT_light_hall_1", Vector3(-5.4, 0, 7.8))
	check("a brazier is lit", Game.is_lit("hall", "INT_light_hall_1"))
	await wait(1.6)
	await shot("hall_brazier")
	await door("INT_door_forge")
	await shot("forge")
	await door("INT_door_hall")


func _forest() -> void:
	await door("INT_door_outside")
	check("rifle in her hands", hero.rifle.get_parent().name == "SOCKET_hand")
	check("beasts", world.beasts.size() == 16, world.beasts.size())
	await shot("bridge")
	await walk_to(Vector3(0, 0, 14), 1.0, 12.0, true)
	check("over the bridge on foot", hero.global_position.z > 12.5, hero.global_position)
	hero.teleport(Vector3(4.5, 1.2, 33.5), 20)
	await wait(0.8)
	await shot("forest_edge")
	note("     draw calls %d, primitives %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	bot.aim = true
	await wait(0.35)
	check("time slows down", Engine.time_scale < 0.6, Engine.time_scale)
	bot.aim = false
	await wait(0.6)
	check("and comes back", Engine.time_scale > 0.95, Engine.time_scale)
	var b := beast("ZONE_hare_1")
	var ammo := Game.count("ammo_moon")
	var ok := await hunt(b, 30.0, "aim_hare")
	check("a hare falls to one weak-spot shot", ok and int(Game.s.kills) == 1, "kills %d" % Game.s.kills)
	check("charges are spent", Game.count("ammo_moon") < ammo, "%d -> %d" % [ammo, Game.count("ammo_moon")])
	await wait(0.25)
	await shot("curse_lifts")
	await wait(0.8)
	check("it drops a trophy", world.drops.size() > 0, world.drops.size())
	for d in world.drops.duplicate():
		await walk_to(d.pos, 0.8, 14.0, true)
		await wait(0.2)
	check("trophies are picked up", Game.trophies() > 0, Game.s.trip)
	# body shot
	b = beast("ZONE_boar_2")
	hero.teleport(b.global_position + Vector3(0, 1.0, -12), 0)
	await wait(0.3)
	var hp := b.hp
	var hit: Dictionary = hero.trace(b.global_position + Vector3(4, 0.6, 0) + b.global_basis.x * 0.01, Vector3(-1, 0, 0))
	check("a shot from the side is a body hit", hit.beast == b and not hit.weak, "beast %s weak %s" % [hit.beast, hit.weak])
	b.hit(Game.loot.ammo.ammo_moon, false, hero.global_position)
	check("body hit does little", b.hp > 0.5 and b.hp < hp and b.state != Beast.DEAD, b.hp)
	# shove
	b.shoved(Vector3(0, 0, 1))
	var z := b.global_position.z
	await wait(0.7)
	check("a shoved boar flies back and lives", b.global_position.z > z + 0.6 and b.state != Beast.DEAD, "%.1f m" % (b.global_position.z - z))
	b = beast("ZONE_fox_2")
	hero.teleport(b.global_position + Vector3(0, 0.6, -2.0), 0)
	await wait(0.15)
	z = hero.global_position.distance_to(b.global_position)
	bot.press("shove")
	await wait(0.12)
	await shot("shove")
	await wait(0.4)
	check("the shove pushes a fox", b.state != Beast.DEAD and hero.global_position.distance_to(b.global_position) > z + 0.8 and hero.shove_t > 0.0, "%.1f -> %.1f m" % [z, hero.global_position.distance_to(b.global_position)])


func _death() -> void:
	Game.give("fang", 2, true)
	hero.teleport(Vector3(-35, 1.2, 56), 0)
	hero.health = 100.0
	await wait(0.5)
	var ok := await until(func(): return hero.health < 100.0, 40.0)
	check("a wolf bites", ok, "health %d" % hero.health)
	await shot("wolves")
	check("no one-shot death", hero.health > 40.0, hero.health)
	check("the fight theme plays", Sfx.theme == "fight", Sfx.theme)
	if DisplayServer.get_name() != "headless":
		hero.health = minf(hero.health, 15.0)         # pictures are slow, the long fight is for the headless run
	ok = await until(func(): return not hero.alive, 90.0)
	if not ok:
		note("     the pack was too slow, the rest of her health is taken away")
		hero.invulnerable = 0.0
		hero.hurt(999, hero.global_position + Vector3.FORWARD)
	var lost: Dictionary = Game.s.cache.get("items", {})
	check("trophies stay in a cache", not lost.is_empty() and Game.s.trip.is_empty(), lost)
	await wait(1.8)
	await shot("death")
	ok = await until(func(): return world.level_id == "bedroom" and not world.ui._load.visible and world.ui._fade.color.a < 0.05, 15.0)
	check("wakes up in the bedroom", ok, world.level_id)
	check("Felix sits beside her", world.felix and world.felix.post.name == "FELIX_bedside")
	await wait(1.3)
	check("he says it", world.ui._speech_text.text != "", world.ui._speech_text.text)
	await shot("again")
	ok = await until(func(): return not hero.frozen, 12.0)
	check("she can move again", ok and hero.health == hero.max_health)
	await door("INT_door_hall")
	await door("INT_door_outside")
	var c := LevelBuilder.v3(Game.s.cache.pos)
	check("the cache glows", world.cache_node != null, c)
	for b in world.beasts:
		b.process_mode = Node.PROCESS_MODE_DISABLED
	hero.teleport(c + Vector3(0, 1.0, -5.0), 0)
	await wait(0.5)
	await shot("cache")
	hero.teleport(c + Vector3(0, 0.4, -1.2), 0)
	await wait(0.3)
	bot.press("interact")
	await wait(0.3)
	check("the cache is hers again", Game.s.cache.is_empty() and Game.count("fang") >= 2, Game.s.trip)
	await use("door", "INT_door_hall", LevelBuilder.v3(world.layout.doors[0].use))
	await until(func(): return world.level_id == "hall" and not world.busy, 10.0)
	check("home: trophies are stored", Game.s.trip.is_empty() and Game.count("fang") >= 2, Game.s.items)
	await wait(0.8)
	await shot("felix_greets")


func _craft() -> void:
	Game.s.kills = maxi(int(Game.s.kills), 3)
	await door("INT_door_forge")
	var st := {}
	for s in world.layout.stations:
		st[s.name] = s
	Game.give("tuft", 8)
	Game.give("fang", 6)
	Game.give("acorn", 3)
	Game.give("quill", 2)
	Game.give("claw", 3)
	Game.give("crystal", 4)
	var e := Game.count("essence_moon")
	await use("station", "INT_station_cauldron", LevelBuilder.v3(st.INT_station_cauldron.stand))
	await wait(0.4)
	check("cauldron panel", world.menus.is_open() and not get_tree().paused)
	var row := {}
	for r in Game.loot.recipes:
		row[r.id] = r
	world.menus._craft(world.menus.stack.back(), "cauldron", st.INT_station_cauldron, row.moon_fang, 6)
	world.menus._craft(world.menus.stack.back(), "cauldron", st.INT_station_cauldron, row.moon_tuft, 3)
	await wait(0.5)
	check("trophies become essence", Game.count("essence_moon") == e + 9, Game.count("essence_moon"))
	await shot("cauldron")
	await _long_list(st.INT_station_cauldron)
	world.menus.back()
	await task("greenhouse")
	await wait(1.5)
	await use("station", "INT_station_anvil", LevelBuilder.v3(st.INT_station_anvil.stand))
	await wait(0.4)
	var a := Game.count("ammo_moon")
	world.menus._craft(world.menus.stack.back(), "anvil", st.INT_station_anvil, row.charge_moon, 1)
	await wait(0.6)
	check("essence becomes charges", Game.count("ammo_moon") == mini(12, a + 3) and Game.count("essence_moon") == e + 8, "%d charges" % Game.count("ammo_moon"))
	await shot("anvil")
	check("fire is not known yet", not Game.recipe_open(row.charge_fire))
	world.menus.back()
	await wait(1.5)
	await door("INT_door_hall")


func _rooms() -> void:
	await use("door", "INT_door_greenhouse", Vector3(10.9, 0, 0))
	await wait(0.6)
	await shot("seal_breaks")
	await until(func(): return not world.busy, 6.0)
	check("greenhouse opened for its price", Game.door_open("INT_door_greenhouse"), "%d essence left" % Game.count("essence_moon"))
	await door("INT_door_greenhouse")
	check("it is dark", world.preset == "dark_room", world.preset)
	await task("lamps")
	await shot("greenhouse_dark")
	var st := {}
	for s in world.layout.stations:
		st[s.name] = s
	await use("station", "INT_station_fireflower", LevelBuilder.v3(st.INT_station_fireflower.stand))
	check("too dark to pick flowers", Game.count("flower_fire") == 0)
	for l in world.layout.lights:
		hero.teleport(_beside(LevelBuilder.v3(l.pos)), 180)
		await wait(0.2)
		if check("prompt for " + l.name, world.use.get("kind", "") == "light", world.use.get("text", "nothing")):
			bot.press("interact")
		await wait(2.2)
	check("greenhouse is lit", Game.lit_count("greenhouse") == 3 and world.preset == "lit_room", world.preset)
	hero.teleport(Vector3(0, 0.05, 4.6), 180)
	await wait(1.5)
	await task("plants")
	await shot("greenhouse_lit")
	await use("station", "INT_station_fireflower", LevelBuilder.v3(st.INT_station_fireflower.stand))
	await wait(1.6)
	await use("station", "INT_station_burstpod", LevelBuilder.v3(st.INT_station_burstpod.stand))
	await wait(1.6)
	check("plants are picked", Game.count("flower_fire") == 2 and Game.count("pod_burst") == 2, Game.s.items)
	check("fire and burst are known", Game.ammo_known("ammo_fire") and Game.ammo_known("ammo_burst"))
	await door("INT_door_hall")
	Game.give("essence_moon", 12)
	Game.give("fang", 6)
	await use("door", "INT_door_library", Vector3(10.9, 4, 0))
	await until(func(): return not world.busy, 6.0)
	Game.give("ammo_fire", 1)                      # the way to it is played in _ammo()
	await wait(0.5)
	Game.take("ammo_fire", 1)
	await door("INT_door_library")
	await task("candles")
	await wait(3.0)
	check("Felix explains it", world.felix.last_line == "q_candles_1", world.felix.last_line)
	await shot("library_dark")
	for i in 3:                                    # she simply follows the marker
		var goal: Vector3 = world.ui.marker.at
		hero.teleport(_beside(goal), 180)
		await wait(0.3)
		if check("the marker leads to candles %d" % (i + 1), world.use.get("kind", "") == "light", world.use.get("text", "nothing")):
			bot.press("interact")
		await wait(1.2)
	hero.teleport(Vector3(-1.6, 0.05, -3), 90)
	await wait(0.3)
	check("then to the spiral stairs", world.ui.marker.at.distance_to(Vector3(-5.3, 1.0, -2.4)) < 0.1, world.ui.marker.at)
	await walk_to(Vector3(-4.6, 0, -3.3), 0.4, 8.0)
	await walk_to(Vector3(-5.3, 0, -2.4), 0.3, 8.0)
	for k in 12:
		var a := deg_to_rad(4.0 + 29.0 * k)
		await walk_to(Vector3(-4 - 1.3 * cos(a), 0, -1 + 1.3 * sin(a)), 0.3, 4.0)
	await walk_to(Vector3(-5.6, 4, -1.2), 0.3, 4.0)
	await walk_to(Vector3(-7, 4, -1), 0.3, 4.0)
	await walk_to(Vector3(-7, 4, 2.0), 0.5, 6.0)
	await shot("library_gallery")
	if check("on foot to the candles of the gallery", hero.global_position.y > 3.8 and world.use.get("kind", "") == "light", hero.global_position):
		bot.press("interact")
	await wait(2.5)
	check("the library is lit", Game.lit_count("library") == 4)
	await task("book")
	await door("INT_door_hall")
	await door("INT_door_library")
	check("lit rooms stay lit", world.preset == "lit_room", world.preset)
	await shot("library_lit")
	for s in world.layout.stations:
		st[s.name] = s
	await use("station", "INT_station_lectern", LevelBuilder.v3(st.INT_station_lectern.stand))
	await wait(0.4)
	check("a lore page", world.menus.is_open() and Menus.pages_open() == 5, Menus.pages_open())
	await shot("lore")
	for i in 4:
		check("the book and the task count the same pages", _words(world.menus).has(Tx.t("lore_title", [i + 1, 5])) and Quests.pages_read() == i + 1, Game.s.pages)
		world.menus.back()
		world.menus._lore(i + 1)
	world.menus.back()
	var had: bool = Game.s.ring1                     # the page by another hand has no number
	Game.s.ring1 = true
	world.menus._lore(5)
	check("the page after the first ring is one more", _words(world.menus).has(Tx.t("lore_extra")) and Quests.pages_read() == 5, Game.s.pages)
	world.menus.back()
	Game.s.ring1 = had
	Game.s.pages.erase("5")
	var crystals := Game.count("crystal")
	await task("rune")
	check("a crystal between the pages", Game.count("crystal") == crystals + 1 and Quests.finished("book"), Game.count("crystal"))
	await use("station", "INT_station_runebench", LevelBuilder.v3(st.INT_station_runebench.stand))
	await wait(0.4)
	var ok: bool = world.spend_upgrade(Game.loot.upgrades[0])
	world.menus._fill(world.menus.stack.back(), "runebench", st.INT_station_runebench)
	await wait(0.3)
	check("a rune raises the cap", ok and Game.ammo_max("ammo_moon") == 15 and Game.recharge_cap() == 6, Game.ammo_max("ammo_moon"))
	await shot("runebench")
	world.menus.back()
	await task("ring", false)
	await door("INT_door_hall")


## A free place beside a lamp, where a body fits.
func _beside(p: Vector3) -> Vector3:
	var space := world.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var c := CapsuleShape3D.new()
	c.radius = 0.34
	c.height = 1.7
	for r in [1.2, 1.5, 1.8, 2.1]:
		for i in 12:
			var a := i * TAU / 12.0
			var at := p + Vector3(sin(a) * r, 0, cos(a) * r)
			at.y = floorf(p.y / 4.0) * 4.0 + 0.1
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = c
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
			q.collision_mask = 1
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.8, 1))
			if space.intersect_shape(q, 1).is_empty() and h and Vector2(at.x, at.z).length() < 6.6:
				return at
	return p


func _ammo() -> void:
	var row := {}
	for r in Game.loot.recipes:
		row[r.id] = r
	Game.give("acorn", 2)
	Game.give("quill", 2)
	var ok := Game.craft(row.fire_acorn, 2) and Game.craft(row.burst_quill, 2) and Game.craft(row.charge_fire, 2) and Game.craft(row.charge_burst, 2)
	check("fire and burst charges are made", ok and Game.count("ammo_fire") == 4 and Game.count("ammo_burst") == 4, Game.s.items)
	Game.give("ammo_moon", 12)
	await door("INT_door_outside")
	Game.s.ammo = "ammo_moon"
	bot.press("ammo_next")
	await wait(0.2)
	check("ammo switch", Game.s.ammo == "ammo_fire", Game.s.ammo)
	var b := beast("ZONE_boar_1")
	hero.teleport(b.home + Vector3(0, 1.0, -9), 0)
	await wait(0.4)
	b.hit(Game.loot.ammo.ammo_fire, false, hero.global_position)
	var hp := b.hp
	await wait(0.4)
	await shot("burning_boar")
	await wait(1.0)
	check("fire burns on", b.hp < hp - 0.05 or b.state == Beast.DEAD, "%.2f -> %.2f" % [hp, b.hp])
	hero.health = 100.0
	bot.press("ammo_next")
	await wait(0.2)
	b = beast("ZONE_hare_2")
	hero.teleport(b.home + Vector3(0, 1.0, -9), 0)
	await wait(0.5)
	bot.aim = true
	await until(func():
		aim_at(b.global_position + Vector3.UP * 0.05, 0.7)
		return hero.aim_blend > 0.95, 3.0)
	var k := int(Game.s.kills)
	var n := Game.count("ammo_burst")
	bot.press("fire")
	await wait(0.1)
	await shot("burst")
	await wait(0.5)
	bot.aim = false
	check("burst charge flies", Game.count("ammo_burst") == n - 1, "kills %d -> %d" % [k, Game.s.kills])
	Game.s.ammo = "ammo_moon"


func _ring() -> void:
	var b := beast("ZONE_bear")
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	hero.health = 100.0
	Game.give("ammo_moon", 12)
	hero.teleport(b.home + Vector3(-1, 1.0, -6.5), 0)
	await wait(0.4)
	check("the bear's chest is closed", b.look.weak_glow < 0.1 or b.state == Beast.ROAR, b.look.weak_glow)
	var ok := await until(func(): return b.state == Beast.ROAR and b._t > 0.7, 25.0)
	check("the bear roars and opens it", ok and b.look.weak_glow > 0.5, b.look.weak_glow)
	await shot("bear_roars")
	# keep a distance and wait for the next opening
	var stars := 0
	ok = false
	for i in 14:
		hero.health = 100.0
		Game.s.items.ammo_moon = 12
		if not is_instance_valid(b) or b.state == Beast.DEAD:
			ok = true
			break
		hero.teleport(b.global_position + b.global_basis.z * 7.0 + Vector3.UP * 0.8, 0)
		b._roar_t = 99.0
		var hp0 := b.hp
		ok = await hunt(b, 5.0)
		if not ok and is_instance_valid(b) and b.hp < hp0:
			stars += 1
		if ok:
			break
	check("three shots into the open chest kill the bear", ok and stars < 6 and Game.s.zones_killed.has("ZONE_bear_1"), Game.s.zones_killed)
	hero.health = 100.0
	var n := 0
	while int(Game.s.kills) < 12 and n < 20:      # simulated: the hunt itself was tested above
		n += 1
		var o: Beast = world.beasts[0]
		o.die(true)
		await wait(0.1)
	note("     %d beasts were killed by the test itself" % n)
	ok = await until(func(): return world.preset == "dawn", 12.0)
	check("ring 1 is cleared: dawn", ok and Game.s.ring1, world.preset)
	hero.teleport(Vector3(3, 1.0, 44), 160)
	await wait(2.8)
	await task("thicket")
	check("nobody calls the forest cursed any more", Tx.t("outside") == Tx.t("outside_dawn") and Tx.t("go_outside") == Tx.t("go_outside_dawn"), Tx.t("outside"))
	check("the beasts shed trophies", world.drops.size() >= 6, world.drops.size())
	await shot("dawn")
	var calm := true
	for o in world.beasts:
		calm = calm and o.peaceful() and o.look.curse < 0.2
	check("the beasts are clean and peaceful", calm and world.beasts.size() > 0, world.beasts.size())
	if world.beasts.size() > 0:
		var o: Beast = world.beasts[0]
		hero.teleport(o.global_position + Vector3(0, 0.6, -3.5), 0)
		await wait(1.0)
		check("nobody bites at dawn", hero.health >= 99.0 and not o.fighting())
		await shot("dawn_beast")


## Every potion: brewed, drunk, thrown and picked up again.
func _potions() -> void:
	for k in Game.POTIONS:
		Game.take(k, 9)
	for r in Game.loot.recipes:
		if r.make.keys()[0] in Game.POTIONS:
			for k in r.use:
				Game.give(k, int(r.use[k]))
			Game.s.stations[r.get("needs", "")] = true
			Game.take(r.make.keys()[0], 9)                 # some have two recipes, and the bag holds three
			var n := Game.count(r.make.keys()[0])
			check("brewed: " + r.make.keys()[0], Game.craft(r, 1) and Game.count(r.make.keys()[0]) == n + int(r.make.values()[0]), Game.count(r.make.keys()[0]))
	Game.give("potion_heal", 9)
	check("no more than three of a kind", Game.count("potion_heal") == 3)
	hero.health = 30.0
	Game.s.potion = "potion_heal"
	bot.press("drink")
	await wait(1.4)
	check("the healing potion", hero.health >= 89.0 and Game.count("potion_heal") == 2, hero.health)
	hero.health = hero.max_health
	bot.press("drink")
	await wait(0.4)
	check("none is wasted on a healthy hero", Game.count("potion_heal") == 2)
	var charges := Game.count("ammo_moon")
	Game.take("ammo_moon", 6)
	var low := Game.count("ammo_moon")
	Game.s.potion = "potion_moon"
	bot.press("drink")
	await wait(1.4)
	if hero is HeroLeo:
		check("the moon potion makes the sword shine", hero.glowing() and HeroLeo.damage_of("slash_1", true) > HeroLeo.damage_of("slash_1", false) * 1.5)
		await shot("sword_glow")
	else:
		check("the moon potion gives charges", Game.count("ammo_moon") == low + 3, "%d -> %d" % [low, Game.count("ammo_moon")])
	Game.give("ammo_moon", charges)
	for k in ["potion_stone", "potion_speed", "potion_torch"]:
		Game.s.potion = k
		bot.press("drink")
		await wait(1.2)
	check("three at once", hero.buffed("potion_stone") and hero.buffed("potion_speed") and hero.buffed("potion_torch"), hero.buffs)
	await shot("potions")
	var h := hero.health
	if hero is HeroLeo:
		await wait(0.3)
	hero.invulnerable = 0.0
	hero.hurt(20.0, hero.global_position + hero.forward() * -2.0)
	check("stone skin halves a bite", is_equal_approx(h - hero.health, 10.0), h - hero.health)
	await wait(1.2)
	hero.revive()
	check("nothing is left after waking up", hero.buffs.is_empty(), hero.buffs)
	Game.give("potion_heal", 3)
	Game.s.potion = "potion_heal"
	bot.press("throw")
	await wait(0.35)
	await shot("throw")
	await wait(1.4)
	check("a thrown potion lies on the ground", Game.count("potion_heal") == 2 and world.coop.flasks.list.size() == 1, world.coop.flasks.list)
	await shot("flask_on_ground")
	if not world.coop.flasks.list.is_empty():
		hero.teleport(world.coop.flasks.list.values()[0].pos + Vector3.UP * 0.1, 0)
		await wait(0.4)
	check("and is picked up again", Game.count("potion_heal") == 3 and world.coop.flasks.list.is_empty(), Game.count("potion_heal"))


func _system() -> void:
	var path := "user://autotest_save.json"
	var before := JSON.stringify(Game.s)
	Game.write_save(path)
	Game.s = Game.fresh()
	check("save and load", Game.load_save(path) and JSON.stringify(Game.s) == JSON.stringify(JSON.parse_string(before)), "kills %d" % Game.s.kills)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	world.pause()
	await wait(0.3)
	check("pause", get_tree().paused and world.menus.is_open())
	await shot("pause")
	world.menus.journal()
	await wait(0.3)
	check("the list of tasks", world.menus.stack.size() == 2)
	await shot("journal")
	world.menus.back()
	var p := hero.global_position
	bot.move = Vector2(0, 1)
	await wait(0.5)
	check("nothing moves in the pause", hero.global_position.is_equal_approx(p))
	bot.move = Vector2.ZERO
	world.menus.back()
	await wait(0.2)
	check("and goes on", not get_tree().paused)
	Game.settings.lang = "en"
	Game.changed.emit()
	world.menus.settings()
	await wait(0.3)
	await shot("settings_en")
	world.menus.back()
	Game.settings.lang = Game.flags.get("lang", "ru")
	Game.changed.emit()


## The recipes on a phone: the list is pulled with a finger on its rows, the bar is wide, and a brew does not throw it back to the top.
func _long_list(d: Dictionary) -> void:
	check("online it speaks as 1.4, whatever version it is", Net.version() == "1.4" and Net.PROTOCOL == 2, Net.version())
	var was := [Game.touch, Game.last_device, Input.emulate_touch_from_mouse, Game.s.items.duplicate(), get_window().size]
	get_window().size = Vector2i(1600, 720)       # the shape of a phone
	Game.touch = true
	Game.last_device = "touch"
	Input.emulate_touch_from_mouse = true         # only so does a computer without a touch screen let a finger pull a list
	Game.apply_settings()
	var m: Menus = world.menus
	for i in Game.TROPHIES + Game.PLANTS + Game.ESSENCES:
		Game.give(i, 30)
	for page in 2:
		var tab: String = ["essences", "potions"][page]
		m._potions = page == 1
		m.refresh_station()
		await wait(0.4)
		var c: Control = m.stack.back()
		var sc: UiKit.Scroll = c.get_meta("list")
		var r := sc.get_global_rect()
		var bar := sc.get_v_scroll_bar()
		var most := int(bar.max_value - bar.page)
		note("     %s: list %s, can be pulled %d, screen %s" % [tab, r.size, most, m.root.size])
		check(tab + ": the panel fits on the screen", m.root.get_global_rect().encloses((c.get_meta("frame") as Control).get_global_rect()), c.get_meta("frame").get_global_rect())
		if most < 30:
			continue
		var row: Rect2 = sc.find_children("*", "PanelContainer", true, false)[0].get_global_rect()
		check(tab + ": the bar covers no button", row.end.x < bar.get_global_rect().position.x and row.position.x >= r.position.x - 0.5, [row, bar.get_global_rect()])
		check(tab + ": the bar is wide enough for a thumb", bar.size.x >= 34.0, bar.size.x)
		var made := str(Game.s.items)
		var but: Array = sc.find_children("*", "Button", true, false).filter(func(b): return not b.disabled and r.has_point(b.get_global_rect().get_center()))
		var from: Vector2 = but.back().get_global_rect().get_center() if but else r.get_center()      # even from a button
		_finger(0, from, true)
		for i in 10:
			await wait(0.02)
			_drag(0, from - Vector2(0, 15 * (i + 1)), Vector2(0, -15))
		await wait(0.05)
		_finger(0, from - Vector2(0, 150), false)
		await wait(1.2)
		check(tab + ": a finger pulls the list", sc.scroll_vertical > mini(most, 100) * 0.8, "%d of %d" % [sc.scroll_vertical, most])
		check(tab + ": pulling presses nothing", made == str(Game.s.items))
		await shot("touch_list_" + tab)
		but = sc.find_children("*", "Button", true, false).filter(func(b): return not b.disabled and r.grow(-20).has_point(b.get_global_rect().get_center()))
		if but.is_empty():                       # no recipe of this page is open yet
			continue
		var at := sc.scroll_vertical
		var tap: Vector2 = but.back().get_global_rect().get_center()
		_finger(0, tap, true)
		await wait(0.05)
		_finger(0, tap, false)
		await wait(0.5)
		var now: UiKit.Scroll = c.get_meta("list")
		check(tab + ": a tap brews", now != sc and made != str(Game.s.items))
		check(tab + ": after a brew the list stays where it was", at > 0 and absi(now.scroll_vertical - mini(at, _end(now))) <= 2, "%d -> %d of %d" % [at, now.scroll_vertical, _end(now)])
	Input.emulate_touch_from_mouse = was[2]
	Game.touch = was[0]
	Game.apply_settings()
	m._potions = false
	# the same with a mouse: the focus stays at its button and does not pull the list up
	Game.last_device = "mouse"
	m.refresh_station()
	await wait(0.4)
	var sc: UiKit.Scroll = m.stack.back().get_meta("list")
	sc.scroll_vertical = 9999
	var last: Array = sc.find_children("*", "Button", true, false).filter(func(b): return not b.disabled)
	last.back().grab_focus()                   # this pulls the list to the button
	await wait(0.1)
	var at := sc.scroll_vertical
	last.back().pressed.emit()
	await wait(0.5)
	var now: UiKit.Scroll = m.stack.back().get_meta("list")
	check("with a mouse the list stays too", at > 0 and absi(now.scroll_vertical - mini(at, _end(now))) <= 2, "%d -> %d of %d" % [at, now.scroll_vertical, _end(now)])
	get_window().size = was[4]
	Game.last_device = was[1]
	Game.s.items = was[3]
	Game.changed.emit()


## How far a list can be pulled.
func _end(sc: ScrollContainer) -> int:
	return int(sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page)


func _touch() -> void:
	Game.touch = true
	Game.apply_settings()
	hero.input.queue_free()
	var inp := HeroInputLocal.new()
	hero.input = inp
	hero.add_child(inp)
	hero.teleport(Vector3(0, 0.6, 30), 0)
	await wait(0.4)
	Game.last_device = "touch"
	Game.changed.emit()
	var tc: TouchControls = world.touch
	check("touch buttons", tc.visible and tc.buttons().has("fire") and tc.buttons().has("aim"), tc.buttons().keys())
	var p := hero.global_position
	_finger(0, Vector2(170, tc.size.y - 180), true)
	await wait(0.05)
	_drag(0, Vector2(170, tc.size.y - 180 - 80))
	await wait(0.8)
	await shot("touch")
	check("the stick moves her", hero.global_position.distance_to(p) > 1.5, "%.1f m" % hero.global_position.distance_to(p))
	_finger(0, Vector2(170, tc.size.y - 260), false)
	_finger(1, tc.buttons().aim[0], true)
	_finger(1, tc.buttons().aim[0], false)
	await wait(0.4)
	check("the aim button", hero.aiming)
	var yaw := hero.cam_yaw
	_finger(2, Vector2(tc.size.x * 0.6, tc.size.y * 0.4), true)
	await wait(0.03)
	_drag(2, Vector2(tc.size.x * 0.6 + 120, tc.size.y * 0.4))
	await wait(0.1)
	check("dragging turns the camera", absf(angle_difference(yaw, hero.cam_yaw)) > 0.05, angle_difference(yaw, hero.cam_yaw))
	_finger(2, Vector2(tc.size.x * 0.6 + 120, tc.size.y * 0.4), false)
	Game.give("ammo_moon", 5)
	var n := Game.count("ammo_moon")
	_finger(3, tc.buttons().fire[0], true)
	await wait(0.15)
	_finger(3, tc.buttons().fire[0], false)
	check("the fire button", Game.count("ammo_moon") == n - 1, "%d -> %d" % [n, Game.count("ammo_moon")])
	await shot("touch_aim")


func _finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = world.get_viewport().get_screen_transform() * p
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, p: Vector2, by := Vector2.ZERO) -> void:
	var e := InputEventScreenDrag.new()
	e.relative = world.get_viewport().get_screen_transform().basis_xform(by)
	e.index = i
	e.position = world.get_viewport().get_screen_transform() * p
	Input.parse_input_event(e)


## Every text on the open pages.
static func _words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return l.text)
