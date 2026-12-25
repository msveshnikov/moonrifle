extends "res://scripts/autotest.gd"
## --rings=<level>[:<part>+<part>] [--hero=leo]: a bot walks and fights through a new place, headless and fast.
## parts of a room: room (every lamp, station and door on foot). parts: walk (every path from end to end, without beasts), gates, beasts (one of each kind), boss, dawn. Without parts: all of them.
##   godot --headless --fixed-fps 60 --path . -- --rings=ring2:boss --hero=leo        see tools/ring_test.sh

const Brain := preload("res://scripts/ring_brain.gd")

var brain: RefCounted
var id := ""


func run() -> void:
	var t0 := Time.get_ticks_msec()
	id = str(Game.flags.rings).get_slice(":", 0)
	var parts := str(Game.flags.rings).get_slice(":", 1).split("+") if ":" in str(Game.flags.rings) else PackedStringArray(["gates", "walk", "wisps", "moves", "stars", "levels", "beasts", "beacons", "boss", "dawn", "border"] if Game.ring_of(id) > 0 else (["room", "boss", "dawn"] if id == "mother" else ["room"]))
	seed(int(Game.flags.get("seed", 5)))
	Game.settings.lang = "ru"
	Game.s = Game.test_state(id)
	await world.start(id, "MARK_spawn")
	_attach_bot()
	_person = Game.flags.has("human")                    # --human=0.5: the hands of a person (human_brain.gd), charges and potions as he has them there
	brain = (load("res://scripts/human_brain.gd") if _person else Brain).new()
	if _person:
		brain.skill = float(Game.flags.human)
	_think()
	for p in parts:
		await call("_" + p)
	check("no missing sounds", Sfx.missing.is_empty(), ", ".join(Sfx.missing.keys()))
	note("%d s, %d fails" % [(Time.get_ticks_msec() - t0) / 1000, fails])
	note("PASSED" if fails == 0 else "FAILED")
	get_tree().quit(0 if fails == 0 else 1)


var _person := false


func _think() -> void:
	if _person:
		brain.setup(hero, bot)
	else:
		brain.hero = hero
		brain.bot = bot


func _fill() -> void:
	if Game.flags.has("poor"):                    # --poor: what a first game has in the bag, moon charges only
		for a in Game.AMMO:
			Game.s.items[a] = 12 if a == "ammo_moon" else 0
		return
	if _person:
		Game.s.items.merge({"ammo_moon": 12, "ammo_fire": 4, "ammo_burst": 2, "ammo_pierce": 2 if Game.ammo_known("ammo_pierce") else 0}, true)
		return
	for a in Game.AMMO:
		Game.s.items[a] = int(Game.loot.ammo[a].max)


func _calm(on: bool) -> void:
	for b in world.beasts:
		if is_instance_valid(b):
			b.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_PAUSABLE
			b.visible = not on
			if on:
				b.remove_from_group("beasts")
			else:
				b.add_to_group("beasts")


# ------------------------------------------------------------------ from the title with --level=<id>, like a person does it
func _title() -> void:
	Game.flags.level = id
	for what in ["new_game", "continue_game"]:
		world.show_title()
		await wait(0.4)
		check("the title is there", world.menus.is_open() and not world.playing)
		await world.call(what)
		await wait(0.6)
		check("%s leads to %s" % [what, id], world.level_id == id and world.playing and not world.busy and world.hero.is_on_floor(), [world.level_id, world.hero.global_position, world.playing, world.busy])
		check("in a file of its own", "test_level" in Game.slot, Game.slot)
	Game.flags.erase("level")
	_attach_bot()
	brain.hero = hero
	brain.bot = bot


# ------------------------------------------------------------------ games saved by 0.2 and 0.3 (tools/saves)
func _saves() -> void:
	for f in ["save_0.2_half", "save_0.2_ring1_done", "save_0.3_half", "save_0.3_ring1_done"]:
		world.show_title()                              # it also forgets the file of the last game
		await wait(0.3)
		Game.slot = "user://old_save.json"
		var out := FileAccess.open(Game.slot, FileAccess.WRITE)
		out.store_string(FileAccess.get_file_as_string("%s/%s.json" % [Game.flags.get("saves", "res://tools/saves"), f]))      # --saves=<folder>: the packed game has none
		out.close()
		await world.continue_game()
		_attach_bot()
		var done: bool = "done" in f
		check(f + " goes on in the hall", world.level_id == "hall" and Game.s.ring1 == done and int(Game.s.kills) > 5 and Game.s.has("cleared") and Game.s.has("letters"), world.level_id)
		Quests.update()
		var q: Dictionary = Quests.step()
		check("and has a task", not q.is_empty() and str(q.get("title", "")) != "", q.get("id", "-"))
		check("the new doors are sealed", ["observatory", "armory"].all(func(x): return not Game.door_open("INT_door_" + x)))
		Game.write_save(Game.slot)
		check("it is saved again", Game.load_save(Game.slot) and Game.s.ring1 == done)
		await world.go("outside", "MARK_spawn")
		_attach_bot()
		check("the forest stands", world.level_id == "outside" and world.preset == ("dawn" if done else "night") and world.beasts.size() > 10, "%s, %d beasts" % [world.preset, world.beasts.size()])
		if done:
			check("what was lost lies there", world.cache_node != null)
			await world.go("ring2", "MARK_spawn")
			_attach_bot()
			check("and the next ring is open", world.level_id == "ring2" and hero != null)


# ------------------------------------------------------------------ the castle: every new door, sealed first, then in and out again
func _castle() -> void:
	for x in ["observatory", "armory", "potions"]:
		Game.s.doors.erase("INT_door_" + x)
	Game.s.items = {"ammo_moon": 6, "essence_moon": 1}
	for way in [["hall", "observatory"], ["hall", "armory"], ["forge", "potions"], ["hall", "gallery"], ["gallery", "mother"]]:
		if world.level_id != way[0]:
			await world.go(way[0], "MARK_spawn")
		_attach_bot()
		var d: Dictionary = world.layout.doors.filter(func(o): return o.target == way[1])[0]
		hero.teleport(LevelBuilder.v3(d.use) + Vector3.UP * 0.1, float(d.yaw) + 180.0)
		await wait(0.5)
		check("at the door of " + way[1], world.use.get("kind", "") == "door" and world.use.data.name == d.name, world.use.get("text", hero.global_position))
		if d.has("cost"):
			check("sealed, too dear", not world.use.get("ok", true) and world.use.has("cost"))
			bot.press("interact")
			await wait(0.4)
			check("stays shut", not Game.door_open(d.name) and world.level_id == way[0])
			for k in d.cost:
				Game.s.items["fang" if k == "trophy_any" else k] = int(d.cost[k])
			await wait(0.3)
			bot.press("interact")
			check("the seal breaks", await until(func(): return Game.door_open(d.name) and not world.busy, 6.0))
			check("and it was paid", Game.count("essence_moon") == 0, Game.count("essence_moon"))
			await wait(0.4)
		if d.has("needs"):
			check("open by the story", world.use.get("ok", false), world.use.get("text", "-"))
		bot.press("interact")
		check("inside " + way[1], await until(func(): return world.level_id == way[1] and not world.busy, 12.0), world.level_id)
		await wait(0.6)
		check("on the floor", hero.is_on_floor(), hero.global_position)
		if way[1] == "gallery":
			continue
		bot.press("interact")                        # the door is right behind her
		var back: Dictionary = world.layout.doors.filter(func(o): return o.target == way[0])[0]
		if world.level_id == way[1] and world.use.get("kind", "") != "door":
			hero.teleport(LevelBuilder.v3(back.use) + Vector3.UP * 0.1, 0)
			await wait(0.4)
			bot.press("interact")
		check("and out again", await until(func(): return world.level_id == way[0] and not world.busy, 12.0), world.level_id)
		await wait(0.4)


# ------------------------------------------------------------------ a room of the castle
## The way over the floor, found with the body of the hero on a grid of 25 cm. Empty when there is none.
func _route(to: Vector3, near: float) -> Array:
	var r: Dictionary = world.layout.rect
	var x0 := float(r.x[0])
	var z0 := float(r.z[0])
	var nx := int((float(r.x[1]) - x0) * 4.0) + 1
	var nz := int((float(r.z[1]) - z0) * 4.0) + 1
	var space := hero.get_world_3d().direct_space_state
	var c := CapsuleShape3D.new()
	c.radius = 0.36
	c.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = c
	q.collision_mask = Hero.LAYER_WORLD
	q.exclude = [hero.get_rid()]
	var floor_at := {}
	var at := func(i: Vector2i, y: float) -> float:             # height of the ground there, or INF
		if not floor_at.has(i):
			var p := Vector3(x0 + i.x * 0.25, y + 1.0, z0 + i.y * 0.25)
			var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 1.5, Hero.LAYER_WORLD, [hero.get_rid()]))
			floor_at[i] = INF
			if g:
				q.transform.origin = g.position + Vector3.UP * 0.92
				if space.intersect_shape(q, 1).is_empty():
					floor_at[i] = g.position.y
		return floor_at[i]
	var start := Vector2i(roundi((hero.global_position.x - x0) * 4.0), roundi((hero.global_position.z - z0) * 4.0))
	floor_at[start] = hero.global_position.y
	var came := {start: start}
	var open := [start]
	while not open.is_empty():
		var i: Vector2i = open.pop_front()
		var p := Vector3(x0 + i.x * 0.25, 0, z0 + i.y * 0.25)
		if Vector2(p.x - to.x, p.z - to.z).length() < near:
			var way := [p]
			while came[i] != i:
				i = came[i]
				way.push_front(Vector3(x0 + i.x * 0.25, 0, z0 + i.y * 0.25))
			return way
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var j: Vector2i = i + s
			if came.has(j) or j.x < 0 or j.y < 0 or j.x >= nx or j.y >= nz or not is_finite(at.call(j, floor_at[i])) or floor_at[j] - floor_at[i] > (0.26 if s.y else 0.135) or floor_at[i] - floor_at[j] > 0.3:
				continue
			came[j] = i
			open.append(j)
	return []


func _go_to(to: Vector3, near: float) -> bool:
	var way := _route(to, near)
	if way.is_empty():
		note("     no way from %s to %s" % [hero.global_position, to])
		return false
	for i in range(0, way.size(), 2):
		if not await walk_to(Vector3(way[i].x, hero.global_position.y, way[i].z), 0.3, 3.0):
			note("     stuck at %s on the way to %s" % [hero.global_position, way[i]])
			return false
	return await walk_to(Vector3(way[-1].x, hero.global_position.y, way[-1].z), 0.2, 3.0)


## On foot to every lamp, station and door of the room, and uses them.
func _room() -> void:
	_calm(true)
	hero.invulnerable = 9999.0
	hero.teleport(LevelBuilder.v3((world.level.find_child("MARK_spawn", true, false) as Node3D).get_meta("data").pos) + Vector3.UP * 0.05, 0)
	await wait(0.4)
	Game.s.lit.erase(id)
	for l in world.layout.lights:
		var ok := await _go_to(LevelBuilder.v3(l.pos), 1.25)
		check("on foot to " + l.name, ok and world.use.get("kind", "") == "light" and world.use.data.name == l.name, world.use.get("text", hero.global_position))
		if ok:
			bot.press("interact")
			await wait(0.6)
			check("it burns", Game.is_lit(id, l.name))
	if not world.layout.lights.is_empty():
		check("the room is lit", world.preset == "lit_room", world.preset)
	for s in world.layout.stations:
		var ok := await _go_to(LevelBuilder.v3(s.stand), 0.5)
		await wait(0.3)
		check("on foot to " + s.name, ok and world.use.get("kind", "") == "station" and world.use.data.name == s.name, world.use.get("text", hero.global_position))
		if not world.use.get("ok", false):
			note("     closed: " + str(world.use.get("text", "-")))
			continue
		bot.press("interact")
		await wait(0.5)
		check("it opens", world.menus.is_open())
		if s.name == "INT_station_telescope":
			var tube: Telescope = world.menus.stack.back()
			var far := tube.spots.filter(func(x): return x.state == "far").size()
			check("four rings and the moon in the lens", tube.spots.size() == 5 and tube.spots.filter(func(x): return x.state == "night").size() == (0 if Game.cleared("ring4") else 1) and far <= 3, tube.spots.map(func(x): return x.id + " " + x.state))
			for i in 5:
				tube.aim(i)
				check("it turns to " + tube.spots[i].id, await until(func(): return tube.here == i, 6.0), [tube.yaw, tube.pitch])
			tube._push(Vector2(-9.0, 12.0))
			check("the hand takes it away", tube.to == -1)
			check("the castle is not drawn meanwhile", not world.level.visible)
			check("the first look gives charges", Game.s.stations.has(s.name) and Game.ammo_known("ammo_pierce"))
			var n := Game.count("essence_pierce")
			world.take_starlight(s)
			check("starlight once", Game.count("essence_pierce") > n and world.harvest_left(s.name) > 100.0, Game.count("essence_pierce"))
		for u in Game.loot.upgrades:
			if "INT_station_" + str(u.station) == s.name:
				for k in u.levels[0].cost:
					Game.s.items[k] = 20
				var h0 := hero.max_health
				check("sells " + u.id, world.spend_upgrade(u) and int(Game.s.upgrades[u.id]) == 1)
				if u.levels[0].effect.has("health_max"):
					check("more health", hero.max_health > h0, hero.max_health)
		world.menus.close_all()
		await wait(0.2)
		check("the room is there again", world.level.visible)
	if world.dummies:
		var x: Node3D = world.dummies.list[1]
		await _go_to(x.global_position, 1.35 if hero is HeroLeo else 4.0)
		var n: int = world.dummies.hits
		var d := x.global_position - hero.global_position
		if hero is HeroLeo:
			hero.model.rotation.y = atan2(d.x, d.z)
			hero.cam_yaw = atan2(d.x, d.z) + PI
			bot.press("fire")
		else:
			bot.aim = true
			for i in 60:
				brain._look(x.global_position + Vector3.UP * 1.2)
				await get_tree().process_frame
			bot.press("fire")
		await wait(0.9)
		bot.clear()
		check("a dummy shakes", world.dummies.hits > n, world.dummies.hits)
	for d in world.layout.doors:
		var ok := await _go_to(LevelBuilder.v3(d.use), 0.5)
		await wait(0.3)
		check("on foot to " + d.name, ok and world.use.get("kind", "") == "door" and world.use.data.name == d.name, world.use.get("text", hero.global_position))
	hero.invulnerable = 0.0
	hero.teleport(LevelBuilder.v3((world.level.find_child("MARK_spawn", true, false) as Node3D).get_meta("data").pos) + Vector3.UP * 0.05, 0)
	_calm(false)


# ------------------------------------------------------------------ the ways
func _walk() -> void:
	_calm(true)
	for g in world.layout.get("gates", []):
		if not Game.door_open(g.name):
			Game.s.doors[g.name] = true
			world._gate_gone(g, true)
	hero.invulnerable = 9999.0
	if world.wisps:                                        # they would draw the bot off the planks: see _wisps()
		for o in world.wisps.list:
			world.wisps.put_out(o)
	await wait(0.5)
	var lines := [["path", world.layout.path]]
	for i in world.layout.get("branches", []).size():
		lines.append(["branch %d" % i, world.layout.branches[i]])
	var z0 := float(world.layout.play.z[0])
	for l in lines:
		l[1] = l[1].filter(func(p): return float(p[2]) > z0)
		for back in [false, true]:
			var way: Array = l[1].duplicate()
			if back:
				way.reverse()
			hero.teleport(LevelBuilder.v3(way[0]) + Vector3.UP * 0.4, 0)
			await wait(0.3)
			var bad := []
			var long := 0.0
			for i in range(1, way.size()):
				var p := LevelBuilder.v3(way[i])
				long += p.distance_to(LevelBuilder.v3(way[i - 1]))
				if not await walk_to(p, 0.9, p.distance_to(LevelBuilder.v3(way[i - 1])) / 3.0 + 1.2):
					bad.append("%s stuck at %s" % [p.round(), hero.global_position.snapped(Vector3.ONE * 0.1)])
					hero.teleport(p + Vector3.UP * 0.4, 0)
					await wait(0.2)
			check("%s %s, %d m" % [l[0], "back" if back else "there", long], bad.is_empty(), "; ".join(bad))
	for s in world.layout.stations + world.layout.doors:
		var d := LevelBuilder.v3(s.get("stand", s.get("use")))
		hero.teleport(d + Vector3.UP * 0.3, 0)
		await wait(0.35)
		check("reach " + s.name, not world.use.is_empty() and world.use.data.name == s.name and hero.global_position.distance_to(d) < 1.2, "%s %s" % [world.use.get("data", {}).get("name", "-"), hero.global_position - d])
	hero.invulnerable = 0.0
	_calm(false)


func _gates() -> void:
	_calm(true)
	for g in world.layout.get("gates", []):
		var p := LevelBuilder.v3(g.pos)
		check("gate %s is shut" % g.name, not Game.door_open(g.name))
		world.strike_gates(p, "moon")
		check("moon light does not open it", not Game.door_open(g.name))
		var from := p + Vector3(0, 0, -6.0)
		var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 6.0, from + Vector3.DOWN * 6.0, Hero.LAYER_WORLD)
		var h: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(q)
		hero.teleport((h.position if h else from) + Vector3.UP * 0.2, 0)
		await wait(0.4)
		if g.needs == "shards":                            # not a blow: the altar beside the gate
			var d: Dictionary = world.layout.stations.filter(func(o): return o.name == "INT_station_shards")[0]
			hero.teleport(LevelBuilder.v3(d.stand) + Vector3.UP * 0.2, 0)
			await wait(0.4)
			check("the altar asks for the shards", world.use.get("data", {}).get("name", "") == d.name, world.use.get("data", {}).get("name", "-"))
			bot.press("interact")
			await wait(0.4)
		elif hero is HeroSelena:
			Game.s.ammo = "ammo_" + str(g.needs)
			bot.aim = true
			await until(func():
				aim_at(p, 0.5)
				return hero.aim_blend > 0.95, 3.0)
			await wait(0.3)
			bot.press("fire")
			await wait(0.4)
			bot.aim = false
		else:
			await walk_to(p, 2.0 if g.needs == "pierce" else 1.6, 5.0, g.needs == "pierce")
			if g.needs == "pierce":                    # the lunge comes out of a sprint
				bot.move = Vector2(0, 1)
				bot.sprint = true
			bot.press("fire" if g.needs == "pierce" else "heavy")
			await wait(0.25)
			bot.move = Vector2.ZERO
			bot.sprint = false
			await wait(1.6)
		if not check("%s opens %s" % [Game.hero_id, g.name], Game.door_open(g.name)):
			world.strike_gates(p, g.needs)
		await wait(2.6)
		check("the way is free", world.level.find_child(g.instances[0], true, false) == null)
	_calm(false)


## The lights of the swamp: they draw a hero who stands there, the torch and a shot put them out, the deep gives the hero back.
func _wisps() -> void:
	if not world.wisps:
		return
	_calm(true)
	world.wisps.free()                                     # the walk has put them out
	world.wisps = WispField.make(world, world.layout.wisps)
	world.level.add_child(world.wisps)
	hero.buffs.clear()
	var free := []
	for o in world.wisps.list:
		if o.out:
			continue
		var p: Vector3 = o.from
		var ray: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 4.0, Hero.LAYER_WORLD))
		if ray and ray.position.y > -0.9:
			free.append([o, ray.position])
	var o: Dictionary = free[0][0]
	var d0 := Vector3.ZERO
	var most := 0.0
	var drawn := 0
	for f in free:                                         # a rail or a root holds the hero at some of them
		o = f[0]
		d0 = Beast._flat(o.to - o.from).normalized()
		hero.teleport(f[1] - d0 * 3.0 + Vector3.UP * 0.6, 0)
		await wait(0.3)
		var a := hero.global_position
		await wait(3.0)
		var moved := Beast._flat(hero.global_position - a).dot(d0)
		most = maxf(most, moved)
		drawn += int(moved > 1.0 and o.k > 0.2)
	check("wisps draw the hero after them", drawn * 2 >= free.size(), "%d of %d, up to %.1f m in 3 s" % [drawn, free.size(), most])
	hero.buffs["potion_torch"] = 30.0
	hero.teleport(o.wisp.home - d0 * 3.0 + Vector3.UP * 0.4, 0)
	await wait(0.4)
	check("the torch puts it out", o.out)
	hero.buffs.erase("potion_torch")
	var s: Dictionary = free[-1][0]
	world.wisps.shot(s.wisp.global_position + Vector3(4, 0, 0), s.wisp.global_position - Vector3(4, 0, 0))
	check("a shot puts one out", s.out)
	# the deep: where the last wisp leads
	var firm := LevelBuilder.v3(world.layout.path[-1])
	hero.teleport(LevelBuilder.v3(world.layout.path[1]) + Vector3.UP * 0.3, 0)
	await wait(0.8)
	firm = hero.firm
	var deep := Vector3.INF
	for w in world.layout.wisps:
		var q := LevelBuilder.v3(w.to)
		var hit: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 6.0, Hero.LAYER_WORLD))
		if hit and hit.position.y < float(world.layout.mire.deep) - 0.1:
			deep = hit.position
			break
	check("a wisp leads over the deep mire", deep != Vector3.INF)
	if deep != Vector3.INF:
		hero.invulnerable = 0.0
		hero.health = 100.0
		hero.teleport(deep + Vector3.UP * 0.1, 0)
		await wait(3.2)
		check("the mire gives the hero back, a little poorer", hero.global_position.distance_to(firm) < 1.5 and hero.health < 100.0 and hero.health > 60.0 and not hero.frozen, "%s, health %d" % [hero.global_position, hero.health])
	_calm(false)


# ------------------------------------------------------------------ the beasts
func fight(b: Beast, secs: float) -> Dictionary:
	var st := {"t": 0.0, "hurt": 0.0, "falls": 0, "bites": b.bites}
	var h0 := hero.health
	brain.shots = 0
	var ph := {"n": -1, "t": 0.0, "weak": 0, "body": 0, "shell": 0, "low": 9.0, "log": []}
	var count := func(o: Beast, h: Dictionary): if o == b: ph["weak" if h.weak else ("shell" if b is Boss and not b.plates.is_empty() else "body")] += 1
	if hero is HeroLeo:
		hero.struck.connect(count)
	while is_instance_valid(b) and b.state != Beast.DEAD and st.t < secs:
		var at: Beast = b
		if b is Boss:                                  # those it has called come first when they are near
			for o in world.beasts:
				if is_instance_valid(o) and o != b and o.zone.has("nid") and o.can_be_hit() and o.global_position.distance_to(hero.global_position) < 6.0:
					at = o
		if b is Boss:                                  # what each phase takes: seconds, cuts, how low the open star comes
			if b.phase != ph.n:
				ph.log.append("%d: %.0f s, weak %d body %d crust %d, star at %.1f m" % [ph.n + 1, st.t - ph.t, ph.weak, ph.body, ph.shell, ph.low])
				ph.merge({"n": b.phase, "t": st.t, "weak": 0, "body": 0, "shell": 0, "low": 9.0}, true)
			if b.weak_visible(hero.global_position):
				ph.low = minf(ph.low, b.look.weak_position().y - b.global_position.y)
		brain.step(at, get_process_delta_time())
		await get_tree().process_frame
		st.t += get_process_delta_time() / maxf(Engine.time_scale, 0.01) if hero.aiming else get_process_delta_time()
		if hero.health < h0:
			st.hurt += h0 - hero.health
		h0 = hero.health
		if not hero.alive:
			st.falls += 1
			break
		if Game.count("ammo_moon") == 0 and Game.count("ammo_fire") == 0 and not _person:
			_fill()
			note("     out of charges, filled again")
	bot.clear()
	if hero is HeroLeo:
		hero.struck.disconnect(count)
	if ph.n >= 0:
		ph.log.append("%d: %.0f s, weak %d body %d crust %d, star at %.1f m" % [ph.n + 1, st.t - ph.t, ph.weak, ph.body, ph.shell, ph.low])
		note("     phases  " + " | ".join(ph.log.slice(1)))
	st["won"] = not is_instance_valid(b) or b.state == Beast.DEAD
	return st


## Stands before one beast of each kind and lets it fight: every one must come, attack and use what it has.
func _moves() -> void:
	var seen := {}
	for z in world.pop.data.zones:
		if seen.has(z.who) or z.get("boss", false) or z.who in ["hare", "squirrel", "hedgehog"]:
			continue
		seen[z.who] = true
		var b := _alone_with(z)
		if not b:
			continue
		var st := {"states": {}, "casts": {}, "hurt": 0.0, "hidden": 0.0, "high": 0.0, "far": 0.0}
		var f := func(_b: Beast, d: Dictionary): st.casts[int(d.a)] = st.casts.get(int(d.a), 0) + 1
		b.casted.connect(f)
		var t := 0.0
		var y0 := hero.global_position.y
		while t < 32.0 and is_instance_valid(b):
			hero.health = 100.0
			hero.invulnerable = minf(hero.invulnerable, 0.6)
			var h0 := hero.health
			await get_tree().process_frame
			t += get_process_delta_time()
			st.hurt += h0 - hero.health
			st.states[b.state] = true
			st.hidden += get_process_delta_time() if b.get("hidden") else 0.0
			st.unfair = st.get("unfair", false) or (b.get("hidden") == true and b.state == Beast.ATTACK)
			st.high = maxf(st.high, b.global_position.y - y0)
			st.far = maxf(st.far, b.global_position.distance_to(b.home))
		var k: Array = st.states.keys()
		k.sort()
		check("%s fights" % z.who, b.bites > 0 or st.casts.size() > 0 or st.states.has(Beast.CHARGE), "%d bites, hurt %d, casts %s, states %s, hidden %.0f s, up to %.1f m high, %.0f m from home" % [b.bites, st.hurt, st.casts, k, st.hidden, st.high, st.far])
		check("%s strikes only where it can be seen" % z.who, not st.unfair) if st.unfair else null
		if is_instance_valid(b):
			b.casted.disconnect(f)
	_calm(false)


func _alone_with(z: Dictionary) -> Beast:
	_calm(true)
	if world.wisps:                                        # they would draw him across the planks, where no beast can follow
		for o in world.wisps.list:
			if not o.out:
				world.wisps.put_out(o)
	var b := beast(z.name)
	if not b:
		check("a beast of " + z.name, false)
		return null
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	b.visible = true
	b.add_to_group("beasts")
	hero.revive()
	_fill()
	var p := _open_ground(b)
	hero.teleport(p + Vector3.UP * 0.2, rad_to_deg(atan2(b.home.x - p.x, b.home.z - p.z)))
	return b


## Ground 6 m from the home of a beast (nearer if need be), towards the entrance if possible: as high as the beast stands, nothing solid between.
## On the wrong side of a rock both only strike the stone.
func _open_ground(b: Beast) -> Vector3:
	var space := hero.get_world_3d().direct_space_state
	var to := Beast._flat(Vector3.ZERO - b.home).normalized()
	var ball := SphereShape3D.new()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = Hero.LAYER_WORLD
	for k in 6:                                        # strict first, then looser: small ones live between roots
		var far: float = [6.0, 5.0, 4.0][k % 3]
		var loose := k > 2
		for i in 16:
			var p := b.home + to.rotated(Vector3.UP, ceilf(i * 0.5) * (1.0 if i % 2 else -1.0) * TAU / 16.0) * far
			var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 6.0, Hero.LAYER_WORLD))
			if g.is_empty() or absf(g.position.y - b.home.y) > (1.6 if loose else 0.45) or g.normal.y < (0.7 if loose else 0.85):
				continue
			if hero.mire.has("slow") and g.position.y < float(hero.mire.slow):      # firm ground: the deep would carry the hero away
				continue
			ball.radius = 0.25 if loose else 0.6       # the body of the beast must fit through, a root in the way stuns a boar
			q.transform.origin = g.position + Vector3.UP * 0.95
			q.motion = b.home - g.position
			if space.cast_motion(q)[0] > 0.99:
				return g.position
	check("open ground near the %s" % b.kind, false, b.home)
	return b.home + to * 6.0


func _beasts() -> void:
	var seen := {}
	for z in world.pop.data.zones:
		if seen.has(z.who) or z.get("boss", false):
			continue
		seen[z.who] = true
		var b := _alone_with(z)
		if not b:
			continue
		var st := await fight(b, 70.0)
		check("%s beats the %s" % [Game.hero_id, z.who], st.won, "%.1f s, hurt %d, %d attacks%s" % [st.t, st.hurt, b.bites if is_instance_valid(b) else -1, ", state %d hidden %s at %s" % [b.state, b.get("hidden"), b.global_position] if not st.won else ""])
	hero.revive()
	_calm(false)


## Stands still at the last beacon while beasts attack, and counts how long their stars look at the hero: this is what one has to aim at.
func _stars() -> void:
	if not world.beacons:
		return
	_calm(true)
	var o: Dictionary = world.beacons.list[-1]
	for who in ["wolf", "lynx", "stag", "owl", "fox"]:
		hero.revive()
		hero.teleport(o.pos + Vector3(0, 0.3, 3.0), 0.0)
		await wait(0.3)
		var b: Beast = world.send_beast(who, hero.global_position + Vector3(4, 0.4, 7))
		var t := 0.0
		var seen := 0.0
		var back := 0.0
		var dark := 0.0
		var worst := 0.0
		var by := {}
		while t < 40.0 and is_instance_valid(b):
			hero.health = 100.0
			hero.invulnerable = minf(hero.invulnerable, 0.6)
			await get_tree().process_frame
			var dt := get_process_delta_time()
			var eye := hero.global_position + Vector3.UP * 1.6
			t += dt
			by[b.state] = by.get(b.state, [0.0, 0.0])
			by[b.state][0] += dt
			if b.weak_facing().dot((eye - b.look.weak_position()).normalized()) > 0.1:
				seen += dt
				by[b.state][1] += dt
				dark = 0.0
			else:
				dark += dt
				worst = maxf(worst, dark)
			if b.global_basis.z.dot(Beast._flat(eye - b.global_position).normalized()) < -0.2:
				back += dt
		var l := []
		for k in by:
			l.append("%d: %.0f s %d%%" % [k, by[k][0], 100 * by[k][1] / by[k][0]])
		check("the star of the %s shows itself" % who, seen / t > 0.6 and worst < 3.0, "%d%% of the time, turns its back %d%%, longest wait %.1f s, %d bites | %s" % [100 * seen / t, 100 * back / t, worst, b.bites, ", ".join(l)])
		world.beasts.erase(b)
		b.queue_free()
		await wait(0.2)
	hero.revive()
	_calm(false)


## Every place the hero can walk, jump or fall to, from the entrance on: nowhere may there be a way out of the world. All ways and gates are open.
func _border() -> void:
	if id == "outside" and not Game.s.ring1:           # the way to the next ring is open
		Game.s.ring1 = true
		await world.start(id, "MARK_spawn")
		_attach_bot()
	_calm(true)
	var space := hero.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = Hero.LAYER_WORLD
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, Hero.LAYER_WORLD)
	const C := 0.5
	var start: Vector3 = hero.global_position
	var seen := {Vector2i(roundi(start.x / C), roundi(start.z / C)): start.y}
	var open := [seen.keys()[0]]
	var firm := {open[0]: true}
	var holes := {}
	var n := 0
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		var y: float = seen[c]
		var from := Vector3(c.x * C, y, c.y * C)
		n += 1
		if n % 4000 == 0:
			await get_tree().process_frame
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var to := from + Vector3(d.x, 0, d.y) * C
			for up: float in ([0.95, 0.4] if firm.has(c) else [0.15]):       # jumps from firm ground, slides down from a steep place
				q.transform.origin = from + Vector3.UP * (up + 0.66)
				q.motion = to - from
				if space.cast_motion(q)[0] < 0.99:
					continue
				q.transform.origin = to + Vector3.UP * (up + 0.66)         # a cast does not see what it starts in
				q.motion = Vector3.ZERO
				if not space.intersect_shape(q, 1).is_empty():
					continue
				ray.from = to + Vector3.UP * (up + 0.3)
				ray.to = to + Vector3.DOWN * 40.0
				var g := space.intersect_ray(ray)
				for o: Vector3 in [Vector3(0.07, 0, 0.03), Vector3(-0.05, 0, 0.08), Vector3(0.02, 0, -0.09)]:      # a ray can slip through the seam of two triangles
					if g.is_empty():
						ray.from += o
						ray.to += o
						g = space.intersect_ray(ray)
				var k := c + d
				if g.is_empty() or g.position.y < float(world.layout.kill_y):
					ray.from = to + Vector3(0.03, 40.0, 0.05)              # under a steep bank: the ground is above, the body of the hero could not get here
					var over := space.intersect_ray(ray)
					if over.is_empty() or over.position.y < y:
						holes[k] = y
					break
				if g.position.y > float(seen.get(k, -99.0)) + 0.3 or (g.normal.y > 0.64 and not firm.has(k) and seen.has(k) and g.position.y > float(seen[k]) - 0.3):
					seen[k] = maxf(g.position.y, float(seen.get(k, -99.0)))
					if g.normal.y > 0.64:
						firm[k] = true
					open.append(k)
				break
	var spots := []                                  # one line for every hole, not for every cell
	for k: Vector2i in holes:
		var p := Vector3(k.x * C, holes[k], k.y * C)
		if not spots.any(func(o): return Beast._flat(o - p).length() < 6.0):
			spots.append(p)
	var x := seen.keys().map(func(k): return k.x * C)
	var z := seen.keys().map(func(k): return k.y * C)
	if world.layout.has("water_y"):                    # the moat counts as a hole too
		var wet := []
		for k: Vector2i in seen:
			if seen[k] < float(world.layout.water_y) + 0.6 and not wet.any(func(o): return (Vector2(o - k)).length() < 12.0):
				wet.append(k)
		check("nobody falls into the moat", wet.is_empty(), wet.map(func(k): return "%.0f %.1f %.0f" % [k.x * C, seen[k], k.y * C]))
	check("nobody falls out of %s" % id, holes.is_empty(), "%d places, x %.0f..%.0f z %.0f..%.0f, holes at %s" % [seen.size(), x.min(), x.max(), z.min(), z.max(), spots.slice(0, 24).map(func(p): return "%.0f %.1f %.0f" % [p.x, p.y, p.z])])
	_calm(false)
	hero.teleport(start, 0.0)                         # and if it happens all the same, he comes back to where he stood
	await wait(3.0)
	hero.global_position.y = float(world.layout.kill_y) - 2.0
	await wait(0.2)
	check("who fell comes back", await until(func(): return not world.busy and hero.global_position.distance_to(start) < 2.0, 4.0), hero.global_position)
	for d in world.layout.doors:
		if d.kind == "way" and Game.way_open(d.get("needs", "")):
			var out := -Vector3(sin(deg_to_rad(d.yaw)), 0, cos(deg_to_rad(d.yaw)))
			hero.teleport(LevelBuilder.v3(d.pos) + Vector3.UP * 0.3 + out * 0.4, float(d.yaw) + 180.0)
			var on := await until(func(): return world.level_id == d.target and not world.busy, 25.0)
			check("walks through the way to %s" % d.target, on, world.level_id)
			return


# ------------------------------------------------------------------ easy, normal, hard
## The same bite, the same body hit, the same wave on the three levels; and what a pair of two levels gets.
func _levels() -> void:
	_calm(true)
	var had: Variant = Game.flags.get("difficulty")
	Game.flags.erase("difficulty")
	var got := []
	for i in 3:
		Game.settings.difficulty = i
		hero.revive()
		hero.invulnerable = 0.0
		var hp := hero.health
		hero.hurt(20.0, hero.global_position + Vector3.FORWARD)
		var b: Beast = world.send_beast("wolf", hero.global_position + Vector3(0, 0, 8))
		var was := b.hp
		b.damage(10.0, hero.global_position)
		got.append({"bite": hp - hero.health, "body": was - b.hp, "left": 0})
		world.beasts.erase(b)
		b.queue_free()
		if world.beacons:
			var o: Dictionary = world.beacons.list[0]
			world.beacons.wave = o.waves.size()
			world.beacons._send(o)
			got[i].left = world.beacons.called.size()
			for x in world.beacons.called:
				world.beasts.erase(x)
				x.queue_free()
			world.beacons.called.clear()
			world.beacons.wave = 0
		await wait(0.2)
	check("easy bites softer, hard bites harder", is_equal_approx(got[1].bite, 20.0) and got[0].bite < 11.0 and got[2].bite > 25.0, got)
	check("easy beasts fall sooner", is_equal_approx(got[1].body, 10.0) and got[0].body > 15.0 and got[2].body < 9.0, got)
	if world.beacons:
		check("fewer beasts at a beacon on easy, more on hard", got[0].left <= got[1].left and got[2].left == got[1].left + 1, got)
	Game.settings.difficulty = 2
	Game.paired = true
	Game.mate_level = 0
	check("a pair fights the easier beasts, the wounds are one's own", is_equal_approx(Game.shared("tough"), 0.6) and Game.mine("damage") > 1.0)
	Game.mate_level = -1
	check("until the partner has said his level, the own one counts", Game.shared("tough") > 1.0)
	Game.paired = false
	Game.settings.difficulty = 1
	if had != null:
		Game.flags["difficulty"] = had
	hero.revive()
	_calm(false)


# ------------------------------------------------------------------ the old beacons
## Every one is kindled and held; before that one goes out because the hero runs away.
func _beacons() -> void:
	if not world.beacons:
		return
	_calm(true)
	await until(func(): return world.beacons.ready_now, 5.0)
	if world.wisps:
		for o in world.wisps.list:
			if not o.out:
				world.wisps.put_out(o)
	var first := true
	for o in world.beacons.list:
		hero.revive()
		_fill()
		Game.s.items["potion_heal"] = 3
		for at: Vector3 in [Vector3(0, 0.3, -1.6), Vector3(-1.5, 0.3, 0), Vector3(1.5, 0.3, 0), Vector3(0, 0.3, 1.6)]:      # a letter may lie on one side of it
			hero.teleport(o.pos + at, 0)
			await wait(0.5)
			if world.use.get("kind", "") == "beacon":
				break
		check("at " + o.name, world.use.get("kind", "") == "beacon" and world.use.data.name == o.name, world.use.get("text", hero.global_position))
		var kills := Game.kills_in(id)
		bot.press("interact")
		await wait(0.3)
		check("it catches", world.beacons.active >= 0 and world.beacons.wave == 1)
		if first:
			first = false
			await until(func(): return not world.beacons.called.is_empty(), 4.0)
			hero.invulnerable = 30.0
			var far := LevelBuilder.v3(world.layout.path[1])
			for q in world.layout.path.slice(2, -3):
				if LevelBuilder.v3(q).distance_to(o.pos) > far.distance_to(o.pos):
					far = LevelBuilder.v3(q)
			hero.teleport(far + Vector3.UP * 0.4, 0)
			check("it goes out when nobody is near", await until(func(): return world.beacons.active < 0, 12.0) and not Game.is_lit(id, o.name))
			await wait(0.3)
			check("and its beasts go", world.beasts.all(func(b): return not is_instance_valid(b) or not b.zone.has("nid")))
			hero.invulnerable = 0.0
			hero.teleport(o.pos + Vector3(0, 0.3, -1.6), 0)
			await wait(0.5)
			bot.press("interact")
			await wait(0.3)
		var st := {"t": 0.0, "hurt": 0.0, "waves": []}
		while world.beacons.active >= 0 and hero.alive and st.t < 260.0:
			var b: Beast = null
			for x in world.beacons.called:
				if is_instance_valid(x) and x.state != Beast.DEAD and (b == null or x.global_position.distance_to(hero.global_position) < b.global_position.distance_to(hero.global_position)):
					b = x
			if b == null:
				await get_tree().process_frame
				st.t += get_process_delta_time()
				continue
			var f := await fight(b, 60.0)
			st.t += f.t
			st.hurt += f.hurt
			if not f.won:
				st.waves.append("%s %s at %s" % [b.kind if is_instance_valid(b) else "-", b.state if is_instance_valid(b) else 0, b.global_position.round() if is_instance_valid(b) else "-"])
		check("%s holds %s" % [Game.hero_id, o.name], Game.is_lit(id, o.name), "%.0f s, hurt %d, %d potions, not beaten: %s" % [st.t, st.hurt, 3 - Game.count("potion_heal"), st.waves])
		check("a gift lies there", not world.drops.is_empty() or Game.count("crystal") > 0)
		check("called beasts do not count", Game.kills_in(id) == kills, [kills, Game.kills_in(id)])
		if not hero.alive:
			await until(func(): return world.level_id == "bedroom" and not world.busy, 20.0)
			Game.s.cache = {}
			await world.go(id, "MARK_spawn")
			_attach_bot()
			_think()
			_calm(true)
			await until(func(): return world.beacons.ready_now, 5.0)
	hero.revive()
	_calm(false)


# ------------------------------------------------------------------ the boss
func _boss() -> void:
	var b: Boss = world.boss()
	if not check("a boss is here", b != null):
		return
	_calm(true)
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	b.visible = true
	b.add_to_group("beasts")
	for g in world.layout.get("gates", []):
		if not Game.door_open(g.name):
			Game.s.doors[g.name] = true
			world._gate_gone(g, true)
	var tries := int(Game.flags.get("tries", 3))
	for i in tries:
		hero.revive()
		_fill()
		Game.s.items["potion_heal"] = 3
		var z: Vector3 = world._arena()
		var way: Array = world.layout.path
		var from: Vector3 = z
		for p in way:                                     # comes along the path
			if LevelBuilder.v3(p).distance_to(z) > float(b.zone.radius) + 4.0:
				from = LevelBuilder.v3(p)
		hero.teleport(from + Vector3.UP * 0.4, rad_to_deg(atan2(z.x - from.x, z.z - from.z)))
		check("it sleeps until he comes", not b.awake) if i == 0 else null
		var phases := [0.0, 0.0, 0.0]
		await walk_to(z, float(b.zone.radius), 12.0, true)
		if i == 0:
			_boss_music(b)                                # beside the fight
		var st := await fight(b, 420.0 if _person else 240.0)
		note("     try %d: %s in %.0f s, hurt %d, %d potions, %d hits, phase %d left %.2f" % [i + 1, "won" if st.won else ("fell" if st.falls else "time is over"), st.t, st.hurt, 3 - Game.count("potion_heal"), brain.shots,
				b.phase + 1 if is_instance_valid(b) else 0, b.left() if is_instance_valid(b) else 0.0])
		if _person and i < tries - 1 and st.won:              # a person: every try counts, for the balance
			await wait(1.0)
			await until(func(): return not world.story.playing and not world._dawn_running and not world.busy, 200.0)
			await world.go("hall", "MARK_spawn")
			Game.s.zones_killed.clear()
			Game.s.cleared.erase(id)
			Game.s.dead.clear()
			await world.go(id, "MARK_spawn")
			_think()
			b = world.boss()
			_calm(true)
			b.process_mode = Node.PROCESS_MODE_PAUSABLE
			b.visible = true
			b.add_to_group("beasts")
			continue
		if st.won:
			check("%s beats the boss" % Game.hero_id, true, "try %d" % (i + 1))
			await _calm_music()
			return
		if not st.falls:
			note("     hero at %s, boss at %s in state %d, blocked %.1f" % [hero.global_position, b.global_position, b.state, b._blocked])
		if not hero.alive or world.sleeper:              # the game carries him home; he comes back
			if hero.alive:                               # her room has no far end to run to
				await world.go("bedroom", "MARK_spawn")
			await until(func(): return world.level_id == "bedroom" and not world.busy, 20.0)
			Game.s.trip = {}
			Game.s.cache = {}
			await world.go(id, "MARK_spawn")
			_attach_bot()
			_think()
			b = world.boss()
			_calm(true)
			b.process_mode = Node.PROCESS_MODE_PAUSABLE
			b.visible = true
			b.add_to_group("beasts")
			continue
		hero.teleport(from + Vector3.UP * 0.4, 0)
		hero.invulnerable = 30.0
		await until(func(): return not b.awake, 26.0)
		check("it goes back to sleep", not b.awake, b.state)
		hero.invulnerable = 0.0
	check("%s beats the boss" % Game.hero_id, false)


## The boss has music of its own, the takes follow each other, and the piece of the place comes back when it is over.
func _boss_music(b: Boss) -> void:
	var want := "last" if world.level_id == "mother" else "boss"
	var got: bool = await until(func(): return Sfx.theme == want, 20.0)
	var first: String = Sfx.track.get_file()
	check("the boss has its own music", got and first.begins_with("boss_") and Sfx._mus[Sfx._cur].playing and Sfx._mus[Sfx._cur].pitch_scale == 1.0, "%s %s" % [Sfx.theme, first])
	if got and is_instance_valid(b) and b.awake:
		Sfx.near_end()
		var t := Time.get_ticks_msec()
		await until(func(): return Sfx.track.get_file() != first or Time.get_ticks_msec() - t > 8000, 600.0)
		check("then the other take", Sfx.track.get_file().begins_with("boss_") and Sfx.track.get_file() != first or Sfx.theme != want, Sfx.track.get_file())


func _calm_music() -> void:
	var n := Sfx.heard.size()
	var calm: Array = ["thicket", "swamp", "heart", "mother", "dawn", "credits", "forest", "castle"]
	check("the place has its music back", await until(func(): return Sfx.theme in calm, 12.0), "%s, %s" % [Sfx.theme, ", ".join(Sfx.heard.slice(maxi(0, n - 5)))])
	for i in range(1, Sfx.heard.size()):
		if Sfx.heard[i - 1].get_slice(" ", 0) in ["boss", "last"] and Sfx.heard[i].begins_with("fight "):
			check("no common fight after the boss", false, Sfx.heard[i])


func _way_of_the_beacons(id: String) -> void:
	await world.go("hall", "MARK_spawn")
	var d: Dictionary = world.layout.doors.filter(func(x): return x.target == "outside")[0]
	hero.teleport(LevelBuilder.v3(d.use) + Vector3.UP * 0.1, 0)
	await wait(0.4)
	world.interact()
	await wait(0.3)
	check("the gate offers the way of the beacons", world.menus.is_open() and world.beacon_way() == id, world.beacon_way())
	world.leave_castle(d, true)
	check("it leads into the ring", await until(func(): return world.level_id == id and not world.busy, 15.0), world.level_id)
	await wait(1.0)
	var b: Boss = world.boss()
	check("before the boss, on firm ground, not among its claws", hero.is_on_floor() and (b == null or not b.awake) and hero.global_position.distance_to(world._arena()) < 60.0, [hero.global_position.round(), world._arena().round()])
	_calm(true)


## Nothing rotten walks about by day, neither right after the sunrise nor when one comes back later; the statues stay where they stand.
func _living(id: String) -> void:
	for turn in 2:
		var all: Array = world.beasts.filter(func(b): return is_instance_valid(b) and not b is Boss and b.state != Beast.DEAD)
		var bad: Array = all.filter(func(b): return CreatureVisuals.DAY.has(b.kind)).map(func(b): return b.id)
		check("only living animals by day" + (", also later" if turn else ""), all.size() > 5 and bad.is_empty(), bad if bad else all.size())
		check("they have the clips of a calm life", all.all(func(b): return b.kind == "knight" or ["idle", "walk", "run"].all(func(c): return b.look.player.has_animation(c))))
		if turn == 0:
			await world.go("hall", "MARK_spawn")
			await world.go(id, "MARK_spawn")
			hero.invulnerable = 999.0
			await wait(0.5)
	var stone: Array = world.beasts.filter(func(b): return b.kind == "knight")
	var at: Array = stone.map(func(b): return b.global_position)
	var others: Array = world.beasts.filter(func(b): return b.kind != "knight")
	var was: Array = others.map(func(b): return b.global_position)
	await wait(14.0)
	var walked := 0
	for i in others.size():
		walked += int(others[i].global_position.distance_to(was[i]) > 0.5)
	check("the animals walk about", walked > 0, "%d of %d" % [walked, others.size()])
	for i in stone.size():
		check("the statue %s stands still" % stone[i].id, stone[i].global_position.distance_to(at[i]) < 0.2 and stone[i].look.player.assigned_animation == "statue", stone[i].look.player.assigned_animation)


func _dawn() -> void:
	_calm(false)
	hero.revive()
	Game.s.zones_killed["ZONE_%s_wolf_1" % ("r" + id.right(1))] = 20
	for z in world.pop.data.ring.clear.must:
		Game.s.zones_killed[z] = 1
	await until(func(): return not world._dawn_running and not world.busy, 20.0)
	if world.beacons:
		if Game.cleared(id):                           # the parts before have already brought it about
			Game.s.cleared.erase(id)
			Game.s.lit.erase(id)
			await world.go("hall", "MARK_spawn")
			await world.go(id, "MARK_spawn")
			hero.invulnerable = 999.0
			await wait(0.5)
		Game.s.lit.erase(id)
		world.check_ring()
		check("no dawn before the beacons burn", not Game.cleared(id))
		for o in world.beacons.list:
			Game.set_lit(id, o.name)
	if world.beacons:
		await _way_of_the_beacons(id)
	world.check_ring()
	check("dawn comes", await until(func(): return Game.cleared(id) and world.preset == "dawn", 18.0 if world.sleeper else 8.0))
	await wait(3.0)
	check("no beast bites at dawn", world.beasts.all(func(b): return not is_instance_valid(b) or b is Boss or b.peaceful() or b.state == Beast.DEAD))
	if world.wild():
		await _living(id)
	for s in world.layout.stations:
		if s.name == "INT_station_circle":
			for to in ["outside", id]:
				var c: Dictionary = world.layout.stations.filter(func(x): return x.name == "INT_station_circle")[0]
				hero.teleport(LevelBuilder.v3(c.stand) + Vector3.UP * 0.3, 0)
				await wait(0.4)
				check("the stone is awake", world.use.get("ok", false) and world.use.data.name == "INT_station_circle", world.use.get("text", "-"))
				world.interact()
				await wait(0.3)
				check("it offers the castle and " + to, world.menus.is_open() and to in world.circle_ways() and "hall" in world.circle_ways(), world.circle_ways())
				world.circle_to(to)
				check("and leads there", await until(func(): return world.level_id == to and not world.busy, 15.0))
				await wait(1.0)
				check("on firm ground", hero.is_on_floor() and hero.global_position.distance_to((world.level.find_child("MARK_circle", true, false) as Node3D).global_position) < 1.5, hero.global_position)
	check("the boss does not come back", world.boss() == null)
	for d in world.layout.doors:
		check("way %s" % d.target, Game.way_open(d.get("needs", "")))
