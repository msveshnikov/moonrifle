extends "res://scripts/autotest.gd"
## --rings=<level>[:<part>+<part>] [--hero=leo]: a bot walks and fights through a new place, headless and fast.
## parts: walk (every path from end to end, without beasts), gates, beasts (one of each kind), boss, dawn. Without parts: all of them.
##   godot --headless --fixed-fps 60 --path . -- --rings=ring2:boss --hero=leo        see tools/ring_test.sh

const Brain := preload("res://scripts/ring_brain.gd")

var brain: RefCounted
var id := ""


func run() -> void:
	var t0 := Time.get_ticks_msec()
	id = str(Game.flags.rings).get_slice(":", 0)
	var parts := str(Game.flags.rings).get_slice(":", 1).split("+") if ":" in str(Game.flags.rings) else PackedStringArray(["gates", "walk", "wisps", "moves", "beasts", "boss", "dawn"])
	seed(int(Game.flags.get("seed", 5)))
	Game.settings.lang = "ru"
	Game.s = Game.test_state(id)
	await world.start(id, "MARK_spawn")
	_attach_bot()
	brain = Brain.new()
	brain.hero = hero
	brain.bot = bot
	for p in parts:
		await call("_" + p)
	check("no missing sounds", Sfx.missing.is_empty(), ", ".join(Sfx.missing.keys()))
	note("%d s, %d fails" % [(Time.get_ticks_msec() - t0) / 1000, fails])
	note("PASSED" if fails == 0 else "FAILED")
	get_tree().quit(0 if fails == 0 else 1)


func _fill() -> void:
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
	while is_instance_valid(b) and b.state != Beast.DEAD and st.t < secs:
		var at: Beast = b
		if b is Boss:                                  # those it has called come first when they are near
			for o in world.beasts:
				if is_instance_valid(o) and o != b and o.zone.has("nid") and o.can_be_hit() and o.global_position.distance_to(hero.global_position) < 6.0:
					at = o
		brain.step(at, get_process_delta_time())
		await get_tree().process_frame
		st.t += get_process_delta_time() / maxf(Engine.time_scale, 0.01) if hero.aiming else get_process_delta_time()
		if hero.health < h0:
			st.hurt += h0 - hero.health
		h0 = hero.health
		if not hero.alive:
			st.falls += 1
			break
		if Game.count("ammo_moon") == 0 and Game.count("ammo_fire") == 0:
			_fill()
			note("     out of charges, filled again")
	bot.clear()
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
			st.high = maxf(st.high, b.global_position.y - y0)
			st.far = maxf(st.far, b.global_position.distance_to(b.home))
		var k: Array = st.states.keys()
		k.sort()
		check("%s fights" % z.who, b.bites > 0 or st.casts.size() > 0 or st.states.has(Beast.CHARGE), "%d bites, hurt %d, casts %s, states %s, hidden %.0f s, up to %.1f m high, %.0f m from home" % [b.bites, st.hurt, st.casts, k, st.hidden, st.high, st.far])
		if is_instance_valid(b):
			b.casted.disconnect(f)
	_calm(false)


func _alone_with(z: Dictionary) -> Beast:
	_calm(true)
	var b := beast(z.name)
	if not b:
		check("a beast of " + z.name, false)
		return null
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	b.visible = true
	b.add_to_group("beasts")
	hero.revive()
	_fill()
	var p := b.home + Beast._flat(Vector3.ZERO - b.home).normalized() * 6.0
	var g: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 6.0, Hero.LAYER_WORLD))
	hero.teleport((g.position if g else p) + Vector3.UP * 0.2, rad_to_deg(atan2(b.home.x - p.x, b.home.z - p.z)))
	return b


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
		var st := await fight(b, 240.0)
		note("     try %d: %s in %.0f s, hurt %d, %d potions, %d hits, phase %d left %.2f" % [i + 1, "won" if st.won else ("fell" if st.falls else "time is over"), st.t, st.hurt, 3 - Game.count("potion_heal"), brain.shots,
				b.phase + 1 if is_instance_valid(b) else 0, b.left() if is_instance_valid(b) else 0.0])
		if st.won:
			check("%s beats the boss" % Game.hero_id, true, "try %d" % (i + 1))
			return
		hero.revive()
		hero.teleport(from + Vector3.UP * 0.4, 0)
		hero.invulnerable = 30.0
		await until(func(): return not b.awake, 26.0)
		check("it goes back to sleep", not b.awake, b.state)
		hero.invulnerable = 0.0
	check("%s beats the boss" % Game.hero_id, false)


func _dawn() -> void:
	_calm(false)
	hero.revive()
	Game.s.zones_killed["ZONE_%s_wolf_1" % ("r" + id.right(1))] = 20
	for z in world.pop.data.ring.clear.must:
		Game.s.zones_killed[z] = 1
	world.check_ring()
	check("dawn comes", await until(func(): return Game.cleared(id) and world.preset == "dawn", 8.0))
	await wait(3.0)
	check("no beast bites at dawn", world.beasts.all(func(b): return not is_instance_valid(b) or b is Boss or b.peaceful() or b.state == Beast.DEAD))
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
