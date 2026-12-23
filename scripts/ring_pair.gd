extends "res://scripts/coop_test.gd"
## --coop=host|guest --ring=<level>[:<seed>]: the two of them in one of the new places. He joins her there, both fight beasts and the boss,
## raise each other, and at the end both must see the same world. Started by tools/coop_test.sh ring2.

const Brain := preload("res://scripts/ring_brain.gd")

var brain: RefCounted


func run() -> void:
	coop = world.coop
	var id := str(Game.flags.ring).get_slice(":", 0)
	seed(hash(who) + int(str(Game.flags.ring).get_slice(":", 1)))
	Game.flags.level = id
	if who == "host":
		world.show_title()
		await wait(0.3)
		world.continue_game()
		await until(func(): return world.playing and not world.busy and world.level != null, 60.0)
		check("she stands in " + id, world.level_id == id)
		tell("ready")
		check("a partner comes", await until(func(): return Game.paired, 60.0))
	else:
		Game.s = Game.fresh()
		Game.s.intro = true
		Game.save()
		await hear("host", "ready", 90.0)
		Game.flags.erase("level")
		world.show_title()
		check("the question appears", await until(func(): return world.menus.asking(), 30.0))
		await wait(0.3)
		_press("offer_yes")
		check("he is in her world", await until(func(): return Game.paired and world.playing and not world.busy and world.level != null and world.hero is HeroLeo, 60.0))
	_attach_bot()
	brain = Brain.new()
	brain.hero = hero
	brain.bot = bot
	await until(func(): return coop.together(), 20.0)
	check("both are in " + id, coop.together() and world.level_id == id, [world.level_id, coop.their_level])
	check("side by side", hero.global_position.distance_to(coop.mate.global_position) < 6.0 and absf(hero.global_position.y - coop.mate.global_position.y) < 1.5, hero.global_position)
	for g in world.layout.get("gates", []):
		if who == "host" and not Game.door_open(g.name):
			if g.needs == "shards":
				world._set_shards(world.layout.stations.filter(func(o): return o.name == "INT_station_shards")[0])
			else:
				world.strike_gates(LevelBuilder.v3(g.pos), g.needs)
	check("the gates are open for both", await until(func(): return world.layout.get("gates", []).all(func(g): return Game.door_open(g.name)), 10.0))
	await meet("begin")
	await _hunt_two()
	hero.invulnerable = 999.0                        # who is ready first waits here among the beasts
	await meet("hunted", 90.0)
	await _beacon_two()
	hero.invulnerable = 999.0
	await meet("lit", 60.0)
	await _boss_two()
	await meet("done", 60.0)
	await wait(2.0)
	note("traffic: %.0f kB out, %.0f kB in, round trip %d ms" % [Net.bytes_out / 1024.0, Net.bytes_in / 1024.0, Net.rtt])
	_finish()


## One beast of every kind, each side takes its own half of them, those that wait for a partner too.
func _hunt_two() -> void:
	var kinds := {}
	for b: Beast in world.beasts:
		if is_instance_valid(b) and not b is Boss and b.state != Beast.DEAD and not kinds.has(b.kind) and b.kind not in ["hare", "squirrel", "hedgehog", "fox"]:
			kinds[b.kind] = true
	var list := kinds.keys()
	list.sort()
	if who == "guest":
		list.reverse()
	list = list.slice(0, 3)
	for k in list:
		var b: Beast = null
		for x: Beast in world.beasts:
			if is_instance_valid(x) and x.kind == k and x.state != Beast.DEAD and (b == null or x.nid * (1 if who == "host" else -1) < b.nid * (1 if who == "host" else -1)):
				b = x
		if not b:
			continue
		var nid := b.nid
		var kills := _all_kills()
		var at := b.global_position + Vector3(5, 0, 0)
		var g: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5.0, at + Vector3.DOWN * 8.0, Hero.LAYER_WORLD))
		hero.teleport((g.position if g else b.home) + Vector3.UP * 0.3, 0)
		var st := await _battle(func(): return b if is_instance_valid(b) else null, 45.0)
		check("%s beats a %s" % [who, k], st.won, "%.0f s, hurt %d, falls %d%s" % [st.t, st.hurt, st.falls, "" if st.won else ", nid %d state %s hp %s" % [nid, b.state if is_instance_valid(b) else "-", b.hp if is_instance_valid(b) else "-"]])
		if st.won:
			check("and it counts", await until(func(): return _all_kills() > kills, 6.0), [kills, _all_kills()])


## He kindles a beacon that lives on her side, both hold it, it burns in both worlds.
func _beacon_two() -> void:
	if not world.beacons:
		return
	await until(func(): return world.beacons.ready_now, 10.0)
	var o: Dictionary = world.beacons.list[0]
	Game.s.items["potion_heal"] = 3
	hero.teleport(o.pos + Vector3(1.4 if who == "host" else -1.4, 0.4, 0), 0)
	await meet("beacon", 60.0)
	if world.wisps:
		for w in world.wisps.list:
			if not w.out:
				world.wisps.put_out(w)
	if who == "guest":
		await wait(0.5)
		check("he can kindle it", world.use.get("kind", "") == "beacon", world.use.get("text", "-"))
		bot.press("interact")
	check("it catches for both", await until(func(): return world.beacons.active == 0, 10.0))
	hero.invulnerable = 0.0
	var t0 := Time.get_ticks_msec()
	while not Game.is_lit(world.level_id, o.name) and Time.get_ticks_msec() - t0 < 150000:
		if not hero.alive or hero.down:
			await wait(0.2)
			if hero.alive and not hero.down and world.level_id == str(Game.flags.ring).get_slice(":", 0):
				_attach_bot()
			continue
		var near: Beast = null
		for b: Beast in world.beasts:
			if is_instance_valid(b) and b.zone.has("nid") and b.state != Beast.DEAD and (near == null or b.global_position.distance_to(hero.global_position) < near.global_position.distance_to(hero.global_position)):
				near = b
		if near == null:
			await get_tree().process_frame
			continue
		await _battle(func(): return near if is_instance_valid(near) else null, 20.0)
	check("the beacon burns for both", Game.is_lit(world.level_id, o.name) and world.beacons.active < 0, "%d s, wave %d" % [(Time.get_ticks_msec() - t0) / 1000, world.beacons.wave])


func _all_kills() -> int:
	var n := 0
	for z in Game.s.zones_killed:
		n += int(Game.s.zones_killed[z])
	return n


func _boss_two() -> void:
	var asked := Time.get_ticks_msec()
	await until(func(): return world.boss() != null, 6.0)      # the guest hears of it from her, on a bad line a moment later
	var b: Boss = world.boss()
	if not check("the boss is here", b != null, "after %d ms" % (Time.get_ticks_msec() - asked)):
		return
	var z: Vector3 = world._arena()
	var zone: String = b.zone.name
	var from: Vector3 = z
	for p in world.layout.path:
		if LevelBuilder.v3(p).distance_to(z) > float(b.zone.radius) + 4.0:
			from = LevelBuilder.v3(p)
	for i in 3:
		await _stand()
		hero.invulnerable = 999.0
		await meet("try%d" % i, 120.0)
		hero.invulnerable = 0.0
		Game.s.items["potion_heal"] = 3
		for a in Game.AMMO:
			Game.s.items[a] = int(Game.loot.ammo[a].max)
		hero.teleport(from + Vector3(1.2 if who == "host" else -1.2, 0.5, 0), rad_to_deg(atan2(z.x - from.x, z.z - from.z)))
		await walk_to(z, float(b.zone.radius), 12.0, true)
		if i == 0:
			_boss_music(b)
		var st := await _battle(func(): return b if is_instance_valid(b) and b.state != Beast.DEAD else null, 150.0, from)
		note("     try %d: %s in %.0f s, hurt %d, falls %d, raised %d, phase %d left %.2f" % [i + 1, "won" if st.won else "not won", st.t, st.hurt, st.falls, st.raised, b.phase + 1 if is_instance_valid(b) else 0, b.left() if is_instance_valid(b) else 0.0])
		tell("won%d" % i, st.won)
		var other: Variant = await hear("guest" if who == "host" else "host", "won%d" % i, 170.0)
		if st.won or other:
			break
	check("the two beat the boss", await until(func(): return not is_instance_valid(b) or b.state == Beast.DEAD, 5.0))
	check("both know it", await until(func(): return Game.s.zones_killed.has(zone), 5.0), Game.s.zones_killed)
	await _calm_music()
	if world.sleeper and Game.flags.has("scenes"):                 # --scenes: both see the last scene, pictures when there is a window
		check("the last scene plays", await until(func(): return world.story.playing, 12.0))
		var n := 0
		var t := 0.0
		while world.story.playing and t < 120.0:
			await wait(1.8)
			t += 1.8
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				n += 1
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/shots/pair_%s_%02d.png" % [who, n]))
		check("and ends", not world.story.playing, " ".join(world.story.lines))
	if world.sleeper:
		check("the sun is up and Mother is awake", await until(func(): return Game.cleared(world.level_id) and world.preset == "dawn" and world.sleeper.awake, 25.0), world.preset)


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


func _stand() -> void:
	await until(func(): return hero.alive and not world.busy and not hero.down, 40.0)
	_attach_bot()
	brain.hero = hero
	brain.bot = bot


## Until the beast is dead. A fallen partner comes first; who fell for good comes back from the entrance.
func _battle(what: Callable, secs: float, back := Vector3.INF) -> Dictionary:
	var st := {"t": 0.0, "hurt": 0.0, "falls": 0, "raised": 0, "won": false}
	var h0 := hero.health
	var was_down := false
	var t0 := Time.get_ticks_msec()
	while st.t < secs:
		await get_tree().process_frame
		st.t = (Time.get_ticks_msec() - t0) / 1000.0
		var b: Beast = what.call()
		if b == null or b.state == Beast.DEAD or b.has_meta("dying"):
			st.won = true
			break
		if world.hero != hero or world.busy:
			await _stand()
			if world.level_id != str(Game.flags.ring).get_slice(":", 0):
				break
			continue
		if hero.down and not was_down:
			st.falls += 1
		was_down = hero.down
		if not hero.alive:
			continue
		if hero.health < h0:
			st.hurt += h0 - hero.health
		h0 = hero.health
		if coop.together() and coop.mate.down:
			var d := Beast._flat(coop.mate.global_position - hero.global_position)
			if d.length() < 1.4:
				bot.clear()
				if world.use.get("kind", "") == "raise":
					bot.press("interact")
					st.raised += 1
					await wait(1.4)
				continue
			if d.length() < 25.0:
				bot.aim = false
				brain._go(d, 0.0)
				continue
		brain.step(b, get_process_delta_time())
		if Game.count("ammo_moon") == 0:
			Game.s.items.ammo_moon = 12
	bot.clear()
	return st
