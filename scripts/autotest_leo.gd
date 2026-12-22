extends "res://scripts/autotest.gd"
## --autotest --hero=leo: every verb of Leo, a fight to the death with each kind of beast of ring 1, a puppet that repeats him (for two
## players), his own death and waking up, and the touch buttons. bash tools/autotest.sh leo

const ARENA := Vector3(3.0, 1.2, 46.0)

var leo: HeroLeo
var brain: RefCounted
var hits := []                             ## what the blade met: [beast, hit]
var told := []                             ## what went out for the other player


func run() -> void:
	var t0 := Time.get_ticks_msec()
	if not Game.flags.has("lang"):
		Game.settings.lang = "ru"
	note("LEO, renderer %s, %s, %s" % [RenderingServer.get_current_rendering_method(), OS.get_name(), Engine.get_version_info().string])
	world.show_title()
	await wait(0.4)
	await shot("leo_title")
	_chain()
	_texts()
	await _castle()
	await _verbs()
	await _guard()
	await _beasts()
	await _puppet()
	await _death()
	await _potions()
	await _system()
	await _touch()
	check("no missing sounds", Sfx.missing.is_empty(), ", ".join(Sfx.missing.keys()))
	note("%s, %d checks failed, %d s" % ["PASSED" if fails == 0 else "FAILED", fails, (Time.get_ticks_msec() - t0) / 1000])
	var f := FileAccess.open((ProjectSettings.globalize_path("res://autotest_leo.log") if OS.has_feature("editor") else ProjectSettings.globalize_path(_dir) + "autotest_leo.log"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines) + "\n")
	get_tree().quit(0 if fails == 0 else 1)


func _attach_bot() -> void:
	super()
	leo = hero
	brain = load("res://scripts/duel_brain.gd").new()
	brain.hero = leo
	brain.bot = bot


## His own words where they must differ from hers, in both languages, and no word about a rifle in his hands.
func _texts() -> void:
	var bad := []
	var lang: String = Game.settings.lang
	for l in ["ru", "en"]:
		Game.settings.lang = l
		for k in ["controls_mouse", "controls_pad", "controls_touch", "q_hunt_how", "q_ring_how", "q_bear_how"]:
			var t := Quests.how(k)
			for w in ["выстрел", "ружь", "прицел", "shot", "rifle", "aim", "{"]:
				if w in t.to_lower():
					bad.append([l, k, w])
	Game.settings.lang = lang
	check("the hints speak of the sword", bad.is_empty(), bad)
	check("his own save", Game.save_path() != Game.SAVE and Game.save_path().begins_with("user://"), Game.save_path())


func _castle() -> void:
	await world.new_game()
	_attach_bot()
	await wait(1.0)
	check("Leo is the hero", hero is HeroLeo and hero.name == "Leo" and world.level_id == "bedroom")
	check("the sword on his back", hero.weapon.get_parent().name == "SOCKET_back", hero.weapon.get_parent().name)
	check("no charges on the screen, a stamina bar instead", not world.ui._ammo.visible and world.ui._bar.wide)
	await shot("leo_bedroom")
	bot.press("fire")
	await wait(0.2)
	check("no sword play in the castle", leo.act == "", leo.act)
	await walk_to(LevelBuilder.v3(world.layout.doors[0].use), 0.5, 10.0)
	check("on foot to the door", not world.use.is_empty() and world.use.kind == "door", world.use.get("text", "nothing"))
	await door("INT_door_hall")
	hero.teleport(Vector3(0, 0.05, 4), 180)
	await wait(0.4)
	var y := hero.global_position.y
	bot.press("jump")
	var top := {"y": y}
	await until(func():
		top.y = maxf(top.y, hero.global_position.y)
		return false, 0.9)
	check("jump", top.y - y > 0.6 and hero.is_on_floor(), "%.2f m" % (top.y - y))
	await use("light", "INT_light_hall_1", Vector3(-5.4, 0, 7.8))
	check("he lights a brazier", Game.is_lit("hall", "INT_light_hall_1") and hero.player.current_animation == "cast", hero.player.current_animation)
	await wait(1.6)
	await shot("leo_hall")
	await door("INT_door_outside")
	check("the sword in his hand", hero.weapon.get_parent().name == "SOCKET_hand")
	await shot("leo_bridge")
	leo.struck.connect(func(b: Beast, h: Dictionary): hits.append([b, h]))
	leo.acted.connect(func(a: String, d: Dictionary): told.append([a, d]))


## Alone on the arena: nobody else sees him.
func _alone(but: Beast = null) -> void:
	for b in world.beasts:
		if is_instance_valid(b) and b.state != Beast.DEAD:
			b.process_mode = Node.PROCESS_MODE_PAUSABLE if b == but else Node.PROCESS_MODE_DISABLED
			if b != but and b.is_in_group("beasts"):
				b.remove_from_group("beasts")
			elif b == but and not b.is_in_group("beasts"):
				b.add_to_group("beasts")
			b.visible = b == but


func _rest() -> void:
	bot.clear()
	leo._end()
	leo._want = ""
	leo.stamina = 100.0
	leo.health = 100.0
	leo.invulnerable = 0.0
	leo._rest_t = 0.0
	hits.clear()
	told.clear()


func _on_arena(yaw := 0.0) -> void:
	_rest()
	hero.teleport(ARENA, yaw)
	await wait(0.15)                       # is_on_floor() still tells about the old place
	await until(func(): return hero.on_ground and hero._hold <= 0.0, 2.0)
	await wait(0.1)


func _verbs() -> void:
	_alone()
	await _on_arena()
	# three in a row, pressed like a player does: too early
	var seen := []
	for i in 3:
		bot.press("fire")
		await wait(0.2)
		await until(func(): return leo.act != "" and leo.act not in seen, 1.0)
		seen.append(leo.act)
	check("three slashes in a row", seen == ["slash_1", "slash_2", "slash_3"], seen)
	check("they cost stamina", leo.stamina < 70.0 and leo.stamina > 55.0, leo.stamina)
	var ok := await until(func(): return leo.act == "", 1.2)
	check("and he comes back to his guard", ok and hero.player.current_animation.begins_with("idle"), hero.player.current_animation)
	await wait(1.6)
	check("stamina comes back", leo.stamina > 90.0, leo.stamina)
	bot.press("fire")
	await wait(0.1)
	check("after a pause the first slash again", leo.act == "slash_1", leo.act)
	bot.press("heavy")
	await until(func(): return leo.act == "heavy", 1.0)
	check("a heavy blow out of a slash", leo.act == "heavy", leo.act)
	await wait(0.6)
	await shot("leo_heavy")
	await until(func(): return leo.act == "", 2.0)
	# the lunge out of the run
	await _on_arena()
	bot.move = Vector2(0, 1)
	bot.sprint = true
	await until(func(): return leo._speed > 5.2, 2.0)
	var p := hero.global_position
	bot.press("fire")
	await wait(0.05)
	var a := leo.act
	bot.clear()
	await until(func(): return leo.act == "", 2.0)
	check("a lunge out of the run", a == "lunge" and p.distance_to(hero.global_position) > 2.2, "%s %.1f m" % [a, p.distance_to(hero.global_position)])
	# the roll
	await _on_arena()
	p = hero.global_position
	bot.move = Vector2(-1, 0)              # to the free side, a rock lies on the other
	bot.press("dodge")
	await wait(0.15)
	a = leo.act
	bot.move = Vector2.ZERO
	leo.hurt(30, hero.global_position + Vector3.FORWARD)
	check("nothing hurts him in the roll", a == "dodge" and leo.health == 100.0, "%s %d" % [a, leo.health])
	await until(func(): return leo.act == "", 1.0)
	var way := hero.global_position - p
	check("the roll goes where the stick points", absf(way.x) > 2.6 and absf(way.z) < 0.6, way)
	leo.hurt(10, hero.global_position + Vector3.FORWARD)
	check("after it he is mortal again", leo.health < 100.0, leo.health)
	# nothing left
	_rest()
	await wait(0.6)
	leo.stamina = 1.0
	leo._spent_t = 0.0
	bot.press("heavy")
	await wait(0.1)
	check("no blow without stamina", leo.act == "", leo.act)
	# buttons of the other hero do nothing
	_rest()
	for b in ["shove", "ammo_next", "ammo_1"]:
		bot.press(b)
	await wait(0.2)
	check("her buttons do nothing in his hands", leo.act == "" and Game.s.ammo == "ammo_moon")


## A beast that bites when the test says so.
func _biter(prefix: String, gap := 0.75) -> Beast:
	var b := beast(prefix)
	_alone()
	await _on_arena()
	_alone(b)
	b.hp = 1.0
	b.global_position = hero.global_position + Vector3(0, 0.05, b.reach() + gap)
	b._yaw = PI
	b.hero = hero
	b._vel = Vector3.ZERO
	b._go(Beast.REST, 0.4)
	hero.cam_yaw = PI
	await wait(0.15)
	b._attack()
	b._next = Beast.REST
	return b


func _guard() -> void:
	var b := await _biter("ZONE_wolf")
	var bite := float(b.info.clips.attack.hit_window[0])
	bot.aim = true
	await until(func(): return leo.act == "block", 0.5)
	check("the shield is up", leo.act == "block" and leo.blocking(), leo.act)
	await wait(0.1)
	await shot("leo_shield")
	var ok := await until(func(): return leo.blocks > 0, 1.5)
	check("a bite on the shield costs stamina, not health", ok and leo.health == 100.0 and leo.stamina < 90.0, "health %d stamina %d" % [leo.health, leo.stamina])
	bot.aim = false
	b = await _biter("ZONE_wolf")
	await wait(bite - 0.12)
	bot.aim = true
	ok = await until(func(): return leo.parries > 0, 0.6)
	bot.aim = false
	check("a shield at the last moment parries", ok and leo.act == "parry" and leo.health == 100.0, leo.act)
	check("and the weak spot is open", b.state == Beast.STAGGER and b.open_t > 1.0 and b.weak_visible(b.global_position - b.global_basis.z), b.open_t)
	await shot("leo_parry")
	bot.press("fire")
	ok = await until(func(): return b.state == Beast.DEAD, 1.2)
	check("the answer to a parry kills", ok and hits.size() > 0 and hits.back()[1].weak, b.hp if is_instance_valid(b) else "")
	await shot("leo_riposte")
	# from behind
	b = await _biter("ZONE_boar")
	leo.model.rotation.y = PI
	bot.aim = true
	leo.act = "block"
	leo.act_t = 0.5
	var h := leo.health
	leo.model.rotation.y = 0.0
	leo.hurt(20, hero.global_position - leo.model.global_basis.z * 2.0)
	check("the shield does not cover his back", leo.health < h, leo.health)
	# out of stamina
	b = await _biter("ZONE_boar")
	leo.stamina = 5.0
	leo.model.rotation.y = 0.0
	leo._start("block", Vector3.BACK)
	leo.act_t = 0.4
	leo.hurt(28, hero.global_position + Vector3.BACK * 1.2, b)
	check("a broken guard: he reels and feels a part of it", leo.act == "stagger" and leo.health < 100.0 and leo.health > 85.0, "%s %d" % [leo.act, leo.health])
	# held for too long
	_alone()
	await _on_arena()
	bot.aim = true
	await wait(1.0)
	ok = leo.act == "block"
	await wait(1.0)
	check("the shield burns out", ok and leo.act == "", leo.act)
	await wait(0.6)
	check("and needs a new press", leo.act == "", leo.act)
	bot.aim = false
	# the heavy blow
	b = beast("ZONE_boar_1")
	_alone(b)
	await _on_arena()
	b.global_position = hero.global_position + Vector3(0, 0.05, 2.0)
	b._yaw = PI * 0.5
	b._go(Beast.REST, 9.0)
	b.hero = hero
	b.hp = 1.0
	hero.cam_yaw = PI
	await wait(0.1)
	bot.press("heavy")
	await until(func(): return hits.size() > 0, 1.5)
	await wait(0.4)
	check("the heavy blow knocks a boar down", b.state in [Beast.STAGGER, Beast.DEAD], "%d, hp %.2f" % [b.state, b.hp])
	await shot("leo_knocked_down")
	# the shell
	b = beast("ZONE_hedgehog")
	_alone(b)
	await _on_arena()
	b.global_position = hero.global_position + Vector3(0, 0.05, 1.2)
	b.hero = hero
	b._yaw = PI
	b._go(Beast.CURL)
	hero.cam_yaw = PI
	await wait(0.1)
	bot.press("fire")
	await until(func(): return hits.size() > 0, 1.0)
	await wait(0.1)
	check("a light cut slides off the quills", hits.size() > 0 and b.hp > 0.8 and b.state != Beast.DEAD, b.hp)
	await until(func(): return leo.act == "", 1.0)
	b._go(Beast.CURL)
	b.global_position = hero.global_position + Vector3(0, 0.05, 1.2)
	hits.clear()
	bot.press("heavy")
	await until(func(): return hits.size() > 0, 1.5)
	await wait(0.3)
	check("a heavy one breaks the shell", b.state == Beast.DEAD or (b.state == Beast.STAGGER and b.open_t > 0.0), "%d hp %.2f" % [b.state, b.hp])


## A real fight with every kind: the bot walks up, parries and strikes with the buttons only.
func _beasts() -> void:
	for kind in ["hare", "squirrel", "hedgehog", "fox", "wolf", "boar", "bear"]:
		var b := beast("ZONE_" + kind)
		if not check("a %s is there" % kind, b != null):
			continue
		_alone(b)
		await _on_arena()
		b.process_mode = Node.PROCESS_MODE_PAUSABLE
		b.global_position = ARENA + Vector3(0, 0, 7.0 if kind in ["fox", "wolf", "boar", "bear"] else 4.0)
		b.home = b.global_position
		b.hp = 1.0
		b._go(Beast.WANDER, 5.0)
		b._goal = Vector3.INF
		await wait(0.3)
		leo.parries = 0
		var kills := int(Game.s.kills)
		var t := {"t": 0.0, "low": 100.0, "pic": false}
		var ok := await until(func():
			t.t += get_process_delta_time()
			t.low = minf(t.low, leo.health)
			if not is_instance_valid(b) or b.state == Beast.DEAD:
				return true
			brain.step(b, get_process_delta_time())
			return not leo.alive, 60.0)
		bot.clear()
		var weak: bool = hits.size() > 0 and hits.back()[1].weak
		check("Leo kills a %s" % kind, ok and leo.alive and int(Game.s.kills) == kills + 1,
			"%.1f s, %d hits, %s, %d parries, health %d" % [t.t, hits.size(), "weak spot" if weak else "body", leo.parries, t.low])
		await wait(0.25)
		await shot("leo_kills_" + kind)
		await wait(0.6)
	check("trophies fall for him too", world.drops.size() > 0 or Game.trophies() > 0)


## The body of the other player: it repeats what Leo tells and shows, without input, camera or harm to the beasts.
func _puppet() -> void:
	var b := beast("ZONE_wolf")
	_alone(b)
	await _on_arena()
	for who in ["leo", "selena"]:
		var h := Hero.make(who)
		h.puppet = true
		world.add_child(h)
		world.listen(h)
		check("a puppet %s has no camera" % who, h.camera == null)
		h.global_position = hero.global_position + Vector3(2.0, 0, 0)
		h.armed = true
		var hp := b.hp
		b.global_position = h.global_position + Vector3(2.1, 0.05, 0)      # near the puppet, out of the reach of Leo himself
		b._go(Beast.REST, 9.0)
		b.hero = null
		var bitten := []
		h.bitten.connect(func(a: float, _f: Vector3, _b: Beast): bitten.append(a))
		h.hurt(10.0, b.global_position, b)
		check("a bite asks the owner", bitten == [10.0] and h.health == 100.0)
		if who == "leo":
			var link := func(a: String, d: Dictionary): h.perform(a, d)
			leo.acted.connect(link)
			var goal := {"far": 0.0, "same": true, "acts": []}
			for a in ["fire", "fire", "heavy", "dodge"]:
				bot.press(a)
				await until(func():
					var s := leo.net_state()
					s.p += Vector3(2.0, 0, 0)
					h.net_apply(s)
					if h.act != "" and h.act not in goal.acts:
						goal.acts.append(h.act)
					goal.far = maxf(goal.far, h.global_position.distance_to(s.p))
					return false, 0.75)
			check("it repeats his moves", goal.acts == ["slash_1", "slash_2", "heavy", "dodge"], goal.acts)
			check("and stays close to its owner", goal.far < 1.2, "%.2f m" % goal.far)
			leo.acted.disconnect(link)
			await shot("leo_puppet")
		else:
			h.perform("fire", {"to": b.global_position + Vector3.UP * 0.5, "ammo": "ammo_moon", "weak": true, "world": true})
			await wait(0.1)
			h.perform("shove", {"dir": Vector3.BACK})
			await wait(0.2)
			await shot("leo_and_selena")
		check("a puppet %s hurts no beast" % who, b.hp == hp and b.state != Beast.DEAD, b.hp)
		h.perform("die")
		await wait(0.3)
		check("and falls when its owner falls", not h.alive and h.player.current_animation == "death")
		h.queue_free()
		await wait(0.1)
	_rest()


func _death() -> void:
	Game.give("fang", 2, true)
	_alone()
	await _on_arena()
	bot.press("fire")
	await wait(0.1)
	leo.hurt(999, hero.global_position + Vector3.BACK)
	check("he falls", not leo.alive and leo.act == "" and leo.player.current_animation == "death", leo.player.current_animation)
	await wait(1.8)
	await shot("leo_death")
	var ok := await until(func(): return world.level_id == "bedroom" and not world.ui._load.visible and world.ui._fade.color.a < 0.05, 15.0)
	check("wakes up in the bedroom", ok, world.level_id)
	await wait(1.0)
	await shot("leo_again")
	ok = await until(func(): return not hero.frozen, 12.0)
	check("he can move again", ok and hero.health == hero.max_health and leo.stamina == 100.0)
	await door("INT_door_hall")
	await door("INT_door_outside")
	var c := LevelBuilder.v3(Game.s.cache.pos)
	_alone()
	hero.teleport(c + Vector3(0, 0.4, -1.2), 0)
	await wait(0.3)
	bot.press("interact")
	await wait(0.3)
	check("the cache is his again", Game.s.cache.is_empty() and Game.count("fang") >= 2, Game.s.trip)


func _touch() -> void:
	Game.touch = true
	Game.apply_settings()
	hero.input.queue_free()
	var inp := HeroInputLocal.new()
	hero.input = inp
	hero.add_child(inp)
	_alone()
	hero.teleport(ARENA, 0)
	await wait(0.6)
	Game.last_device = "touch"
	var tc: TouchControls = world.touch
	var all := tc.buttons()
	check("his touch buttons", tc.visible and ["fire", "aim", "heavy", "dodge", "jump"].all(func(k): return all.has(k)) and not all.has("shove") and not all.has("ammo_next"), all.keys())
	var clash := []
	all["interact"] = [Vector2(tc.size.x - 172, tc.size.y - 284), 42.0, "hand"]
	for a in all:
		for b in all:
			if a < b and (all[a][0] as Vector2).distance_to(all[b][0]) < float(all[a][1]) + float(all[b][1]):
				clash.append([a, b])
	check("no button lies on another", clash.is_empty(), clash)
	await shot("leo_touch")
	_finger(1, all.fire[0], true)
	await wait(0.1)
	_finger(1, all.fire[0], false)
	check("the slash button", leo.act == "slash_1", leo.act)
	await until(func(): return leo.act == "", 2.0)
	_finger(2, all.aim[0], true)
	await wait(0.3)
	check("the shield is up while the finger is down", leo.act == "block", leo.act)
	await shot("leo_touch_shield")
	_finger(2, all.aim[0], false)
	await wait(0.2)
	check("and goes down with it", leo.act == "", leo.act)
	for k in ["heavy", "dodge"]:
		await until(func(): return leo.act == "", 2.0)
		_finger(3, all[k][0], true)
		await wait(0.1)
		_finger(3, all[k][0], false)
		check("the %s button" % k, leo.act == k, leo.act)
