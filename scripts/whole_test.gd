extends "res://scripts/autotest.gd"
## --whole[=<seed>] [--hero=leo] [--skill=0.5] [--from=<save>] [--stop=<step>] [--hours=5]: a bot plays the game from its first minute to the names at
## the end. It only follows the task on the screen, walks everywhere under the open sky, has the hands of a person (human_brain.gd), reads what
## is there to read and sees the scenes. Tells how long every task took. Rooms of the castle: it is set before a thing, the way costs its time.
##   bash tools/whole_test.sh [seed] [leo] [flags]        saves of every task -> build/whole/<name>/<step>.json

const Brain := preload("res://scripts/human_brain.gd")
const FOES := ["fox", "wolf", "boar", "bear", "stag", "lynx", "owl", "drowned", "toad", "crawler", "knight", "shade"]

var brain: RefCounted
var clock := 0.0                           ## seconds of a real person
var spent := {}                            ## step -> seconds
var where := {}                            ## level -> seconds
var fights := {}                           ## kind -> [won, lost, seconds, hurt]
var helped := 0                            ## times the bot was lifted out of a corner
var skip := {}                             ## beasts nobody gets at
var out := ""
var _step := ""
var _step_at := 0.0
var _here := 0.0
var _floor := {}
var _floor_of := ""
var _chores := true
var _loops := 0
var _deaths := {}
var _sightseen := {}


var _tick := 0
var _what := ""
var _lured := 0.0
var _no_way := 0
var _last_home := -999.0
var _wisps_out := 0

func _process(_dt: float) -> void:
	_lured = _lured + _dt if hero and is_instance_valid(hero) and hero.lured.length() > 0.2 else 0.0
	if _lured > 5.0 and world.wisps:                       # a person shoots the light or drinks the torch
		_lured = 0.0
		var best := {}
		for o in world.wisps.list:
			if not o.out and (best.is_empty() or o.wisp.global_position.distance_to(hero.global_position) < best.wisp.global_position.distance_to(hero.global_position)):
				best = o
		if not best.is_empty():
			world.wisps.put_out(best)
			_wisps_out += 1
	var now := Time.get_ticks_msec()
	if _tick and now - _tick > 4000:
		note("     %s SLOW FRAME %d ms after: %s" % [_stamp(), now - _tick, _what])
	_tick = now
	if Engine.get_process_frames() % 7200 == 0:
		note("     %s ... %s, %s at %s, hp %.0f, %s" % [_stamp(), _what, world.level_id, hero.global_position.round() if hero else "-", hero.health if hero else 0.0, [_charges(), _step, _loops, world.busy, hero.frozen if hero else "", hero.alive if hero else "", world.menus.is_open(), get_tree().paused, bot.move if bot else ""]])
	clock += get_process_delta_time() / maxf(Engine.time_scale, 0.01)
	if world and world.level_id != "":
		where[world.level_id] = float(where.get(world.level_id, 0.0)) + get_process_delta_time() / maxf(Engine.time_scale, 0.01)


func note(t: String) -> void:
	super.note(t)
	if out == "":
		return
	if _file == null:
		_file = FileAccess.open(_at_disk("play.txt"), FileAccess.WRITE)
	_file.store_line(t)
	_file.flush()


var _file: FileAccess


func _at_disk(n: String) -> String:
	return out + n if out.is_absolute_path() else ProjectSettings.globalize_path("res://" + out + n)


func _stamp() -> String:
	return "%d:%02d:%02d" % [int(clock) / 3600, int(clock) / 60 % 60, int(clock) % 60]


func run() -> void:
	var sd := str(Game.flags.whole)
	seed(int(sd) if sd.is_valid_int() else 1)
	Game.settings.lang = "ru"
	out = str(Game.flags.get("out", "build/whole/x")) + "/"
	DirAccess.make_dir_recursive_absolute(_at_disk(""))
	brain = Brain.new()
	brain.skill = float(Game.flags.get("skill", 0.5))
	if Game.flags.has("from"):
		Game.load_save(str(Game.flags.from))
		await world.start("hall" if Game.s.intro else "bedroom", "MARK_spawn")
	else:
		await world.new_game()
	var last := str(Game.flags.get("stop", "free"))
	var most := float(Game.flags.get("hours", 5.0)) * 3600.0
	while clock < most:
		await _ready_to_act()
		Quests.update()
		var s := Quests.step()
		_told(s)
		if s.id == last:
			break
		if fails > 0:
			break
		await _do(s)
	_told({"id": "end"})
	await _report(last)


func _told(s: Dictionary) -> void:
	if s.id == _step:
		return
	if _step != "":
		spent[_step] = float(spent.get(_step, 0.0)) + clock - _step_at
		note("%s  %-12s %5.1f min   deaths %d, kills %d, shots %d, moon %d+%d, heal %d, items %s" % [_stamp(), _step, (clock - _step_at) / 60.0, Game.s.deaths, Game.s.kills, Game.s.shots,
			Game.count("ammo_moon"), Game.count("essence_moon"), Game.count("potion_heal"), _bag()])
		Game.write_save(_at_disk(s.id + ".json"))
	_step = s.id
	_step_at = clock
	_loops = 0


func _bag() -> String:
	var a := []
	for k in ["tuft", "fang", "acorn", "quill", "bristle", "antler", "feather", "algae", "chitin", "dust", "claw", "crystal"]:
		if Game.count(k):
			a.append("%s %d" % [k, Game.count(k)])
	return ", ".join(a)


func _report(last: String) -> void:
	if last == "free":
		check("the story has an end", Quests.step().id == "free" and Game.cleared("mother"), Quests.step().id)
	check("in time", clock < float(Game.flags.get("hours", 5.0)) * 3600.0, _stamp())
	var a := []
	for k in where:
		a.append("%s %.0f" % [k, where[k] / 60.0])
	note("minutes per place: " + ", ".join(a))
	a = []
	for k in fights:
		var f: Array = fights[k]
		a.append("%s %d/%d %.0f s, hurt %.0f" % [k, f[0], f[1], f[2] / maxf(1, f[0] + f[1]), f[3] / maxf(1, f[0] + f[1])])
	note("fights won/lost: " + "; ".join(a))
	note("upgrades %s, doors %s" % [Game.s.upgrades, Game.s.doors.keys()])
	note("wisps put out %d" % _wisps_out)
	note("deaths %s, lifted out of corners %d times, missing sounds %s" % [_deaths, helped, Sfx.missing.keys()])
	note("paths: %d in %d s of %d s" % [_paths, _path_ms / 1000, Time.get_ticks_msec() / 1000])
	note("%s of play, seed %s, %s, skill %.1f" % [_stamp(), Game.flags.whole, Game.hero_id, brain.skill])
	note("PASSED" if fails == 0 else "FAILED")
	get_tree().quit(0 if fails == 0 else 1)


# ------------------------------------------------------------------ states
func _ready_to_act() -> void:
	if hero and not hero.alive:
		_deaths[world.level_id + ":" + _step] = int(_deaths.get(world.level_id + ":" + _step, 0)) + 1
		_chores = true
	await until(func(): return world.hero and world.hero.alive and not world.busy and not world.story.playing and not world._dawn_running and not world.hero.frozen, 240.0)
	if world.hero != hero or bot == null or world.hero.input != bot:
		_attach_bot()
		brain.setup(hero, bot)


func _free() -> bool:
	return hero.alive and not world.busy and not world.story.playing


func _do(s: Dictionary) -> void:
	_loops += 1
	if _loops > 250:
		check("the task '%s' can be done" % s.id, false, [world.level_id, hero.global_position.round(), s.target, s.how])
		return
	var t: Dictionary = s.target
	if not world.wild() and world.level_id != "mother":
		if await _at_home(t.level):
			return
	if t.level != world.level_id:
		await _travel(t.level)
	elif t.has("station"):
		await _station(t.station)
	elif t.has("light"):
		await _lamp()
	elif t.has("door"):
		await _through(t.door)
		await wait(1.6)
	elif t.has("beacon"):
		await _beacon()
	elif t.has("cache"):
		if await _walk(world.cache_node.global_position if world.cache_node else hero.global_position, 1.2) and world.use.get("kind", "") == "cache":
			bot.press("interact")
			await wait(1.0)
		else:
			await wait(0.3)
	elif t.has("beast"):
		await _hunt_for(s)
	else:
		await wait(1.0)


# ------------------------------------------------------------------ the castle
func _set_before(at: Vector3) -> void:
	var d := at - hero.global_position
	var sec := Vector2(d.x, d.z).length() * 1.3 / 3.6 + absf(d.y) * 1.2 + 0.8      # the way, with a look around
	await wait(sec)
	hero.teleport(at + Vector3.UP * 0.05, rad_to_deg(hero.model.rotation.y))
	await wait(0.3)


func _use_here(n: String) -> bool:
	if world.use.is_empty() or world.use.data.name != n:
		await wait(0.5)
	if world.use.is_empty() or world.use.data.name != n:
		check("prompt for " + n, false, [world.use, hero.global_position])
		return false
	if not world.use.get("ok", true):
		note("     %s is closed: %s" % [n, world.use.get("text", "")])
		return false
	bot.press("interact")
	await wait(0.4)
	return true


func _door_to(id: String) -> Dictionary:
	for d in world.layout.doors:
		if d.target == id:
			return d
	return {}


func _through(n: String) -> bool:
	for d in world.layout.doors:
		if d.name == n:
			var at := LevelBuilder.v3(d.use)
			if world.wild():
				if not await _walk(at, 0.7):
					return false
				hero.teleport(at + Vector3.UP * 0.1, rad_to_deg(hero.model.rotation.y))
				await wait(0.2)
			else:
				await _set_before(at)
			var shut: bool = d.locked and not Game.door_open(d.name)
			if not await _use_here(n):
				return false
			if shut:
				note("     %s opens %s" % [_stamp(), n])
				return true
			if world.menus.is_open() and world.level_id == "hall":       # the beacons show the way
				await wait(2.0)
				var far: String = world.beacon_way()
				var want: bool = far == _goal
				world.leave_castle(d, want)
				await until(func(): return world.level_id == (far if want else d.target) and not world.busy, 15.0)
				await _arrived()
				return true
			var ok := await until(func(): return world.level_id == d.target and not world.busy, 15.0)
			if ok:
				await _arrived()
			return ok
	return false


func _arrived() -> void:
	await _ready_to_act()
	_sightseen[world.level_id] = int(_sightseen.get(world.level_id, 0)) + 1
	await wait(7.0 if _sightseen[world.level_id] == 1 else 1.0)       # looks around


var _goal := ""

func _travel(to: String) -> void:
	_goal = to
	var here: String = world.level_id
	if world.wild() and Game.cleared(here) and here != to:             # the moon stone
		var r := Game.ring_of(to)
		var way := "hall"
		if r > 0:
			way = ""
			for l in Game.RINGS:
				if l != here and Game.cleared(l) and Game.ring_of(l) <= r and Game.ring_of(l) > Game.ring_of(here):
					way = l
		if way != "" and way in world.circle_ways() and not (r > 0 and way == ""):
			if await _walk(LevelBuilder.v3(world.layout.stations.filter(func(x): return x.name == "INT_station_circle")[0].stand), 0.7):
				if await _use_here("INT_station_circle"):
					await wait(2.0)
					world.circle_to(way)
					await until(func(): return world.level_id == way and not world.busy, 15.0)
					await _arrived()
			return
	if here == "ring4" and Game.cleared("ring4") and to != "ring4":
		to = "hall"
	var next := Quests.next_level(here, to)
	var d := _door_to(next)
	if d.is_empty():
		check("a door from %s to %s" % [here, next], false)
		return
	if await _gate_before(LevelBuilder.v3(d.use)):
		return
	await _through(d.name)


func _lamp() -> void:
	var best := {}
	for l in world.layout.lights:
		if not Game.is_lit(world.level_id, l.name) and (best.is_empty() or hero.global_position.distance_to(LevelBuilder.v3(l.pos)) < hero.global_position.distance_to(LevelBuilder.v3(best.pos))):
			best = l
	var p := LevelBuilder.v3(best.pos)
	var off := Vector3(0, 0, 1.2)
	for i in 12:                                       # a free place beside it
		var q := p + Vector3(1.3, 0, 0).rotated(Vector3.UP, i * TAU / 12.0)
		var g: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.6, q + Vector3.DOWN * 3.0, Hero.LAYER_WORLD, [hero.get_rid()]))
		if g and p.y - g.position.y < 1.8 and _fits(g.position):
			off = g.position - p
			break
	await _set_before(p + off)
	await _use_here(best.name)
	await wait(1.0)


func _read(letters: float) -> void:
	await wait(1.0 + letters / 17.0)


func _station(n: String) -> void:
	var d: Dictionary = world.layout.stations.filter(func(x): return x.name == n)[0]
	var at := LevelBuilder.v3(d.stand)
	if world.wild():
		if not await _walk(at, 0.7):
			return
	else:
		var lamp: String = world._light_needed(n)
		if lamp != "" and not Game.is_lit(world.level_id, lamp):
			await _lamp()
			return
		await _set_before(at)
	if not await _use_here(n):
		await wait(2.0)                                # a plant that grows
		return
	if n == "INT_station_lectern":
		for i in 8:
			await _read(330.0)
			if Game.s.pages.size() >= world.menus.pages_open():
				break
			world.menus.back()
			await wait(0.4)
			bot.press("interact")
			await wait(0.4)
	elif d.has("letter") or d.has("portrait") or n == "INT_station_mother":
		await _read(300.0)
	elif world.menus.is_open():
		await wait(2.5)
		await _work(n.trim_prefix("INT_station_"), d)
	world.menus.close_all()
	await wait(0.5)


## Buys and brews what a person with some sense would.
func _work(k: String, d: Dictionary) -> void:
	for u in Game.loot.upgrades:
		if u.station == k:
			while world.spend_upgrade(u):
				note("     %s buys %s %d" % [_stamp(), u.id, Game.s.upgrades[u.id]])
				await wait(2.0)
	if k == "telescope":
		world.take_starlight(d)
	if k == "cauldron":
		if Quests.finished("greenhouse") and Quests.step().target.get("station", "") != "INT_station_cauldron":
			_brew("heal_algae", 3, "potion_heal")
			_brew("heal", 3, "potion_heal")
		for r in ["fire_antler", "fire_bristle", "fire_acorn", "burst_chitin", "burst_quill"]:
			if (hero is HeroSelena or _step == "charge") and Game.count("ammo_fire") < 8:
				_times(r, 1)
		if hero is HeroSelena and Game.count("ammo_pierce") < 4 and Game.count("essence_pierce") == 0:
			_times("pierce_feather", 1)
		for r in [["moon_fang", "fang", 4], ["moon_tuft", "tuft", 4], ["moon_dust", "dust", 4], ["moon_feather", "feather", 3], ["moon_antler", "antler", 3]]:
			while Game.count(r[1]) > int(r[2] if Quests.finished("brew") else 0) and Game.count("essence_moon") < 14 and _times(r[0], 1):
				pass
		var now := Quests.step()                          # what the task asks for comes before what he would like to keep
		var want := maxi(3, int(now.of)) if now.target.get("station", "") == "INT_station_cauldron" and now.id != "charge" else 3
		for r in ["moon_dust", "moon_feather", "moon_antler", "moon_fang", "moon_tuft", "moon_crystal", "moon_any"]:
			while Game.count("essence_moon") < want and _times(r, 1):
				pass
		await wait(6.0)
	if k == "anvil":
		var saves: bool = Quests.step().id in ["brew", "greenhouse", "library", "rune", "observatory"]
		for a in ["fire", "burst", "pierce", "moon"]:
			while Game.count("ammo_" + a) < Game.ammo_max("ammo_" + a) and Game.count("essence_" + a) > (0 if a != "moon" or Quests.finished("greenhouse") else 2) and not (a == "moon" and saves and Game.count("ammo_moon") >= 4) and _times("charge_" + a, 1):
				pass
		await wait(5.0)


func _times(id: String, n: int) -> bool:
	for r in Game.loot.recipes:
		if r.id == id:
			return Game.craft(r, n)
	return false


func _brew(id: String, most: int, what: String) -> void:
	while Game.count(what) < most and _times(id, 1):
		pass


## Between two walks: the forge, the plants, the benches, the doors that are not on the list of tasks. True when something was done.
func _at_home(to: String) -> bool:
	if not _chores or not Quests.finished("greenhouse") or Game.ring_of(to) == 0 and to != "mother":
		return false
	_chores = false
	note("     %s chores before %s: %s" % [_stamp(), to, _bag()])
	if Game.count("potion_heal") < 3 or Game.count("ammo_moon") < 8 or Game.count("fang") + Game.count("tuft") > 6:
		if hero is HeroSelena and Game.s.stations.has("INT_station_fireflower"):
			for n in ["INT_station_fireflower", "INT_station_burstpod"]:
				if world.harvest_left(n) <= 0.0:
					await _go_room("greenhouse")
					await _station(n)
		await _go_room("forge")
		await _station("INT_station_cauldron")
		if hero is HeroSelena:
			await _station("INT_station_anvil")
	if Game.s.ring1:
		for x in [["INT_door_potions", "forge", "potions"], ["INT_door_armory", "hall", "armory"]]:
			if not Game.door_open(x[0]) and Game.can_pay(Game.loot.doors[x[0]]) and Quests.finished("observatory"):
				await _go_room(x[1])
				await _through(x[0])
				await wait(1.6)
				await _go_room(x[2])
				await _lamps_here()
	for u in Game.loot.upgrades:
		var lv := int(Game.s.upgrades.get(u.id, 0))
		var room: String = {"runebench": "library", "swordbench": "armory", "jackets": "armory", "potiontable": "potions"}[u.station]
		if lv < u.levels.size() and Game.can_pay(u.levels[lv].cost) and Game.s.doors.has("INT_door_" + room):
			if u.id in ["moon_blade", "light_grip"] and hero is HeroSelena or u.id in ["runed_barrel", "moon_reservoir", "steady_rune"] and hero is HeroLeo:
				continue
			await _go_room(room)
			await _lamps_here()
			await _station("INT_station_" + u.station)
	if hero is HeroSelena and Game.s.stations.has("INT_station_telescope") and Game.count("ammo_pierce") < 3 and Game.count("essence_pierce") == 0:
		await _go_room("observatory")
		await _station("INT_station_telescope")
		await _go_room("forge")
		await _station("INT_station_anvil")
	return true


func _lamps_here() -> void:
	while Game.lit_count(world.level_id) < world.layout.lights.size() and fails == 0:
		await _lamp()


func _go_room(id: String) -> void:
	var n := 0
	while world.level_id != id and n < 6 and fails == 0:
		n += 1
		await _ready_to_act()
		await _through(_door_to(Quests.next_level(world.level_id, id)).name)


# ------------------------------------------------------------------ under the open sky
func _fits(p: Vector3) -> bool:
	var c := CapsuleShape3D.new()
	c.radius = 0.36
	c.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = c
	q.collision_mask = Hero.LAYER_WORLD
	q.exclude = [hero.get_rid()]
	q.transform.origin = p + Vector3.UP * 0.95
	return hero.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


const CELL := 0.5

## The way over the ground on a grid of half a metre, only over dry land when there is such a way. Ends in the nearest reachable point.
func _path(to: Vector3, near: float, wet := false) -> Array:
	var t0 := Time.get_ticks_msec()
	var w := _find_path(to, near, wet)
	_path_ms += Time.get_ticks_msec() - t0
	_paths += 1
	return w


var _path_ms := 0
var _paths := 0


func _find_path(to: Vector3, near: float, wet := false) -> Array:
	if _floor_of != "%s %d" % [world.level_id, Game.s.doors.size()]:
		_floor_of = "%s %d" % [world.level_id, Game.s.doors.size()]
		_floor.clear()
	var space := hero.get_world_3d().direct_space_state
	var low := float(hero.mire.get("slow", -99.0)) if not wet else float(hero.mire.get("deep", -99.0)) + 0.1
	var cell := func(p: Vector3) -> Vector2i: return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))
	var start: Vector2i = cell.call(hero.global_position)
	var goal: Vector2i = cell.call(to)
	var y := {start: hero.global_position.y}
	var cost := {start: 0.0}
	var came := {start: start}
	var bins := {0: [start]}
	var bin := 0
	var best := start
	var best_d := INF
	var steps := 0
	var limit := (start - goal).length() * 2.5 + 60.0
	while not bins.is_empty() and steps < 60000:
		if not bins.has(bin):
			bin += 1
			if bin > 2000:
				break
			continue
		var i: Vector2i = bins[bin].pop_back()
		if bins[bin].is_empty():
			bins.erase(bin)
		steps += 1
		var left := Vector2(i - goal).length() * CELL
		if left < best_d:
			best_d = left
			best = i
			if left <= maxf(near, CELL * 0.75):
				break
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var j := i + s
			var c: float = cost[i] + s.length()
			if cost.has(j) and cost[j] <= c or c > limit:
				continue
			var key := Vector3i(j.x, j.y, roundi(float(y[i]) / 1.5))
			if not _floor.has(key):
				var p := Vector3(j.x * CELL, float(y[i]) + 1.2, j.y * CELL)
				var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 2.4, Hero.LAYER_WORLD, [hero.get_rid()]))
				_floor[key] = g.position.y if g and _fits(g.position) else INF
			var h: float = _floor[key]
			if not is_finite(h) or h < low or h - float(y[i]) > 0.36 * s.length() or float(y[i]) - h > 0.7:
				continue
			cost[j] = c
			came[j] = i
			y[j] = h
			var f := int(c + Vector2(j - goal).length())
			if f < bin:
				f = bin
			if not bins.has(f):
				bins[f] = []
			bins[f].append(j)
	if best_d > near + 2.5 and not wet and hero.mire.has("slow"):
		return _find_path(to, near, true)
	var way := []
	var i := best
	while came[i] != i:
		way.push_front(Vector3(i.x * CELL, y[i], i.y * CELL))
		i = came[i]
	return way


## Walks there. Beasts that attack on the way are fought. False: something came between, or there is no way.
func _walk(to: Vector3, near: float, brave := true) -> bool:
	var tries := 0
	while tries < 6 and _free():
		tries += 1
		_what = "path to %s" % to
		var way := _path(to, near)
		if way.is_empty():
			var d0 := to - hero.global_position
			if Vector2(d0.x, d0.z).length() < near + 0.8:
				return true
			await wait(0.5)
			if tries == 2:                              # shut in: the ground is looked at anew, then he is lifted to the path
				_floor.clear()
			elif tries == 4 and world.wild():
				var best := Vector3.INF
				for q in world.layout.path:
					if float(q[2]) > float(world.layout.play.z[0]) and LevelBuilder.v3(q).distance_to(hero.global_position) < best.distance_to(hero.global_position):
						best = LevelBuilder.v3(q)
				helped += 1
				note("     %s shut in at %s in %s, lifted to %s" % [_stamp(), hero.global_position.round(), world.level_id, best.round()])
				hero.teleport(best + Vector3.UP * 0.4, 0)
				await wait(3.0)
			continue
		var i := 0
		var still := 0.0
		var last := hero.global_position
		var again := false
		while i < way.size():
			await get_tree().process_frame
			if not _free():
				bot.clear()
				return false
			var foe := _threat() if brave else null
			if foe:
				bot.clear()
				await _fight(foe)
				again = true
				tries = 0
				break
			if hero.health < hero.max_health * 0.45 and hero.combat_t > 6.0:   # gets his breath back
				bot.move = Vector2.ZERO
				await wait(4.0)
				continue
			while i < way.size() and Vector2(way[i].x - hero.global_position.x, way[i].z - hero.global_position.z).length() < 0.6:
				i += 1
			if i >= way.size():
				break
			var p: Vector3 = way[mini(i + 1, way.size() - 1)]
			var d := p - hero.global_position
			var want := atan2(-d.x, -d.z)
			hero.cam_yaw = lerp_angle(hero.cam_yaw, want, 0.12)
			bot.move = Vector2(sin(hero.cam_yaw - want), cos(hero.cam_yaw - want))
			bot.sprint = way.size() - i > 30 and int(clock) % 14 < 5
			still += get_process_delta_time()
			if Beast._flat(hero.global_position - last).length() > 0.7:
				last = hero.global_position
				still = 0.0
			elif still > 1.0 and still < 1.05:
				bot.press("jump")
			elif still > 3.0:
				helped += 1
				note("     %s stuck in %s at %s on the way to %s, next %s" % [_stamp(), world.level_id, hero.global_position.snapped(Vector3.ONE * 0.1), to.round(), p.snapped(Vector3.ONE * 0.1)])
				for x in [p, (p + hero.global_position) * 0.5]:       # not this way again
					for k in _floor.keys():
						if absf(k.x * CELL - x.x) < 0.3 and absf(k.y * CELL - x.z) < 0.3:
							_floor[k] = INF
				p = way[mini(i + 4, way.size() - 1)]
				hero.teleport(p + Vector3.UP * 0.3, 0)
				await wait(3.0)
				again = true
				break
		bot.clear()
		if not again:
			var e := to - hero.global_position
			if Vector2(e.x, e.z).length() < near + 0.8:
				return true
			note("     %s no way in %s from %s to %s" % [_stamp(), world.level_id, hero.global_position.round(), to.round()])
			_no_way += 1
			if _no_way % 3 == 0:                          # the marks of former troubles have shut him in
				_floor.clear()
			if _no_way % 6 == 0 and world.wild():
				var best := Vector3.INF
				for q in world.layout.path:
					if LevelBuilder.v3(q).distance_to(hero.global_position) < best.distance_to(hero.global_position):
						best = LevelBuilder.v3(q)
				helped += 1
				hero.teleport(best + Vector3.UP * 0.4, 0)
				await wait(1.0)
			return false
	return false


func _seen(b: Beast) -> bool:
	return hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(hero.global_position + Vector3.UP * 1.5, b.look.weak_position() if b.look else b.global_position + Vector3.UP, Hero.LAYER_WORLD)).is_empty()


## Who is on him, or near enough to be shot.
func _threat() -> Beast:
	var best: Beast = null
	var near := INF
	for b: Beast in world.beasts:
		if not is_instance_valid(b) or b.state == Beast.DEAD or b is Boss and not b.awake or clock - float(skip.get(b.id, -99.0)) < 15.0:
			continue
		var d := b.global_position.distance_to(hero.global_position)
		var close := 11.0 if b.state in Beast.FIGHT else (13.0 if hero is HeroSelena else 8.0)
		if d < close and d < near and (b.kind in FOES or b is Boss) and not Game.cleared(world.level_id) and (d < 5.0 or _seen(b)):
			near = d
			best = b
	return best


func _fight(b: Beast, secs := 60.0) -> bool:
	_what = "fight " + b.id
	if b is Boss:
		secs = 420.0
	var t0 := clock
	var hp := hero.health
	var hurt := 0.0
	var id := b.id
	var kind := b.kind
	var seen := clock
	await wait(randf_range(0.2, 0.6))
	brain.rest()
	var told := clock
	while is_instance_valid(b) and b.state != Beast.DEAD and (_free() or b is Boss and hero.alive and world.busy) and clock - t0 < secs:
		if not _free():                                 # swallowed by the mire, back in a moment
			await get_tree().process_frame
			continue
		if b is Boss and clock - told > 15.0:
			told = clock
			note("        %.0f s: phase %d left %.2f, health %.0f, charges %d, shots %d, %.0f m, %s" % [clock - t0, b.phase + 1, b.left(), hero.health, _charges(), int(Game.s.shots), b.global_position.distance_to(hero.global_position), "awake" if b.awake else "asleep"])
		var at := b
		for o in world.beasts:                          # the nearest attacker first
			if is_instance_valid(o) and o != b and o.state in Beast.FIGHT and o.can_be_hit() and not o is Boss and o.global_position.distance_to(hero.global_position) < minf(5.0, b.global_position.distance_to(hero.global_position)):
				at = o
		brain.step(at, get_process_delta_time())
		if hero is HeroLeo or b.global_position.distance_to(hero.global_position) < 24.0 and _seen(b):
			seen = clock
		if not b is Boss and (clock - seen > 5.0 or b.global_position.distance_to(hero.global_position) > 32.0):
			break
		await get_tree().process_frame
		if hero.health < hp:
			hurt += hp - hero.health
		hp = hero.health
		if hero is HeroSelena and _charges() == 0 and not b is Boss and b.kind not in FOES:
			break
	brain.rest()
	var won := not is_instance_valid(b) or b.state == Beast.DEAD
	var f: Array = fights.get(kind, [0, 0, 0.0, 0.0])
	fights[kind] = [f[0] + int(won), f[1] + int(not won), f[2] + clock - t0, f[3] + hurt]
	if kind in ["bear", "leshy", "mire", "shooter", "darkness"] or not won or hurt > 40.0:
		note("     %s %s: %s in %.0f s, hurt %.0f, potions left %d, charges %d" % [_stamp(), kind, "won" if won else ("fell" if not hero.alive else "gave up"), clock - t0, hurt, Game.count("potion_heal"), _charges()])
	if not won and hero.alive:
		skip[id] = clock
	if won and hero.alive:
		await wait(0.8)
		await _gather()
	return won


func _charges() -> int:
	var n := 0
	for a in Game.AMMO:
		n += Game.count(a)
	return n


func _gather() -> void:
	var tries := 0
	while not world.drops.is_empty() and tries < 6 and _free():
		tries += 1
		_what = "gather"
		var best: Vector3 = Vector3.INF
		for d in world.drops:
			if d.pos.distance_to(hero.global_position) < 14.0 and d.pos.distance_to(hero.global_position) < best.distance_to(hero.global_position):
				best = d.pos
		if best == Vector3.INF or not await _walk(best, 0.6, tries < 4):
			return
		await wait(0.2)


## A wall of roots or of night between him and the place he wants to get to. True when he had to deal with it.
func _gate_before(to: Vector3) -> bool:
	for g in world.layout.get("gates", []):
		var p := LevelBuilder.v3(g.pos)
		if Game.door_open(g.name) or g.name.ends_with("_short") or not (hero.global_position.z < p.z and to.z > p.z):
			continue
		if g.needs == "shards":
			await _station("INT_station_shards")
			await wait(3.0)
			return true
		if hero is HeroSelena and Game.count("ammo_" + str(g.needs)) == 0:
			note("     %s no %s charge for %s, back home" % [_stamp(), g.needs, g.name])
			_chores = true
			await _fetch(str(g.needs))
			return true
		if not await _walk(p + Vector3(0, 0, -3.5), 1.2):
			return true
		if hero is HeroSelena:
			Game.s.ammo = "ammo_" + str(g.needs)
			bot.aim = true
			await until(func():
				aim_at(p, 0.1)
				return hero.aim_blend > 0.95, 3.0)
			await wait(0.6)
			bot.press("fire")
			await wait(0.5)
			bot.clear()
		else:
			await walk_to(p, 2.0 if g.needs == "pierce" else 1.6, 5.0, g.needs == "pierce")
			if g.needs == "pierce":
				bot.move = Vector2(0, 1)
				bot.sprint = true
			bot.press("fire" if g.needs == "pierce" else "heavy")
			await wait(0.25)
			bot.clear()
			await wait(1.4)
		await wait(2.6)
		note("     %s gate %s: %s" % [_stamp(), g.name, "open" if Game.door_open(g.name) else "still shut"])
		return true
	return false


## Home for a charge of this kind: plants or starlight, cauldron, anvil.
func _fetch(kind: String) -> void:
	var n := 0
	while Game.count("ammo_" + kind) == 0 and n < 12 and fails == 0:
		n += 1
		await _ready_to_act()
		if world.wild():
			await _travel("hall")
			continue
		if kind == "pierce":
			await _go_room("observatory")
			await _station("INT_station_telescope")
		elif Game.count("essence_fire") == 0:
			if Game.count("flower_fire") == 0:
				await _go_room("greenhouse")
				await _station("INT_station_fireflower")
			await _go_room("forge")
			await _station("INT_station_cauldron")
		await _go_room("forge")
		await _station("INT_station_anvil")
		if Game.count("ammo_" + kind) == 0:
			await wait(20.0)
	check("a %s charge can be had" % kind, Game.count("ammo_" + kind) > 0, _bag())


## To the nearest bowl, kindles it, holds the place until it burns.
func _beacon() -> void:
	_chores = true
	if not world.beacons.ready_now:
		await wait(0.3)
		return
	var i: int = world.beacons.active
	if i < 0:
		if hero is HeroSelena and _charges() < Game.recharge_cap() + 1 or hero.health < hero.max_health * 0.7:
			if _threat() == null:
				await wait(4.0)
				if hero.health < hero.max_health * 0.7 or _charges() < Game.recharge_cap():
					return
		var best := INF
		for k in world.beacons.list.size():
			var d: float = world.beacons.list[k].pos.distance_to(hero.global_position)
			if not Game.is_lit(world.level_id, world.beacons.list[k].name) and d < best:
				best = d
				i = k
		var o: Dictionary = world.beacons.list[i]
		if await _gate_before(o.pos):
			return
		if not await _walk(o.pos, 1.4):
			return
		if world.use.get("kind", "") != "beacon":
			await walk_to(o.pos, 1.3, 2.0)
			await wait(0.2)
		if world.use.get("kind", "") != "beacon":
			note("     %s no prompt at %s: %s, hero at %s" % [_stamp(), o.name, world.use.get("text", "-"), hero.global_position])
			await wait(0.5)
			return
		await wait(1.0)
		bot.press("interact")
		await wait(0.5)
	var t0 := clock
	var name0: String = world.beacons.list[i].name
	_what = "beacon " + name0
	while world.beacons and world.beacons.active >= 0 and _free() and clock - t0 < 300.0:
		var b := _threat()
		if b == null:
			for x in world.beacons.called:
				if is_instance_valid(x) and x.state != Beast.DEAD and clock - float(skip.get(x.id, -99.0)) > 6.0:
					b = x
		if b:
			await _fight(b)
		else:
			await wait(0.2)
	note("     %s %s: %s in %.0f s, health %.0f, charges %d" % [_stamp(), name0, "burns" if Game.is_lit(world.level_id, name0) else "went out", clock - t0, hero.health, _charges()])
	if _free():
		await _gather()


func _go_home() -> void:
	var from: String = world.level_id
	_chores = true
	var n := 0
	while world.wild() and hero.alive and n < 14 and fails == 0:
		n += 1
		await _ready_to_act()
		await _travel("hall")
	if hero.alive and not world.wild():
		await _at_home(from)


func _hunt_for(s: Dictionary) -> void:
	var kinds: Array = s.target.beast
	_what = "hunt %s" % [kinds]
	if world.wild():
		_chores = true
	if Game.cleared(world.level_id):                    # what the beasts have shed
		if world.drops.is_empty():
			await _travel("hall")
			return
		await _gather_far()
		return
	if hero is HeroSelena and (_charges() == 0 or _charges() < Game.recharge_cap() and not world.beasts.any(func(b): return is_instance_valid(b) and b.state in Beast.FIGHT)) or hero.health < hero.max_health * 0.6:       # charges come back in the moonlight
		if _threat() == null:
			await wait(3.0)
			return
	var is_boss: bool = kinds.any(func(k): return k in ["leshy", "mire", "shooter", "darkness", "bear"])
	if is_boss and world.wild() and await _letters():
		return
	if is_boss and hero is HeroSelena and Game.count("ammo_moon") < Game.recharge_cap():
		await wait(5.0)
		return
	var best: Beast = null
	for b: Beast in world.beasts:
		if is_instance_valid(b) and b.state != Beast.DEAD and b.kind in kinds and (not skip.has(b.id) or clock - float(skip[b.id]) > 90.0):
			if best == null or b.global_position.distance_to(hero.global_position) < best.global_position.distance_to(hero.global_position):
				best = b
	if best == null:                                    # nobody left: home and back, or he waits
		note("     %s nobody left in %s for %s" % [_stamp(), world.level_id, s.id])
		if Game.s.trip.size() > 0 and world.level_id == "outside":
			await _travel("hall")
		else:
			await wait(20.0)
		return
	if best is Boss and world.wild() and not best.awake and Game.count("potion_heal") < 2 and Game.count("tuft") > 1 and Game.count("fang") + Game.count("essence_moon") + Game.count("antler") + Game.count("dust") > 1 and clock - _last_home > 420.0:
		_last_home = clock                                # with a full bag and no potions nobody goes to a boss
		note("     %s home for potions before the %s" % [_stamp(), best.kind])
		await _go_home()
		return
	if await _gate_before(best.global_position):
		return
	var far := best.global_position.distance_to(hero.global_position)
	var reach := 3.0 if hero is HeroLeo else 12.0
	if best is Boss:
		reach = 0.0
	if far > reach + 1.0 and not (best is Boss and best.awake):
		if best is Boss:
			var z: Vector3 = world._arena()
			if not await _walk(z, maxf(1.0, float(best.zone.radius) - 3.0)) and _free() and not best.awake:
				skip[best.id] = clock
			if not is_instance_valid(best) or not best.awake:
				return
		else:                                           # goes nearer in short legs, the beast moves
			var way := _path(best.global_position, reach)
			var goal: Vector3 = way[mini(way.size() - 1, 24)] if not way.is_empty() else best.global_position
			if way.is_empty() or not await _walk(goal, 0.8):
				if _free() and is_instance_valid(best) and _threat() == null:
					skip[best.id] = clock
			if way.size() > 24 or not is_instance_valid(best) or not _free():
				return
	if is_instance_valid(best):
		await _fight(best, 45.0)


func _gather_far() -> void:
	var d: Dictionary = world.drops[0]
	for x in world.drops:
		if x.pos.distance_to(hero.global_position) < d.pos.distance_to(hero.global_position):
			d = x
	if not await _walk(d.pos, 0.6):
		world.drops.erase(d)
	await wait(0.2)


## The pages of this ring, before the great fight.
func _letters() -> bool:
	for x in world.layout.stations:
		if x.has("letter") and not Game.s.letters.has(x.letter) and not skip.has(x.name):
			if _gate_way(LevelBuilder.v3(x.stand)):
				continue
			if await _walk(LevelBuilder.v3(x.stand), 0.7):
				await _station(x.name)
			elif _free():
				skip[x.name] = clock
			return true
	return false


func _gate_way(to: Vector3) -> bool:
	for g in world.layout.get("gates", []):
		if not Game.door_open(g.name) and not g.name.ends_with("_short") and to.z > float(g.pos[2]):
			return true
	return false
