class_name World
extends Node3D
## The main scene: title, levels built from JSON, doors with a fade, what can be used where, the hunt, death and the way home.

signal level_ready(id: String)

const BOSS_MOON := 2.2                       ## so much faster the moon loads the rifle while a boss is awake: a fight never ends for want of charges
const PHASE_CHARGES := 3                    ## that Selena gets when a boss goes into the next phase
const PICK_RADIUS := 1.7
const HELPERS := ["lynx", "drowned", "shade", "wolf", "stag", "owl", "fox", "toad", "crawler", "knight"]      ## whom a boss or a beacon calls; the place in this list is a part of the number: only append
const HELPER_NID := 90000
const CALLED_LOOT := 0.4                    ## those carry little

var level: Node3D
var level_id := ""
var beacons: Beacons                       ## the old fires of rings 2 to 4
var wisps: WispField                      ## the lights of the swamp
var portraits := {}                         ## who -> Portrait, in the family gallery
var sleeper: Mother                         ## only in her own room
var dummies: TrainingDummies                ## only in the armoury
var layout := {}
var pop: Population
var felix: Felix
var hero: Hero                             ## the hero of this screen
var ground := "stone"
var ui: Hud
var menus: Menus
var touch: TouchControls
var drops := []                            ## {node, item, count, pos}
var cache_node: Node3D
var beasts: Array[Beast] = []
var playing := false
var busy := false                          ## a door, a death: no pause and no interaction
var use := {}                              ## what E does now: {kind, name, text, ...}
var preset := ""
var coop: Coop                             ## the second player, see coop.gd
var story: Story                           ## the short scenes, see story.gd

var _arrive: Variant = null                ## a guest appears near this point, not at a door
var _interactables := []
var _t := 0.0
var _fell_at := -99.0
var _respawn_t := 0.0
var _save_t := 0.0
var _hit_stop := 0.0
var _hint_t := 0.0
var _quiet_t := 0.0
var _loaded := {}
var _boss_phase := 99
var _dawn_running := false
var step := {}                             ## the task of the moment, see Quests.step()
var _quest_t := 0.0
var _quest_say := ""                       ## the group of lines Felix still has to say about it
var _quest_pause := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("world")
	randomize()
	ui = Hud.new()
	ui.world = self
	add_child(ui)
	touch = TouchControls.new()
	touch.world = self
	ui.add_child(touch)
	menus = Menus.new()
	menus.world = self
	add_child(menus)
	story = Story.new()
	story.world = self
	add_child(story)
	coop = Coop.new(self)
	add_child(coop)
	ui.pair.coop = coop
	ui.pair.touch = touch
	Game.settings_changed.connect(_quality)
	if Game.flags.has("autotest"):
		var t: Node = load("res://scripts/autotest%s.gd" % ("_leo" if Game.hero_id == "leo" else "")).new()
		t.world = self
		add_child(t)
	elif Game.flags.has("duel"):
		var t: Node = load("res://scripts/duel.gd").new()
		t.world = self
		add_child(t)
	elif Game.flags.has("rings"):
		var g: GDScript = load("res://scripts/ring_test.gd")
		if g == null or not g.can_instantiate():      # a mistake in the test: say so and leave
			get_tree().quit(2)
			return
		var t: Node = g.new()
		t.world = self
		add_child(t)
	elif Game.flags.has("whole"):
		var g: GDScript = load("res://scripts/%s.gd" % ("whole_pair" if Game.flags.has("coop") else "whole_test"))
		if g == null or not g.can_instantiate():
			get_tree().quit(2)
			return
		var t: Node = g.new()
		t.world = self
		add_child(t)
	elif Game.flags.has("tour"):
		var t: Node = load("res://scripts/tour.gd").new()
		t.world = self
		add_child(t)
	elif Game.flags.has("story"):
		var t: Node = load("res://scripts/story_test.gd").new()
		t.world = self
		add_child(t)
	elif Game.flags.has("coop"):
		var t: Node = load("res://scripts/%s.gd" % ("ring_pair" if Game.flags.has("ring") else "coop_test")).new()
		t.world = self
		add_child(t)
	else:
		show_title()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			quit_save()
			get_tree().quit()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if menus and menus.is_open():
				menus.back()
			elif story and story.playing:
				story.skip()
			elif playing:
				pause()
			else:
				get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if playing and not Game.flags.has("autotest") and not Game.flags.has("tour") and not Game.flags.has("coop") and not Game.flags.has("rings") and not Game.flags.has("whole"):
				quit_save()
				if not busy and not menus.is_open():
					pause()


func quit_save() -> void:
	if playing:
		Game.save()


# ------------------------------------------------------------------ title, new game
func show_title() -> void:
	playing = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	_clear_level()
	if hero:
		hero.queue_free()
		hero = null
	ui.visible = false
	Game.slot = ""
	Game.hero_id = "leo" if Game.flags.get("hero", "") == "leo" else "selena"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ambience("")
	Sfx.set_theme("menu")
	coop.at_title()
	menus.title()


## --level=ring2: "new game" and "continue" lead straight there, in a file of its own; what comes before it is done, the bag is full.
func test_level(id: String) -> void:
	Game.slot = "user://test_level.json"
	Game.s = Game.test_state(id)
	await start(id, "MARK_spawn")


func new_game() -> void:
	if Game.flags.has("level"):
		await test_level(str(Game.flags.level))
		return
	Game.s = Game.fresh()
	await start("bedroom", "MARK_respawn")
	coop.files.unpack_gifts()


func continue_game() -> void:
	if Game.flags.has("level"):
		await test_level(str(Game.flags.level))
		return
	if not Game.load_save():
		await new_game()
		return
	Game.bank_trip()
	await start("hall" if Game.s.intro else "bedroom", "MARK_spawn")
	coop.files.unpack_gifts()


## An adventure that was begun with somebody else goes on alone.
func play_adventure(path: String) -> void:
	if not Game.load_save(path):
		return
	CoopFiles.make_own(path)
	Game.bank_trip()
	Game.save()
	await start("hall", "MARK_spawn")


func start(id: String, spawn: String) -> void:
	menus.close_all()
	step = {}
	_quest_say = ""
	Quests.update()                                # what an old save has behind it is not announced
	_make_hero()
	ui.visible = true
	playing = true
	coop.started()
	await go(id, spawn)
	if not Game.s.intro:
		Game.s.intro = true
		await story.play("intro")


## His own walk through the game, open after the last scene; hers stays as it is.
func play_leo(fresh: bool) -> void:
	Game.hero_id = "leo"
	coop.own_game()
	if fresh:
		await new_game()
	else:
		await continue_game()


## This player comes as Leo into the world of another one, beside her.
func start_guest(id: String, at: Vector3, first: Callable) -> void:
	coop.own_game()
	menus.close_all()
	step = {}
	_quest_say = ""
	Quests.update()
	_make_hero()
	ui.visible = true
	playing = true
	coop.started()
	first.call()
	_arrive = at
	await go(id, "MARK_spawn", "join")
	pair_begins()


func _make_hero() -> void:
	if hero:
		hero.remove_from_group("heroes")
		hero.queue_free()
	hero = Hero.make(Game.hero_id)
	hero.input = HeroInputLocal.new()
	hero.add_child(hero.input)
	add_child(hero)
	hero.camera.make_current()
	listen(hero)
	hero.acted.connect(coop.acted)
	if hero is HeroSelena:
		hero.lit_sword.connect(func(_leo): coop.charge_sword())
	hero.died.connect(_on_died)
	hero.hurt_by.connect(func(a: float): ui.hurt(a))
	_jacket()
	hero.sunk.connect(_swallowed)


## The jackets of the armoury: more health for whoever wears one.
func _jacket() -> void:
	var m := Game.effect("health_max", 100.0)
	hero.health += maxf(0.0, m - hero.max_health)
	hero.max_health = m


## What any hero does to the world, the puppet of another player too.
func listen(h: Hero) -> void:
	h.struck.connect(_on_struck.bind(h))
	if h is HeroSelena:
		h.fired.connect(_on_fired.bind(h))
	else:
		h.landed.connect(func(at: Vector3, act: String): strike_gates(at, "lunge" if act == "lunge" else "heavy"))


# ------------------------------------------------------------------ levels
func go(id: String, spawn: String, why := "enter") -> void:
	busy = true
	hero.frozen = true
	var t0 := Time.get_ticks_msec()
	await ui.fade(1.0, 0.25)
	Engine.time_scale = 1.0
	var from := level_id
	var came_back := Game.ring_of(id) == 0 and Game.ring_of(from) > 0
	coop.leaving()
	_clear_level()
	await _load_assets(id)
	_build(id, why)
	hero.armed = armed_in(id)
	hero.in_moonlight = Game.ring_of(id) > 0
	hero.mire = layout.get("mire", {})
	beacons = null
	if not Beacons.of(id).is_empty():
		beacons = Beacons.make(self, id)
		level.add_child(beacons)
	wisps = null
	if layout.has("wisps"):
		wisps = WispField.make(self, layout.wisps)
		level.add_child(wisps)
	var m := level.find_child(spawn, true, false) as Node3D
	if m == null:
		m = level.find_child("MARK_spawn", true, false) as Node3D
	var data: Dictionary = m.get_meta("data")
	hero.teleport(LevelBuilder.v3(data.pos) + Vector3.UP * 0.05, data.yaw)
	if spawn == "MARK_beacon":
		var b := _before_the_boss()
		hero.teleport(b.pos + Vector3.UP * 0.3, b.yaw)
	coop.flasks.level_built()
	if spawn == "MARK_respawn":                    # seen from the room: she by the window, the cat on the bed
		hero.cam_yaw = deg_to_rad(240.0) + PI
	Game.s.level = id
	if came_back and why == "enter":
		var n := Game.bank_trip()
		if n > 0:
			ui.toast(Tx.t("banked", [n]), UiKit.GOLD)
	if Game.ring_of(id) > 0 and from != "" and Game.ring_of(from) == 0:
		Game.s.trips = int(Game.s.trips) + 1
	if not wild():
		Game.save()
	await get_tree().process_frame
	await get_tree().process_frame
	if _arrive != null:                            # beside the partner, looking the way they look at each other
		await get_tree().physics_frame
		await get_tree().physics_frame
		var p := coop.place_near(_arrive)
		var d: Vector3 = _arrive - p
		hero.teleport(p + Vector3.UP * 0.05, rad_to_deg(atan2(d.x, d.z)) if d.length() > 0.3 else 0.0)
		_arrive = null
	level_ready.emit(id)
	ui.loading(false)
	hero.frozen = why not in ["enter", "join"]
	busy = false
	coop.arrived()
	ui.banner(Tx.t(id), 2.2)
	_greet(came_back and why == "enter", from)
	Game.s.visited[id] = true
	if Game.flags.has("perf"):
		print("LEVEL %s ready in %d ms" % [id, Time.get_ticks_msec() - t0])
	if id == "mother" and why == "enter" and not Game.cleared(id) and not Game.s.said.has("scene_darkness") and boss() and not boss().awake:
		ui.fade(0.0, 0.35)
		await story.play("darkness")
	else:
		await ui.fade(0.0, 0.35)


## Loads the models of a level a few per frame, with a progress bar the first time.
func _load_assets(id: String) -> void:
	if _loaded.has(id):
		return
	if Game.ring_of(id) > 0 and (OS.has_feature("mobile") or OS.has_feature("web")):      # little memory: one forest at a time
		LevelBuilder.clear_cache()
		_loaded.clear()
	_loaded[id] = true
	var d := LevelBuilder.load_layout(id)
	var list := {}
	for i in d.instances:
		list[LevelBuilder.LIB[i.lib] % i.asset] = [i.lib, i.asset]
	var other := ["res://assets/characters/felix.gltf"]
	for z in Population.load_data(id).get("zones", []):
		var p: String = CreatureVisuals.DIR + z.who + ".gltf"
		if p not in other:
			other.append(p)
	ui.loading(true, 0.0, Tx.t("loading_forest" if Game.ring_of(id) > 0 else "loading"))
	await get_tree().process_frame
	var n := 0
	var all := list.size() + other.size()
	var t := Time.get_ticks_msec()
	for p in list:
		LevelBuilder._scene(list[p][0], list[p][1])
		n += 1
		if Time.get_ticks_msec() - t > 40:
			ui.loading(true, float(n) / all)
			await get_tree().process_frame
			t = Time.get_ticks_msec()
	for p in other:
		LevelBuilder._scenes[p] = load(p)
		n += 1
		ui.loading(true, float(n) / all)
		await get_tree().process_frame


func _clear_level() -> void:
	get_tree().call_group("beasts", "remove_from_group", "beasts")
	get_tree().call_group("felix", "remove_from_group", "felix")
	beasts.clear()
	drops.clear()
	_interactables.clear()
	use = {}
	cache_node = null
	felix = null
	pop = null
	wisps = null
	beacons = null
	if level:
		remove_child(level)
		level.queue_free()
		level = null


func _build(id: String, why: String) -> void:
	level_id = id
	level = LevelBuilder.build(id)
	layout = level.get_meta("layout")
	add_child(level)
	preset = _preset_for(id)
	LevelBuilder.apply_preset(level, preset)
	if preset != "lit_room" and not wild():
		for g in Game.s.lit.get(id, {}):
			LevelBuilder.set_lit(level, g, true)
	pop = Population.add_to(level)
	pop.process_mode = Node.PROCESS_MODE_PAUSABLE
	ground = "forest" if wild() else "stone"
	for d in layout.doors:
		if d.has("seal") and Game.door_open(d.name):
			var s := level.find_child(d.seal, true, false)
			if s:
				s.queue_free()
	for m in level.find_children("MARK_cover_*", "", true, false):
		m.add_to_group("covers")
	_open_ways()
	_collect_interactables()
	coop.decide(id)
	felix = Felix.make(pop, id, "enter" if why == "join" else why, coop.felix_post(id))
	_rooms()
	if felix:
		felix.says.connect(ui.felix_says)
		felix.spoke.connect(coop.felix_said)
	if coop.owner_here and pop.data.has("zones"):
		spawn_beasts()
	if wild():
		_show_cache()
		if Game.cleared(id):
			_shed()
		Sfx.ambience("amb_dawn" if Game.cleared(id) else {"ring3": "amb_swamp", "ring4": "amb_heart"}.get(id, "amb_forest"), -6.0)
	else:
		Sfx.ambience("amb_castle", -14.0)
	for n in level.get_node("Props").get_children():
		match n.get_meta("asset", ""):
			"cauldron":
				Sfx.loop_on(n, "cauldron_loop", -4.0, 14.0)
			"fireplace", "fireplace_grand":
				Sfx.loop_on(n, "fire_loop", -6.0, 12.0)
			"fountain":
				Sfx.loop_on(n, "fountain_loop", -8.0, 12.0)
	_quality()


func _preset_for(id: String) -> String:
	if wild() or id == "mother":
		return "dawn" if Game.cleared(id) else "night"
	if Game.lit_count(id) >= layout.lights.size() and layout.lights.size() > 0:
		return "lit_room"
	return layout.lighting.default


## What only the rooms of stage 2 have: portraits that wake, the dummies, the mother.
func _rooms() -> void:
	sleeper = null
	dummies = null
	portraits.clear()
	for d in layout.get("portraits", []):
		var up := portrait_awake(d.who)
		var seen: bool = Game.s.said.has("portrait_" + d.who)
		var p := Portrait.make(d.who, 1.0 if up and seen else 0.0)
		level.add_child(p)
		p.position = LevelBuilder.v3(d.pos)
		p.rotation_degrees.y = float(d.yaw)
		p.scale = Vector3.ONE * float(d.scale)
		portraits[d.who] = p
	if layout.has("mother"):
		sleeper = Mother.make(level, layout.mother, Game.cleared(level_id))
	var names := []
	for i in layout.instances:
		if i.asset == "training_dummy" and i.has("id"):
			names.append(i.id)
	if not names.is_empty():
		dummies = TrainingDummies.make(self, names)
		level.add_child(dummies)


static func portrait_awake(who: String) -> bool:
	return Game.cleared({"heirs": "outside", "leshy": "ring2", "mire": "ring3", "shooter": "ring4"}.get(who, "mother"))


## A portrait wakes the first time somebody walks up to it after its dawn.
func _portraits() -> void:
	for who in portraits:
		var p: Portrait = portraits[who]
		if p.life < 0.01 and portrait_awake(who) and p.global_position.distance_to(hero.global_position) < 6.0 and not p.has_meta("wakes"):
			p.set_meta("wakes", true)
			p.wake()
			Game.s.said["portrait_" + who] = true
			Sfx.play_at("circle", p.global_position, -8.0)
			ui.toast(Tx.t("portrait_wakes"), UiKit.MOON)


func _quality() -> void:
	if not level:
		return
	var q := Game.quality()
	var e: Environment = (level.get_node("Environment") as WorldEnvironment).environment
	e.glow_enabled = q > 0
	e.adjustment_brightness = float(Game.settings.bright) * ((0.9 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.12)
			if wild() and preset == "night" else 1.0)      # moonlight is harsher in the Compatibility renderer
	var sun: DirectionalLight3D = level.get_node("Sun")
	sun.directional_shadow_max_distance = [28.0, 42.0, 60.0][q]
	if sun.visible:
		sun.shadow_enabled = q > 0 and bool(layout.lighting.presets[preset].get("sun", {}).get("shadow", false))


func _greet(came_back: bool, from: String) -> void:
	if not felix or not Game.s.intro or not coop.felix_lives():
		return
	if level_id == "outside":
		felix.say("gate_dawn" if Game.s.ring1 else "gate_leave")
		return
	if wild():
		felix.say(level_id + ("_dawn" if Game.cleared(level_id) else "_enter"))
		return
	if came_back:                            # he meets her at the gate in the hall
		var had := false
		for t in Game.TROPHIES:
			had = had or Game.count(t) > 0
		felix.say("gate_back" if had else "gate_empty")
	elif from != "" and not Game.s.visited.has(level_id) and step.get("target", {}).get("level", "") == level_id and level_id != "hall":
		_quest_say = step.felix              # a new room where something waits to be done: he tells her what
	elif from != "" and (not Game.s.visited.has(level_id) or randf() < 0.35):
		felix.say({"library": "lore"}.get(level_id, level_id))


# ------------------------------------------------------------------ beasts
## [zone, index] of every beast that belongs here now: more of them for two heroes.
func _places() -> Array:
	var list := []
	for z in pop.data.zones:
		for i in int(z.count):
			list.append([z, i])
	if Game.paired and wild() and not Game.cleared(level_id):
		list += coop.extra(pop.data.zones)
	return list


func spawn_beasts() -> void:
	var dawn: bool = Game.cleared(level_id)
	for q in _places():
		var z: Dictionary = q[0]
		var id := "%s_%d" % [z.name, q[1] + 1]
		if dawn and (z.get("boss", false) and z.who != "bear" or not z.dawn.has("behaviour")):
			continue
		if not dawn and Game.s.dead.has(id):
			if z.respawn.on_return or float(Game.s.time) - float(Game.s.dead[id]) > float(z.respawn.minutes) * 60.0:
				Game.s.dead.erase(id)
			else:
				continue
		spawn(z, q[1])


func spawn(z: Dictionary, i: int) -> Beast:
	var b := Beast.make(pop, z, i)
	b.min_z = float(layout.play.z[0]) if layout.get("play") is Dictionary else -99.0
	b.killed.connect(_on_killed)
	beasts.append(b)
	coop.spawned(b)
	if b is Boss:
		ui.boss(b)
	return b


## Zones refill with time, never near a hero.
func _respawn() -> void:
	if Game.cleared(level_id) or not coop.owner_here:
		return
	for q in _places():
		var z: Dictionary = q[0]
		var id := "%s_%d" % [z.name, q[1] + 1]
		if Game.s.dead.has(id) and not z.get("boss", false) and float(Game.s.time) - float(Game.s.dead[id]) > float(z.respawn.minutes) * 60.0 \
				and coop.far_from_heroes(LevelBuilder.v3(z.members[q[1]].pos), float(z.respawn.min_hero_distance)):
			Game.s.dead.erase(id)
			spawn(z, q[1])


func _on_fired(from: Vector3, to: Vector3, ammo: String, hit: Dictionary, by: Hero) -> void:
	var a: Dictionary = Game.loot.ammo[ammo]
	ShotFx.shot(level, from, to, ammo)
	if a.has("pierce"):                            # it flies on through the wall: what counts is where it passes
		for g in layout.get("gates", []):
			var c := LevelBuilder.v3(g.pos)
			var p := Geometry3D.get_closest_point_to_segment(c, from, to)
			if p.distance_to(c) < float(g.radius) and not Game.door_open(g.name):
				strike_gates(p, "pierce")
	else:
		strike_gates(to, ammo.trim_prefix("ammo_"))
	if wisps:
		wisps.shot(from, to)
	if dummies:
		dummies.shot(from, to, float(a.area.radius) if a.has("area") else 0.0)
	Sfx.play_at({"ammo_moon": "shot_moon", "ammo_fire": "shot_fire", "ammo_burst": "shot_burst", "ammo_pierce": "shot_pierce"}[ammo], from, 2.0)
	var b: Beast = hit.beast
	if b or hit.world:
		ShotFx.impact(level, to, ammo, hit.weak)
	if b:
		by.combat_t = 0.0
		Sfx.play_at("hit_weak" if hit.weak else "hit_body", to, 0.0)
		b.hit(a, hit.weak, by.global_position, int(hit.get("spot", 0)))
		if hit.weak:
			ui.hit_marker(true)
			_hit_stop = 0.12
		else:
			ui.hit_marker(false)
	if a.has("area"):
		ShotFx.explosion(level, to, a.area.radius)
		Sfx.play_at("explosion", to, 3.0)
		Game.shake = maxf(Game.shake, 0.5)
		for o: Beast in get_tree().get_nodes_in_group("beasts"):
			if not by.puppet and o != b and o.global_position.distance_to(to) < float(a.area.radius) + o.reach():
				o.damage(a.area.damage, by.global_position)
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		o.hear(to, 7.0)
		o.hear(from, 11.0)


## The blade of Leo met a beast. {act, weak, at, dir, stop, heavy, strong, damage}
func _on_struck(b: Beast, hit: Dictionary, by: Hero) -> void:
	hit["toss"] = coop.tosses(hit.act, b)
	var how := b.slash(hit, by.global_position)
	if how == "":
		return
	show_cut(hit.at, hit.dir, hit.weak, hit.strong, how)
	coop.struck(hit, how)
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if o != b:
			o.hear(hit.at, 6.0)


func show_cut(at: Vector3, dir: Vector3, weak: bool, strong: bool, how: String) -> void:
	Sfx.play_at({"weak": "hit_weak", "shell": "block"}.get(how, "sword_heavy" if strong else "sword_body"), at, 0.0)
	if how == "weak":
		Sfx.play_at("sword_heavy", at, -4.0)
	ShotFx.cut(level, at, dir, weak, strong)


## Under the open sky: beasts, trophies, moonlight. The room of the mother has beasts too, but no trophies to lose.
func wild() -> bool:
	return Game.ring_of(level_id) > 0


static func armed_in(id: String) -> bool:
	return Game.ring_of(id) > 0 or id in ["mother", "armory"]


func boss() -> Boss:
	for b in beasts:
		if is_instance_valid(b) and b is Boss and b.state != Beast.DEAD:
			return b
	return null


func _boss_near() -> bool:
	var b := boss()
	return b != null and b.awake


func _arena() -> Vector3:
	if pop:
		for z in pop.data.get("zones", []):
			if z.get("boss", false) and z.who != "bear":
				return LevelBuilder.v3(z.pos)
	return Vector3(0, 0, 9999)


# ------------------------------------------------------------------ gates and ways
## What is burnt, shot through or free since a dawn, is gone when the level is built. `quiet` = no show.
func _open_ways() -> void:
	for g in layout.get("gates", []):
		if Game.door_open(g.name):
			_gate_gone(g, true)
		else:
			for n in g.get("shows", []):
				(level.find_child(n, true, false) as Node3D).visible = false
	for d in layout.doors:
		if d.has("hides") and Game.way_open(d.get("needs", "")):
			for n in d.hides:
				var x := level.find_child(n, true, false)
				if x:
					x.queue_free()


## A blow or a shot at a place: roots that close the way burn, walls fall. `how`: fire, burst, pierce, moon, heavy, lunge.
func strike_gates(at: Vector3, how: String) -> void:
	var gone: Variant = Strike.burn(get_tree(), at, how)
	if gone != null:
		coop.root_gone(gone)
	for g in layout.get("gates", []):
		if Game.door_open(g.name) or LevelBuilder.v3(g.pos).distance_to(at) > float(g.radius):
			continue
		if opens(g.needs, how):
			Game.s.doors[g.name] = true
			Game.changed.emit()
			_gate_gone(g, false)
		elif how in ["moon", "burst", "fire", "pierce", "heavy"]:
			ui.toast(Tx.t("gate_needs_" + g.needs), UiKit.DIM)


## Which blow does what a crust, roots or a wall ask for. Leo has no charges: his heavy blow burns roots, his lunge pierces.
static func opens(needs: String, how: String) -> bool:
	return how in {"": [], "crust": ["fire", "burst", "heavy", "pierce"], "fire": ["fire", "heavy"], "pierce": ["pierce", "lunge"], "light": ["moon", "glow", "heavy"]}.get(needs, [])


func _gate_gone(g: Dictionary, quiet: bool) -> void:
	for n in g.get("shows", []):
		var o := level.find_child(n, true, false) as Node3D
		if o:
			o.visible = true
	for n in g.instances:
		var x := level.find_child(n, true, false) as Node3D
		if not x:
			continue
		for c in x.find_children("*", "CollisionShape3D", true, false):
			c.set_deferred("disabled", true)
		if quiet:
			x.queue_free()
			continue
		if g.needs == "fire":
			for k in 3:
				var f := Effects.make("fire_sparks", {"amount": 3.0, "scale": 1.6})
				f.position = Vector3(k * 1.4 - 1.4, 0.8, 0.0)
				x.add_child(f)
		var tw := x.create_tween()
		tw.tween_property(x, "scale:y", x.scale.y * 0.05, 2.2).set_ease(Tween.EASE_IN)
		tw.tween_callback(x.queue_free)
	if not quiet:
		Sfx.play_at({"fire": "ignite", "shards": "circle"}.get(g.needs, "explosion"), LevelBuilder.v3(g.pos), 2.0)
		ui.toast(Tx.t("gate_open"), UiKit.GOLD)


# ------------------------------------------------------------------ mire
func in_mire(p: Vector3) -> bool:
	return layout.has("mire") and p.y < float(layout.mire.deep)


## The mire has closed over her head: back to the last firm ground, a little poorer.
func _swallowed() -> void:
	if busy or not hero.alive:
		return
	busy = true
	hero.frozen = true
	Sfx.play_at("splash", hero.global_position, 3.0, 0.7)
	await ui.fade(1.0, 0.35)
	if not is_instance_valid(hero) or level == null:
		return
	hero.teleport(hero.firm + Vector3.UP * 0.05, rad_to_deg(hero.model.rotation.y))
	hero.frozen = false
	hero.invulnerable = 0.0
	hero.hurt(minf(float(layout.mire.damage), (hero.health - 1.0) / maxf(1.0, Game.mine("damage"))), hero.global_position)
	hero.invulnerable = 1.5
	busy = false
	ui.toast(Tx.t("mire_out"), UiKit.DIM)
	await ui.fade(0.0, 0.35)


# ------------------------------------------------------------------ whom a boss calls
## The zone of a helper: they have no place in the files of the level.
static func helper_zone(k: int, i: int, p: Vector3, lv: String) -> Dictionary:
	var at := [p.x, p.y, p.z]
	var members := []
	for n in i + 1:
		members.append({"pos": at, "yaw": 0.0})
	var who: String = HELPERS[k]
	return {"name": "ZONE_%s_call_%s" % ["r" + lv.right(1) if lv.begins_with("ring") else lv, who], "nid": HELPER_NID + k * 100, "who": who, "band": "far", "pos": at, "radius": 8.0,
		"count": i + 1, "curse": 1.0, "behaviour": {"lynx": "pounce", "drowned": "lurk", "shade": "blink", "wolf": "circle_lunge", "stag": "stag_charge", "owl": "swoop", "fox": "hit_and_run", "toad": "tongue", "crawler": "burrow", "knight": "statue"}[who], "dawn": {"behaviour": "peaceful", "curse": 0.0}, "members": members,
		"wander": [at], "leash": 60.0, "respawn": {"minutes": 9999, "on_return": false, "min_hero_distance": 0}, "fx": ["beast_smoke"]}


func call_helper(by: Beast, who: String, p: Vector3, i: int) -> void:
	var z := helper_zone(HELPERS.find(who), i, p, level_id)
	for b in beasts:
		if is_instance_valid(b) and b.nid == int(z.nid) + i:
			return
	Effects.burst(level, "anvil_runes", p + Vector3.UP * 0.8, {"amount": 2.0, "color": [1.0, 0.2, 0.2]})
	var b := spawn(z, i)
	b.hero = by.hero
	b._provoke(by.hero.global_position if by.hero else p)


## The night answers a beacon.
func send_beast(who: String, p: Vector3) -> Beast:
	var k := HELPERS.find(who)
	for i in 10:
		var nid := HELPER_NID + k * 100 + i
		if beasts.any(func(b): return is_instance_valid(b) and b.nid == nid):
			continue
		Effects.burst(level, "anvil_runes", p + Vector3.UP * 0.8, {"amount": 2.0, "color": [1.0, 0.2, 0.2]})
		Sfx.play_at("curse_lift", p, -4.0, 0.6)
		var b := spawn(helper_zone(k, i, p, level_id), i)
		b._provoke(hero.global_position)
		return b
	return null


func _on_killed(b: Beast, weak: bool) -> void:
	beasts.erase(b)
	var life := int(Game.s.life.get(b.id, 0))
	if not b.remote:
		coop.killed(b, weak, life)
	pop.trigger("beast_killed", b.look.weak_position())
	Sfx.play_at("curse_lift", b.global_position, -2.0)
	if b is Boss:
		ui.big_title(b.info["name_" + Game.lang()], Tx.t("boss_down_" + b.kind))
		hero.invulnerable = 4.0
	else:
		ui.toast(Tx.t("weak_kill" if weak else "kill"), UiKit.GOLD if weak else UiKit.TEXT)
	Game.killed(b.zone, b.id, life)
	for d in Game.loot.drops[b.kind]:
		if randf() < (float(d.chance) + float(d.get("curse", 0.0)) * float(b.zone.curse)) * (CALLED_LOOT if b.zone.has("nid") else 1.0):
			_drop(d.item, randi_range(int(d.count[0]), int(d.count[1])), b.global_position)
	check_ring()


## Also after a kill on the other side, or when a partner has left and fewer kills are enough.
func check_ring() -> void:
	if (wild() or level_id == "mother") and pop and Game.ring_ready(level_id, pop.data.ring):
		_dawn()
	elif level_id != "outside" and not Game.s.ring1 and Game.ring_ready("outside", Population.load_data("outside").ring):
		dawn_breaks("outside")


## The partner's side has seen the sun rise.
func dawn_breaks(id: String) -> void:
	if level_id == id and level and not busy:
		_dawn()
	else:
		Game.set_cleared(id)


func _drop(item: String, n: int, at: Vector3) -> void:
	if not wild():                                 # at home nothing has to be carried back
		Game.give(item, n)
		ui.item_toast(item, n)
		return
	var a := randf() * TAU
	var p := at + Vector3(cos(a), 0, sin(a)) * randf_range(0.35, 0.9)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 25.0, Hero.LAYER_WORLD)      # an owl falls from high up
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h:
		p = h.position
	drops.append({"node": pop.drop(item, p + Vector3.UP * 0.25), "item": item, "count": n, "pos": p})


func _pick_up() -> void:
	for d in drops.duplicate():
		var e: Vector3 = hero.global_position - d.pos
		if Vector2(e.x, e.z).length() < PICK_RADIUS and absf(e.y) < 2.4:      # also from the foot of a stone it lies on
			drops.erase(d)
			Game.give(d.item, d.count, true)
			ui.item_toast(d.item, d.count)
			Sfx.play("pickup", -4.0)
			if is_instance_valid(d.node):
				d.node.queue_free()


# ------------------------------------------------------------------ dawn
func _dawn() -> void:
	if _dawn_running:
		return
	_dawn_running = true
	var id := level_id
	Game.set_cleared(id)
	await get_tree().create_timer(1.6, false).timeout
	if level_id != id:
		_dawn_running = false
		return
	hero.invulnerable = 8.0
	for b in beasts:
		pop.trigger("ring_cleared", b.global_position + Vector3.UP * 0.5)
		b.look.fade_curse(0.0, 3.0)
		b.set_mood(true)
	Sfx.play("dawn", 0.0)
	Sfx.set_theme("dawn")
	if sleeper:                                     # the last scene has its own sunrise
		await _last_scene()
	else:
		await ui.flash_to(Color(1.0, 0.86, 0.66), 1.4)
		if level_id == id and level:
			sun_up()
		ui.flash_from(2.2)
		if level_id == id and hero.alive and not busy:
			await story.play("dawn_" + id)
	var x := "" if id == "outside" else "_" + id
	ui.big_title(Tx.t("dawn_title" + x), Tx.t("dawn_text" + x) + "\n" + Tx.t("dawn_after" + x))
	if felix:
		if id == "outside":
			felix.speak(Tx.felix().dawn[0])
		else:
			felix.say(id + "_dawn")
	Game.save()
	_dawn_running = false


## The light of the morning on this level. Twice does no harm.
func sun_up() -> void:
	if preset == "dawn" or not level:
		return
	preset = "dawn"
	LevelBuilder.apply_preset(level, "dawn")
	pop.apply_preset("dawn")
	_quality()
	for b in beasts:
		for f in b.model.get_children():
			if f.has_meta("fx"):
				f.queue_free()
	_wake_animals()
	Sfx.ambience("amb_dawn", -4.0)
	if wild():
		_shed()
	_open_ways()


## In the white of the sunrise: whoever has a rotten body gives his place to a living animal.
func _wake_animals() -> void:
	for b: Beast in beasts.duplicate():
		if not is_instance_valid(b) or b is Boss or b.state == Beast.DEAD or b.has_meta("dying") or pop.who_at(b.zone, b.place) == b.kind:
			continue
		var same: bool = b.zone.who in ["stag", "lynx", "toad"]      # it stays where it was; the others may be in the air or under the ground
		var at := b.global_position
		beasts.erase(b)
		b.remove_from_group("beasts")
		b.queue_free()
		var x := spawn(b.zone, b.place)
		if same:
			x.global_position = at


## The veil falls, she opens her eyes, the sun comes, everybody is at home; then the names.
func _last_scene() -> void:
	if hero.down:
		coop.raised()
	if hero.alive and not busy:
		await story.play("finale")
	else:
		await sleeper.wake()
	sun_up()
	if sleeper:
		sleeper.stand_up()
	if not Game.settings.finished:
		Game.settings.finished = true
		Game.save_settings()
	if Game.hero_id == "selena" and not Game.paired:
		get_tree().create_timer(7.0).timeout.connect(func(): ui.toast(Tx.t("leo_open"), UiKit.MOON))


## Felix goes to one of his places, unseen.
func felix_to(at: String) -> void:
	var p := pop.post(at)
	if felix and not p.is_empty():
		felix.move_to(p)


# ------------------------------------------------------------------ death
func _on_died(_h: Hero) -> void:
	use = {}
	Engine.time_scale = 1.0
	if coop.can_fall():                        # the partner has some seconds to help
		ui.death()
		coop.fall()
	else:
		really_dead()


var _falls := 0                             ## since the game was started: every second one brings the hint about the difficulty


func really_dead() -> void:
	var h := hero
	busy = true
	use = {}
	Game.s.deaths = int(Game.s.deaths) + 1
	if _boss_near():
		Game.s.falls[level_id] = int(Game.s.falls.get(level_id, 0)) + 1
	Engine.time_scale = 1.0
	Sfx.set_theme("castle")
	ui.death()
	var lost: Dictionary = Game.s.trip.duplicate()
	var old: Dictionary = Game.s.cache.get("items", {})
	if not lost.is_empty() and wild():
		for k in old:                          # an older cache moves here too, nothing is lost for good
			lost[k] = int(lost.get(k, 0)) + int(old[k])
		var p: Vector3 = h.global_position
		var play: Dictionary = layout.play
		if p.z < float(play.z[0]) or not h.is_on_floor() or absf(p.x) > absf(float(play.x[0])) - 1.0 or in_mire(p) or p.distance_to(_arena()) < 18.0:      # never behind a boss
			p = (level.find_child(Game.loot.death.fallback, true, false) as Node3D).global_position
		var other: Dictionary = Game.s.cache.get("other", {})
		Game.s.cache = {"pos": [p.x, p.y, p.z], "items": lost, "id": randi() % 1000000000, "level": level_id}
		if not other.is_empty():               # what the partner has lost moves along
			Game.s.cache["other"] = other
		coop.cache_moved()
	Game.s.trip = {}
	await get_tree().create_timer(3.4, false).timeout
	if h != hero or not playing:
		return
	await ui.fade(1.0, 0.8)
	h.revive()
	await go("bedroom", "MARK_respawn", "wake_after_death")
	await _wake(not lost.is_empty())


func _wake(lost: bool) -> void:
	busy = true
	hero.frozen = true
	var secs := hero.gesture("sit_hurt")
	ui.death_over()
	await get_tree().create_timer(1.0, false).timeout
	if felix:
		var again: Array = Tx.felix()[Felix.his("again")]
		felix.speak(again[0] if int(Game.s.deaths) == 1 else again[randi() % again.size()])
	await get_tree().create_timer(maxf(0.5, secs - 1.2), false).timeout
	if not is_instance_valid(hero):
		return
	hero.frozen = false
	busy = false
	if lost:
		ui.toast(Tx.t("cache_lost"), UiKit.BAD)
	_falls += 1
	if _falls % 2 == 0 and Game.level() > 0:
		ui.toast(Tx.t("d_hint"), UiKit.MOON)
	Game.save()


func show_cache_again() -> void:
	if cache_node:
		cache_node.queue_free()
		cache_node = null
	if wild() and level and pop:
		_show_cache()


func _show_cache() -> void:
	if Game.s.cache.is_empty() or Game.s.cache.get("level", "outside") != level_id:
		return
	cache_node = pop.drop("cache", LevelBuilder.v3(Game.s.cache.pos) + Vector3.UP * 0.3)
	var im := Image.create(32, 64, false, Image.FORMAT_RGBA8)      # a soft beam, to be found from afar
	for y in 64:
		for x in 32:
			var u := (x - 15.5) / 15.5
			im.set_pixel(x, y, Color(1, 1, 1, exp(-u * u * 7.0) * (1.0 - absf(u)) * pow(y / 63.0, 1.3)))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.disable_fog = true
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.albedo_color = Color(0.9, 0.16, 0.12, 0.4)
	m.render_priority = 5                                       # over the mist wall behind it
	var beam := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 7.0)
	q.material = m
	beam.mesh = q
	beam.scale = Vector3.ONE / cache_node.scale.x                # the glow is twice its normal size
	beam.position.y = 3.2 / cache_node.scale.x
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cache_node.add_child(beam)


## In a pair everybody gets his own back, whoever has found it (`by_mate`).
func take_cache(by_mate := false) -> void:
	var c: Dictionary = Game.s.cache
	for k in c.items:
		Game.give(k, int(c.items[k]), true)
		ui.item_toast(k, int(c.items[k]))
	Game.s.cache = {}
	if not by_mate:
		coop.cache_taken(int(c.get("id", 0)))
	if cache_node:
		cache_node.queue_free()
		cache_node = null
	Sfx.play("pickup", 0.0, 0.8)
	ui.toast(Tx.t("cache_back"), UiKit.GOLD)


# ------------------------------------------------------------------ things to use
func _collect_interactables() -> void:
	_interactables.clear()
	for d in layout.doors:
		_interactables.append({"kind": "door", "pos": LevelBuilder.v3(d.use), "radius": float(d.use_radius), "data": d})
	for s in layout.stations:
		_interactables.append({"kind": "station", "pos": LevelBuilder.v3(s.stand), "radius": float(s.radius), "data": s})
	for l in layout.lights:
		_interactables.append({"kind": "light", "pos": LevelBuilder.v3(l.pos), "radius": 2.3, "data": l})


func _find_use() -> Dictionary:
	var best := {}
	var score := 9.0
	var p := hero.global_position
	for i in _interactables:
		if i.kind == "light" and Game.is_lit(level_id, i.data.name):
			continue
		var d: Vector3 = i.pos - p
		if absf(d.y) > 1.9:
			continue
		var flat := Vector2(d.x, d.z).length()
		if flat < float(i.radius) and flat / float(i.radius) < score:
			score = flat / float(i.radius)
			best = i
	if felix and p.distance_to(felix.global_position) < Felix.TALK_RADIUS and not felix.talking():
		if best.is_empty() or best.kind != "station":
			var s := p.distance_to(felix.global_position) / Felix.TALK_RADIUS
			if s < score:
				best = {"kind": "felix", "data": {"name": "felix"}}
	if beacons:
		var n := beacons.here(p)
		if n >= 0 and (best.get("kind", "") != "station" or p.distance_to(beacons.list[n].pos) < p.distance_to(best.pos)):      # a letter beside it can be read too
			best = {"kind": "beacon", "data": {"name": beacons.list[n].name, "n": n}}
	if cache_node and p.distance_to(LevelBuilder.v3(Game.s.cache.pos)) < 2.0:
		best = {"kind": "cache", "data": {"name": "cache"}}
	if Game.paired:
		var r := coop.use_here()
		if not r.is_empty():
			return r
	if best.is_empty():
		return {}
	best = best.duplicate()
	best.merge(_describe(best), true)
	return best


## {text, cost, ok} for the prompt.
func _describe(i: Dictionary) -> Dictionary:
	var d: Dictionary = i.data
	match i.kind:
		"door":
			if d.get("sealed", false):
				return {"text": Tx.t("sealed"), "ok": false}
			if d.locked and not Game.door_open(d.name):
				return {"text": Tx.t("open_for"), "cost": d.cost, "ok": Game.can_pay(d.cost)}
			if not Game.way_open(d.get("needs", "")):
				return {"text": Tx.t(d.get("closed", "way_closed")), "ok": false}
			return {"text": Tx.t("go_castle" if d.target == "hall" and wild() else "go_" + d.target), "ok": true}
		"light":
			return {"text": Tx.t("light"), "ok": true}
		"beacon":
			return {"text": Tx.t("beacon_light"), "ok": true}
		"felix":
			return {"text": Tx.t("pet" if felix.post.behaviour == "lie" else "talk"), "ok": true}
		"cache":
			return {"text": Tx.t("take_cache"), "ok": true}
	var k: String = d.name.trim_prefix("INT_station_")
	var need := _light_needed(d.name)
	if need != "" and not Game.is_lit(level_id, need):
		return {"text": Tx.t("too_dark"), "ok": false}
	if d.has("letter"):
		return {"text": Tx.t("use_letter"), "ok": true}
	if d.has("portrait"):
		return {"text": Tx.t("use_portrait"), "ok": true} if portrait_awake(d.portrait) else {"text": Tx.t("portrait_sleeps"), "ok": false}
	if k == "mother" and not Game.cleared("mother"):
		return {"text": Tx.t("mother_sleeps"), "ok": false}
	if k == "shards" and (Game.shards() < 3 or Game.s.stations.has(d.name)):
		return {"text": Tx.t("shards_set") if Game.s.stations.has(d.name) else Tx.t("shards_need", [Game.shards()]), "ok": false}
	if k == "circle" and not Game.cleared(level_id):
		return {"text": Tx.t("circle_sleeps"), "ok": false}
	if Game.loot.harvest.has(d.name):
		var left := harvest_left(d.name)
		if left > 0.0:
			return {"text": Tx.t("regrow", ["%d:%02d" % [int(left) / 60, int(left) % 60]]), "ok": false}
	return {"text": Tx.t("use_" + k), "ok": true}


## The places the moon stone of this level leads to.
func circle_ways() -> Array:
	var to := ["hall"]
	for l in Game.RINGS:
		if l != level_id and Game.cleared(l):
			to.append(l)
	return to


func circle_to(id: String) -> void:
	if busy or not hero.alive or not id in circle_ways():
		return
	menus.close_all()
	busy = true
	hero.frozen = true
	Sfx.play("circle", -2.0)
	hero.gesture("cast")
	ShotFx.flash(self, hero.global_position + Vector3.UP, Color(0.62, 0.8, 1.0), 2.4, 0.7)
	await get_tree().create_timer(0.7).timeout
	await go(id, "MARK_circle" if Game.ring_of(id) > 0 else "MARK_spawn")


## The ring whose beacons burn while the night still holds: they lead from the castle gate to the place before the great fight,
## so nobody walks through half the forest again after every fall.
func beacon_way() -> String:
	for l in Game.RINGS:
		if not Beacons.of(l).is_empty() and Beacons.left(l) == 0 and not Game.cleared(l):
			return l
	return ""


## `far` false: on foot, as always.
func leave_castle(d: Dictionary, far: bool) -> void:
	if busy or not hero.alive or level_id != "hall":
		return
	menus.close_all()
	var id := beacon_way()
	if not far or id == "":
		await _step_through(d)
		return
	busy = true
	hero.frozen = true
	Sfx.play("circle", -2.0)
	_swing(d)
	await get_tree().create_timer(0.35).timeout
	await go(id, "MARK_beacon")


## On the path, outside the reach of the boss and before a gate that is still shut.
func _before_the_boss() -> Dictionary:
	var z := _arena()
	var r := 12.0
	for x in pop.data.get("zones", []):
		if x.get("boss", false) and x.who != "bear":
			r = float(x.radius)
	var best := LevelBuilder.v3(layout.path[1])
	for p in layout.path:
		var q := LevelBuilder.v3(p)
		if q.distance_to(z) < r + 7.0 or layout.get("gates", []).any(func(g): return not Game.door_open(g.name) and not g.name.ends_with("_short") and float(g.pos[2]) > z.z * 0.5 and q.z > float(g.pos[2]) - 4.0):
			break
		best = q
	return {"pos": best, "yaw": rad_to_deg(atan2(z.x - best.x, z.z - best.z))}


## The new rooms start dark, their stations work once the lamp beside them burns.
static func _light_needed(station: String) -> String:
	return {"INT_station_fireflower": "INT_light_greenhouse_1", "INT_station_burstpod": "INT_light_greenhouse_2",
		"INT_station_lectern": "INT_light_library_2", "INT_station_runebench": "INT_light_library_3"}.get(station, "")


func harvest_left(station: String) -> float:
	return maxf(0.0, float(Game.s.harvest.get(station, -1.0)) - float(Game.s.time))


func interact() -> void:
	var i := use
	if i.is_empty() or busy:
		return
	var d: Dictionary = i.data
	match i.kind:
		"door":
			_use_door(d)
		"light":
			light(d.name)
		"beacon":
			hero.gesture("cast")
			beacons.kindle(int(d.n))
		"felix":
			felix.talk()
		"cache":
			take_cache()
		"raise":
			coop.raise()
		"station":
			if not i.ok:
				Sfx.play("error", -6.0)
				return
			_use_station(d)
	use = {}


func _use_door(d: Dictionary) -> void:
	if d.get("sealed", false):
		Sfx.play_at("sealed", LevelBuilder.v3(d.pos), -2.0)
		ui.toast(Tx.t("sealed_long"), UiKit.DIM)
		return
	if not Game.way_open(d.get("needs", "")):
		Sfx.play_at("sealed", LevelBuilder.v3(d.pos), -2.0)
		ui.toast(Tx.t(d.get("closed", "way_closed") + "_long"), UiKit.DIM)
		return
	if d.locked and not Game.door_open(d.name):
		if coop.asks() and Game.can_pay(d.cost):     # Selena's side sells: nobody pays twice for one door
			if coop.order("door", d.name, d.cost):
				hero.gesture("cast")
			return
		if not Game.pay(d.cost):
			Sfx.play("error", -6.0)
			if felix and not felix.talking():
				felix.say("poor")
			return
		await unseal(d)
		return
	if d.target == "outside" and level_id == "hall" and beacon_way() != "":
		menus.beacon_way(beacon_way(), d)
		return
	await _step_through(d)


func _step_through(d: Dictionary) -> void:
	busy = true
	hero.frozen = true
	_swing(d)
	if d.kind != "way":
		Sfx.play("gate" if d.kind == "gate" else "door", -3.0)
	await get_tree().create_timer(0.35).timeout
	await go(d.target, "MARK_spawn_from_" + level_id)


func _swing(d: Dictionary) -> void:
	var n := level.find_child(d.instance, true, false)
	if not n:
		return
	if d.kind == "gate":
		_view_behind(n, d.target)
	for leaf in [["INT_door", 95.0], ["INT_gate_L", 80.0], ["INT_gate_R", -80.0], ["INT_gateleaf_L", 80.0], ["INT_gateleaf_R", -80.0]]:
		var x := n.find_child(leaf[0], true, false) as Node3D
		if x:
			x.create_tween().tween_property(x, "rotation:y", x.rotation.y + deg_to_rad(leaf[1]), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## What is seen through the great gate while its leaves open: a picture of the place behind it, there was only the bare background.
func _view_behind(gate: Node3D, target: String) -> void:
	var pic := ("hall_lit" if Game.lit_count("hall") > 0 else "hall_dark") if target == "hall" else ("bridge_day" if Game.s.ring1 else "bridge_night")
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.albedo_texture = load("res://assets/textures/view_%s.jpg" % pic)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (17.0 if target == "hall" else 13.0)
	q.material = m
	var v := MeshInstance3D.new()
	v.mesh = q
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.position = Vector3(0, 1.7, -4.0)
	gate.add_child(v)


func unseal(d: Dictionary) -> void:
	busy = true
	Game.s.doors[d.name] = true
	Game.changed.emit()
	hero.gesture("cast")
	_seal_breaks(d)
	await get_tree().create_timer(1.4, false).timeout
	if felix:
		felix.say("open_" + d.target)
	Game.save()
	busy = false


## A door that the partner has opened, or paid for.
func door_opened(n: String) -> void:
	Game.changed.emit()
	ui.toast(Tx.t("door_opened"), UiKit.GOLD)
	for d in layout.get("doors", []):
		if d.name == n and level and not busy:
			_seal_breaks(d)
	for g in layout.get("gates", []):
		if g.name == n and level and not busy:
			_gate_gone(g, false)


func _seal_breaks(d: Dictionary) -> void:
	Sfx.play_at("unseal", LevelBuilder.v3(d.pos), 2.0)
	var s := level.find_child(d.seal, true, false) as Node3D
	Effects.burst(level, "anvil_runes", LevelBuilder.v3(d.pos) + Vector3.UP * 1.8, {"amount": 2.0})
	if s:
		var tw := s.create_tween().set_parallel(true)
		tw.tween_property(s, "scale", Vector3.ONE * 0.02, 1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
		tw.tween_property(s, "position:y", s.position.y + 1.7, 1.3)
		tw.chain().tween_callback(s.queue_free)


func light(group: String) -> void:
	if Game.is_lit(level_id, group):
		return
	Game.set_lit(level_id, group)
	hero.gesture("cast")
	_lamp_burns(group)
	Game.save()


## A lamp that the partner has lit.
func lamp_lit(id: String, group: String) -> void:
	Game.set_lit(id, group)
	if group.begins_with("BEACON_"):
		if id == level_id and beacons and not busy:
			beacons.burns(group)
		return
	if id == level_id and level and not busy and level.find_child(group, true, false):
		_lamp_burns(group)


func _lamp_burns(group: String) -> void:
	Sfx.play_at("ignite", (level.find_child(group, true, false) as Node3D).global_position, 0.0)
	pop.trigger("light:" + group)
	var n := Game.lit_count(level_id)
	var all: int = layout.lights.size()
	if n >= all:
		preset = "lit_room"
		var groups := ["base"]
		for l in layout.lights:
			groups.append(l.name)
		Effects.light_sweep(level, groups, "lit_room", hero.global_position)
		Sfx.play("room_lit", -2.0)
		ui.big_title(Tx.t(level_id), Tx.t("room_lit"))
		if felix and coop.felix_lives():
			felix.say("room_lit")
	else:
		ui.toast(Tx.t("rooms_lit", [n, all]), UiKit.GOLD)


func _use_station(d: Dictionary) -> void:
	_stand_at(d)
	if d.has("letter"):
		Game.s.letters[d.letter] = true
		Sfx.play("page", -4.0)
		menus.letter(d.letter)
		return
	if Game.loot.harvest.has(d.name):
		harvest(d)
		return
	if d.has("portrait") or d.name == "INT_station_mother":
		Sfx.play("page", -6.0)
		menus.letter("p_" + d.portrait if d.has("portrait") else "mother")
		return
	if d.name == "INT_station_telescope" and not Game.s.stations.has(d.name):
		Game.s.stations[d.name] = true              # the first look: she knows how starlight goes through stone, and has some
		pop.trigger("station:" + d.name)
		station_found(d.name)
		Game.give("ammo_pierce", 2)
		ui.item_toast("ammo_pierce", 2)
		menus.first_look = true
		Game.changed.emit()
	if d.name == "INT_station_circle":
		menus.circle(circle_ways())
		return
	if d.name == "INT_station_shards":
		_set_shards(d)
		return
	menus.station(d.name.trim_prefix("INT_station_"), d)


## The three shards go into the great circle, and the night in the stone gate gives way.
func _set_shards(d: Dictionary) -> void:
	if Game.shards() < 3 or Game.s.stations.has(d.name):
		return
	hero.gesture("cast")
	Game.s.stations[d.name] = true
	var at := LevelBuilder.v3(d.pos) + Vector3.UP * 1.5
	for i in 3:
		ShotFx.flash(level, at + Vector3(0.3 * (i - 1), 0.1, 0), Color(0.45, 0.75, 1.0), 1.0, 0.8)
	for g in layout.get("gates", []):
		if g.needs == "shards" and not Game.door_open(g.name):
			Game.s.doors[g.name] = true
			_gate_gone(g, false)
	Game.changed.emit()


func _stand_at(d: Dictionary) -> void:
	hero.velocity = Vector3.ZERO
	create_tween().tween_property(hero.model, "rotation:y", hero.model.rotation.y + angle_difference(hero.model.rotation.y, deg_to_rad(d.stand_yaw)), 0.25)


func harvest(d: Dictionary) -> void:
	var h: Dictionary = Game.loot.harvest[d.name]
	var first: bool = not Game.s.stations.has(d.name)
	Game.s.stations[d.name] = true
	Game.s.harvest[d.name] = float(Game.s.time) + float(h.regrow_s)
	hero.gesture("cast")
	pop.trigger("station:" + d.name)
	Sfx.play_at("harvest", LevelBuilder.v3(d.fx), 0.0)
	Game.give(h.item, int(h.count))
	ui.item_toast(h.item, int(h.count))
	if first:
		station_found(d.name)


func station_found(n: String) -> void:
	for a in Game.AMMO:
		if Game.loot.ammo[a].get("unlocked_by", "") == n:
			ui.toast(Tx.t("new_ammo", [Game.item_name(a)]), UiKit.GOLD)


## Called by the crafting panels: the animation and the effect, the panel stays open.
func crafted(station: String, d: Dictionary, r: Dictionary, first: bool) -> void:
	hero.gesture("joy" if first else "cast")
	pop.trigger("station:INT_station_" + station)
	Sfx.play_at({"cauldron": "brew", "anvil": "anvil"}.get(station, "unseal"), LevelBuilder.v3(d.fx), 0.0)


func spend_upgrade(u: Dictionary) -> bool:
	var lv := int(Game.s.upgrades.get(u.id, 0))
	if lv >= u.levels.size():
		return false
	if coop.asks():
		return coop.order("rune", u.id, u.levels[lv].cost, lv)
	if not Game.pay(u.levels[lv].cost):
		return false
	Game.s.upgrades[u.id] = lv + 1
	_jacket()
	Game.changed.emit()
	return true


## Starlight from the lens of the telescope, once in a while: nobody stands before a red crystal without a charge.
func take_starlight(d: Dictionary) -> void:
	if harvest_left(d.name) > 0.0:
		return
	var h: Dictionary = Game.loot.starlight
	Game.s.harvest[d.name] = float(Game.s.time) + float(h.regrow_s)
	hero.gesture("cast")
	pop.trigger("station:" + d.name)
	Sfx.play("harvest", -2.0)
	Game.give(h.item, int(h.count))
	ui.item_toast(h.item, int(h.count))


# ------------------------------------------------------------------ pause
func pause() -> void:
	if not playing or busy or story.playing or menus.is_open():
		return
	menus.pause()


func to_menu() -> void:
	Game.save()
	if Game.paired:
		Net.bye()
	show_title()


# ------------------------------------------------------------------ the pair
func pair_begins() -> void:
	menus.close_all()                             # the friend has come while his code was on the screen
	coop.tougher(true)
	refresh_mode()
	ui.big_title(Tx.t("pair_title"), Tx.t("pair_text_leo" if Net.guest else "pair_text", [coop.mate_name()]))
	Sfx.play("pair", 0.0)
	ui.pair.begins()
	if felix and coop.felix_lives():
		felix.say("pair")


## `why`: bye | timeout. Selena goes on; a guest chooses.
func pair_ends(why: String, who: String, was_guest: bool) -> void:
	Sfx.play("pair_over", -2.0)
	refresh_mode()
	if was_guest:
		while (busy or story.playing) and playing:                    # in a door, or falling asleep
			await get_tree().process_frame
		if not playing or Game.paired:
			return
		menus.left_alone(who, why)
		return
	ui.banner(Tx.t("mate_left" if why == "bye" else "mate_gone", [who]), 3.5)
	if felix:
		felix.say("pair_left")


## "Go on from here alone": the same place, but as Selena, in a file of its own.
func go_on_alone() -> void:
	menus.close_all()
	var p := hero.global_position
	var yaw := rad_to_deg(hero.model.rotation.y)
	CoopFiles.make_own(Game.slot)
	step = {}
	_make_hero()
	hero.armed = armed_in(level_id)
	hero.in_moonlight = wild()
	hero.teleport(p, yaw)
	coop.started()
	show_cache_again()
	Game.changed.emit()
	Game.save()
	busy = false


func own_game_again() -> void:
	Game.slot = ""
	Game.hero_id = "selena"
	continue_game()


## The pointer, the time and the input follow what is on the screen.
func refresh_mode() -> void:
	var open := menus.is_open()
	if hero and hero.input:
		hero.input.enabled = playing and not open
	get_tree().paused = open and menus.pauses() and not Game.paired      # a menu of one never stops the world of two
	if playing and not open and not Game.touch and not Game.flags.has("autotest") and not Game.flags.has("tour"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(e: InputEvent) -> void:
	if not playing:
		return
	if e.is_action_pressed("pause") and not menus.is_open():
		pause()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("journal") and not menus.is_open() and not busy and not story.playing:
		menus.journal()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and not Game.touch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not menus.is_open():
		refresh_mode()                       # the browser gives the pointer only after a click


# ------------------------------------------------------------------ every frame
func _process(dt: float) -> void:
	if not playing or not hero or not level:
		return
	if get_tree().paused:
		return
	var rdt := dt / maxf(Engine.time_scale, 0.01)
	_t += dt
	Game.s.time = float(Game.s.time) + dt
	if hero.global_position.y < float(layout.kill_y) and hero.alive and not busy:
		_out_of_world()
	if story.playing:
		use = {}
	elif not busy and hero.alive and not menus.is_open():
		use = _find_use()
		if hero.input.take("interact"):
			interact()
		elif Game.ring_of(level_id) > 0:
			_walk_through()
		if hero.input.take("drink"):
			coop.flasks.drink()
		if hero.input.take("throw"):
			coop.flasks.throw()
		for q in [["potion_next", 1], ["potion_prev", -1]]:
			if hero.input.take(q[0]):
				Game.next_potion(q[1])
				Sfx.play("toggle", -8.0)
		if hero.input.take("mark") and Game.paired:
			ui.pair.toggle()
	elif not busy:
		use = {}
		if not hero.down:                      # the fallen one gives up with it
			hero.input.take("interact")
	else:
		use = {}
	var foe := boss()
	var duel: bool = foe != null and foe.awake and foe.state != Beast.DEAD
	if level_id == "mother" and hero.alive and not busy and not Game.cleared("mother"):
		Game.recharge(rdt * BOSS_MOON if duel else dt)      # the great window lets the moon in
	if duel and foe.phase > _boss_phase and hero is HeroSelena and hero.alive:      # what breaks out of him is moonlight
		Game.give("ammo_moon", PHASE_CHARGES)
		ui.item_toast("ammo_moon", PHASE_CHARGES)
	_boss_phase = foe.phase if duel else 99
	if not portraits.is_empty():
		_portraits()
	if wild() and hero.alive and not busy:
		_pick_up()
		Game.recharge(rdt * BOSS_MOON if duel or beacons and beacons.active >= 0 else dt)      # her slow time while she aims does not slow the moon there
		_respawn_t += dt
		if _respawn_t > 3.0:
			_respawn_t = 0.0
			_respawn()
	if felix:
		felix.led = not coop.felix_lives()
	_slow_motion(rdt)
	_music()
	_quests(dt)
	_save_t += dt
	if _save_t > 45.0:
		_save_t = 0.0
		if not wild():
			Game.save()
	_bored(dt)


func _slow_motion(rdt: float) -> void:
	if Game.paired:                              # nobody slows the time of another player; see Beast.focused
		Engine.time_scale = 1.0
		return
	if menus.is_open():
		Engine.time_scale = 1.0
		return
	_hit_stop = maxf(0.0, _hit_stop - rdt)
	var want := hero.time_wanted()
	if _hit_stop > 0.0:
		want = 0.12
	Engine.time_scale = move_toward(Engine.time_scale, want, rdt * 5.0)


func _music() -> void:
	if not hero.alive or story.playing:
		return
	if not wild() and beasts.is_empty():
		Sfx.set_theme("castle")
		return
	var fight := false
	for b in beasts:
		if is_instance_valid(b) and b.fighting() and b.global_position.distance_to(hero.global_position) < 26.0:
			fight = true
			break
	var great := _boss_near() and boss().global_position.distance_to(hero.global_position) < 45.0      # also while it hides
	_quiet_t = maxf(0.0, _quiet_t - get_process_delta_time())
	if Sfx.theme in ["boss", "last"] and not great:                                     # it is dead or asleep again: the last straggler gets no fight music
		_quiet_t = 15.0
		_hint_t = 0.0
	if great or fight and _quiet_t <= 0.0:
		_hint_t = 6.0
	_hint_t = maxf(0.0, _hint_t - get_process_delta_time())
	var calm: String = "dawn" if Game.cleared(level_id) else {"ring2": "thicket", "ring3": "swamp", "ring4": "heart", "mother": "mother"}.get(level_id, "forest")
	var war: String = "fight" if not great else ("last" if level_id == "mother" else "boss")
	Sfx.set_theme(war if _hint_t > 0.0 else calm)


var _idle_t := 0.0

## Standing around in the castle for long: Felix offers a hint.
func _bored(dt: float) -> void:
	if wild() or busy or story.playing or menus.is_open() or not coop.felix_lives() or hero.input.move.length() > 0.1:
		_idle_t = 0.0
		return
	_idle_t += dt
	if _idle_t > 25.0 and felix and not felix.talking():
		_idle_t = -60.0
		var h := Felix.hint()
		felix.say(h[0], h[1])


## Below the world: back to where the hero stood a moment ago, and he is told so. If that place lets him fall again, to the entrance.
func _out_of_world() -> void:
	busy = true
	hero.frozen = true
	await ui.fade(1.0, 0.25)
	if not is_instance_valid(hero) or level == null:
		return
	var m := level.find_child("MARK_spawn", true, false) as Node3D
	var at := m.global_position + Vector3.UP * 0.1
	var yaw := rad_to_deg(m.rotation.y)
	if hero.firm != Vector3.INF and hero.firm.y > float(layout.kill_y) + 1.0 and _t - _fell_at > 8.0:
		at = hero.firm + Vector3.UP * 0.1
		yaw = rad_to_deg(hero.model.rotation.y) + 180.0
	_fell_at = _t
	hero.teleport(at, yaw)
	hero.frozen = false
	busy = false
	ui.toast(Tx.t("fell_out"), UiKit.DIM)
	await ui.fade(0.0, 0.35)


## The open way to the next ring needs no key: whoever walks into it goes there. Behind it the forest ends.
func _walk_through() -> void:
	for d in layout.get("doors", []):
		if d.kind != "way" or not Game.way_open(d.get("needs", "")):
			continue
		var out := -Vector3(sin(deg_to_rad(d.yaw)), 0, cos(deg_to_rad(d.yaw)))
		var to := hero.global_position - LevelBuilder.v3(d.pos)
		if to.dot(out) > 0.1 and absf(to.dot(out.cross(Vector3.UP))) < 5.0 and absf(to.y) < 3.0:
			_use_door(d)
			return


# ------------------------------------------------------------------ tasks
## Four times a second: what is done, what comes next, and Felix says so when he is near and silent.
func _quests(dt: float) -> void:
	_quest_t -= dt
	if _quest_t > 0.0:
		return
	_quest_t = 0.25
	for id in Quests.update():
		quest_over(id)
	if (wild() or level_id == "mother") and not busy:
		check_ring()
	var next := Quests.step()
	if next.id != step.get("id", "") or next.felix != step.get("felix", ""):
		_quest_say = next.felix
	if next != step:
		step = next
		ui.quest(step)
	if not coop.felix_lives():                   # the other side lets him speak about it
		_quest_say = ""
	if _quest_say == "" or not felix or busy or story.playing or not Game.s.intro or menus.is_open():      # nothing before the opening scene
		return
	if felix.talking() or felix.global_position.distance_to(hero.global_position) > 16.0:
		_quest_pause = 0.8
		return
	_quest_pause -= 0.25
	if _quest_pause <= 0.0:
		felix.say(_quest_say)
		_quest_say = ""


## Done here or on the partner's side: both hear of it, both get the present.
func quest_over(id: String) -> void:
	ui.quest_done(Tx.t("q_" + id))
	Sfx.play("quest", -4.0)
	if id == "book":                          # so that the rune bench has something to start with
		Game.give("crystal", 1)
		ui.item_toast("crystal", 1)
		ui.toast(Tx.t("book_crystal"), UiKit.GOLD)


## After the dawn nobody fights, so the beasts leave a trophy at their places: no task can get stuck for want of one.
func _shed() -> void:
	for z in pop.data.zones:
		if z.get("boss", false) and z.who != "bear":
			continue
		var list: Array = Game.loot.drops[z.who].filter(func(d): return d.item != "crystal" or z.who == "bear")
		var d: Dictionary = list[randi() % list.size()]
		_drop(d.item, int(d.count[1]), LevelBuilder.v3(z.pos))
