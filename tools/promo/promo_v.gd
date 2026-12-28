extends "res://tools/promo/promo.gd"
## The clips of the vertical trailer (9:16, English), see make_v.py for the edit. Filmed like promo.gd:
## godot --fixed-fps 30 --resolution 1080x1920 --rendering-method mobile --path . res://tools/promo/promo_v.tscn -- --offline --lang=en --clips=moon,leshy --out=/folder [--step=30]


# ------------------------------------------------------------------ helpers
## A level with everything before it done; who = selena | leo.
func enter_v(level: String, who := "selena", dawn := false, lit := true) -> void:
	Game.hero_id = who
	Game.s = Game.test_state(level)
	Game.s.said["scene_darkness"] = true
	Game.s.items = {"ammo_moon": 12, "ammo_fire": 8, "ammo_burst": 6, "ammo_pierce": 6}
	Game.s.ring1 = dawn or level != "outside"
	if dawn:
		Game.s.cleared[level] = true
	if lit:
		for l in lamps(level):
			Game.s.lit.get_or_add(level, {})[l] = true
	await world.start(level, "MARK_spawn")
	world.ui.visible = false
	hero = world.hero
	hero.input.queue_free()
	bot = HeroInput.new()
	hero.input = bot
	hero.add_child(bot)
	hero.invulnerable = 1000.0
	# the picture is narrow: the hero comes nearer to its middle
	hero._cam = {"dist": 3.6, "aim_dist": 2.5, "side": 0.15, "aim_side": 0.42, "fov": 74.0, "aim_fov": 62.0}
	if not cam:
		cam = Camera3D.new()
		cam.far = 260.0
		cam.near = 0.05
		add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.make_current()
	await wait(0.6)


func lamp(energy := 0.8, tint := Color(1.0, 0.88, 0.72), at := Vector3(-0.7, 0.5, 0.1), reach := 5.0) -> void:
	for c in cam.get_children():
		c.queue_free()
	if energy <= 0.0:
		return
	var o := OmniLight3D.new()
	o.omni_range = reach
	o.light_energy = energy
	o.light_color = tint
	o.light_specular = 0.2
	cam.add_child(o)
	o.position = at


## A beast that does only what the clip says.
func doll(b: Beast, clip: String, speed := 1.0) -> void:
	b.set_process(false)
	b._asleep = false                           # far beasts are hidden
	b.model.visible = true
	b.look.player.active = true
	b.look.player.play(clip, 0.12)
	b.look.player.speed_scale = speed


func attack(b: Boss, ph: int, i: int) -> void:
	b.hero = hero
	b.awake = true
	if b.phase != ph:
		b._place_phase(ph)
	b._atk_i = i
	b._atk = b.spec(ph, i)
	b._hit_done = false
	b._start_attack()


func guest(who: String, at: Vector3, yaw: float, aim := false) -> Hero:
	var g: Hero = world.story.guest(who, at, yaw)
	g._net.armed = true
	g._net.aim = aim
	g._net.cam = deg_to_rad(yaw) + PI
	g._net.pitch = 0.0
	g.armed = true
	return g


func once(done: Dictionary, k: String, when: bool) -> bool:
	if when and not done.has(k):
		done[k] = true
		return true
	return false


# ------------------------------------------------------------------ the clips
## The broken moon, then down to her before the first castle.
func c_moon() -> void:
	await enter_v("ring4")
	only([])
	hero.teleport(ground(Vector3(0.2, 0, 85.0)) + Vector3.UP * 0.05, 0)
	await wait(0.5)
	var p := hero.global_position
	await film("moon", 3.9, func(k, _t):
		var e := ease_io(k)
		bot.move = Vector2(0, 0.25)
		look(p + Vector3(-0.9, 1.1, -3.0), p + Vector3(-0.5, 1.0, -2.2), p + Vector3(5.0, 14.6, 30), p + Vector3(2.4, 9.4, 30), e, lerpf(21.0, 60.0, e)))


## The castle over the moat.
func c_castle() -> void:
	await enter_v("outside")
	only([])
	hero.teleport(ground(Vector3(-1.3, 0, 43.6)) + Vector3.UP * 0.05, 180)
	await wait(0.4)
	await film("castle", 3.4, func(k, _t):
		bot.move = Vector2(0, 0.3)
		look(Vector3(-1.5, 0.35, 48.2), Vector3(-1.2, 0.75, 46.6), Vector3(-4.2, 10.0, 0), Vector3(-4.2, 14.0, 0), ease_io(k), 70))


## The cat lies on the parapet, she walks past him into the night.
func c_bridge() -> void:
	await enter_v("outside")
	only([])
	world.felix.queue_free()
	world.felix = null
	var m: Node3D = world.pop.place_felix("FELIX_gate")
	var f := m.global_position
	m.rotation.y = deg_to_rad(12)
	hero.teleport(Vector3(-1.15, 0.2, 0.9), 0)
	await wait(0.8)
	(m.find_child("AnimationPlayer", true, false) as AnimationPlayer).play("lie")
	print("CAT ", f, " ", (m.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_list())
	lamp(0.9)
	await film("bridge", 3.3, func(k, _t):
		bot.move = Vector2(0, 0.17)
		var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap.current_animation != "lie":
			print("CATCLIP ", ap.current_animation)
			ap.play("lie")
		var c := f + Vector3(0.4, 0.42, 2.3).lerp(Vector3(0.36, 0.34, 1.95), ease_io(k))
		look(c, c, c + Vector3(0.2, -0.05, -3.2), c + Vector3(0.24, -0.05, -3.2), ease_io(k), 62))


## Real play: aim, slow time, one shot into the star.
func c_play() -> void:
	await enter_v("outside")
	var f := beasts("fox")
	only([f[0]])
	hero.teleport(ground(Vector3(27, 0, 52)) + Vector3.UP * 0.1, 135)
	put(f[0], hero.global_position + Vector3(2.7, 0, -2.9), -45)
	hero.camera.make_current()
	world.ui.visible = true
	for c in world.ui.root.get_children():
		if c != world.ui._cross and c is CanvasItem:
			c.visible = false
	world.ui._cross.scale = Vector2.ONE * 3.2      # to be seen on a phone
	await wait(0.2)
	var done := {}
	await film("play", 3.6, func(_k, t):
		for c in world.ui.root.get_children():
			if c != world.ui._cross and c is CanvasItem:
				c.modulate.a = 0.0
		bot.aim = t > 0.15 and t < 3.4
		var b: Beast = f[0]
		if not is_instance_valid(b) or b.state == Beast.DEAD:
			return
		aim_at(b.look.weak_position(), 0.12 if t < 1.0 else 0.5)
		if once(done, "fire", t > 1.6 and hero.target == b):
			print("FIRE play %.2f" % t)
			bot.press("fire"))
	world.ui.visible = false
	cam.make_current()


## She fires past the camera.
func c_shot() -> void:
	await enter_v("outside")
	only([])
	hero.teleport(ground(Vector3(4.5, 0, 36)) + Vector3.UP * 0.1, 20)
	bot.aim = true
	await wait(0.8)
	lamp(0.6)
	var done := {}
	await film("shot", 1.8, func(k, t):
		if once(done, "fire", t > 0.4):
			Game.s.ammo = "ammo_fire"
			bot.press("fire")
		var p := hero.global_position
		var f := hero.model.global_basis.z
		var r := hero.model.global_basis.x
		look(p + f * 2.7 + r * 0.75 + Vector3.UP * 1.0, p + f * 2.3 + r * 0.6 + Vector3.UP * 1.1, p + f * 0.3 + Vector3.UP * 1.36, p + f * 0.3 + Vector3.UP * 1.42, k, 52))


## The pack runs at the camera, the first one jumps.
func c_wolves() -> void:
	await enter_v("outside")
	var w := beasts("wolf")
	only(w)
	var c := ground(Vector3(6.4, 0, 53.0)) + Vector3.UP * 0.55
	hero.teleport(c + Vector3(0, 0, -3), 0)
	hero.model.visible = false
	for i in w.size():
		put(w[i], Vector3(6.4 + [0.1, -0.9, 1.0][i % 3], 0, 53.0 + [8.0, 9.6, 10.6][i % 3]), 180)
		doll(w[i], "run", 1.15)
		w[i].look.weak_glow = 1.0
	print("WOLVES ", w.map(func(b): return b.global_position), c)
	lamp(1.0, Color(0.8, 0.85, 1.0), Vector3(-0.6, 0.5, 0), 7.0)
	await film("wolves", 1.4, func(k, t):
		for i in w.size():
			var q: Vector3 = w[i].global_position - Vector3(0, 0, 6.4 / FPS)
			w[i].global_position = Vector3(q.x, c.y - 0.55, q.z)
			if i == 0 and t > 0.7:
				if w[i].look.player.current_animation == "run":
					w[i].look.player.play("jump", 0.08)
				w[i].global_position.y += 0.55 * sin(clampf((t - 0.7) / 0.6, 0, 1) * PI)
		look(c, c + Vector3(0, 0, 0.2), c + Vector3(0.05, 0.45, 6), c + Vector3(0.05, 0.5, 6), k, 60))


## A burst charge among the hares.
func c_burst() -> void:
	await enter_v("outside")
	var h := beasts("hare") + beasts("hedgehog")
	only(h)
	var o := Vector3(4.0, 0, 48.0)
	for i in h.size():
		put(h[i], o + Vector3(cos(i * 1.3), 0, sin(i * 1.3)) * 1.0, i * 70.0)
	hero.teleport(ground(Vector3(3.0, 0, 38.5)) + Vector3.UP * 0.1, 6)
	await wait(0.4)
	bot.aim = true
	Game.s.ammo = "ammo_burst"
	var done := {}
	var c := ground(o)
	await film("burst", 1.8, func(k, t):
		aim_at(c + Vector3.UP * 0.2, 0.7)
		if once(done, "fire", t > 0.35):
			bot.press("fire")
		look(c + Vector3(-0.6, 0.55, 3.3), c + Vector3(-0.4, 0.8, 3.0), c + Vector3(0.45, 0.75, -1), c + Vector3(0.45, 1.0, -1), k, 60))


## The Leshy pounds the ground.
func c_leshy() -> void:
	await enter_v("ring2")
	var b: Boss = world.boss()
	only([b])
	var p := b.global_position
	hero.teleport(p + Vector3(0, 0.3, -9.0), 0)
	hero.model.visible = false
	b._wake(hero)
	b._yaw = PI
	await wait(0.3)
	attack(b, 2, 0)
	lamp(1.2, Color(0.75, 0.85, 1.0), Vector3(-1.5, 1.0, 0), 9.0)
	await film("leshy", 2.2, func(k, _t):
		var q := b.global_position
		var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * Game.shake * 0.05
		look(q + Vector3(-1.2, 0.55, -5.4), q + Vector3(-0.5, 0.75, -4.7), q + Vector3(0, 2.1, 0) + j, q + Vector3(0, 1.9, 0) + j, ease_io(k), 62))


## Mother Mire comes up out of the swamp.
func c_mire() -> void:
	await enter_v("ring3")
	var b: Boss = world.boss()
	only([b])
	var p := b.global_position
	hero.teleport(p + Vector3(0, 0.6, -9.0), 0)
	hero.model.visible = false
	b._wake(hero)
	b._place_phase(2)
	b._yaw = PI
	await wait(0.2)
	b.set_process(false)
	b.look.weak_glow = 1.0
	b.look.player.play("rise", 0.0)
	b.look.player.seek(0.0, true)
	b.rotation.y = PI
	lamp(1.1, Color(0.6, 0.95, 0.8), Vector3(-1.5, 1.0, 0), 9.0)
	await film("mire", 2.2, func(k, t):
		if t > 1.75 and b.look.player.current_animation == "rise":
			b.look.player.play("roar", 0.15)
		look(p + Vector3(1.1, 0.7, -5.6), p + Vector3(0.4, 0.95, -4.6), p + Vector3(0, 1.9, 0), p + Vector3(0, 2.1, 0), ease_io(k), 62))


## The First Shooter takes aim: the red beam finds her.
func c_shooter() -> void:
	await enter_v("ring4")
	var b: Boss = world.boss()
	only([b])
	var p := b.global_position
	var q := ground(p + Vector3(0.7, 0, -7.5))
	hero.teleport(q + Vector3.UP * 0.05, 0)
	b._wake(hero)
	b._yaw = PI
	await wait(0.3)
	attack(b, 0, 0)
	lamp(0.7, Color(0.8, 0.85, 1.0), Vector3(-1, 0.6, 0), 8.0)
	await film("shooter", 1.7, func(k, _t):
		look(q + Vector3(-0.75, 1.0, -2.7), q + Vector3(-0.65, 1.15, -2.1), p + Vector3(0.7, 2.3, 0), p + Vector3(0.6, 2.0, 0), ease_io(k), 56))


## The same from near: the beam goes past the camera, then he fires.
func c_beam() -> void:
	await enter_v("ring4")
	var b: Boss = world.boss()
	only([b])
	var p := b.global_position
	hero.teleport(ground(p + Vector3(0.75, 0, -9.0)) + Vector3.UP * 0.05, 0)
	hero.model.visible = false
	b._wake(hero)
	b._yaw = PI
	await wait(0.3)
	attack(b, 0, 0)
	lamp(1.3, Color(0.85, 0.85, 1.0), Vector3(-0.8, 0.5, 0), 6.0)
	await film("beam", 2.6, func(k, _t):
		hero.model.visible = false
		var c := b.global_position
		look(c + Vector3(-0.55, 1.15, -3.0), c + Vector3(-0.35, 1.3, -2.3), c + Vector3(0.05, 1.45, 0), c + Vector3(0.05, 1.5, 0), ease_io(k), 50))


## The knight of the graves swings.
func c_knight() -> void:
	await enter_v("ring4")
	var b: Beast = beasts("knight")[0]
	only([b])
	var p := b.home
	put(b, p, 180)
	hero.teleport(ground(p + Vector3(0, 0, -7)) + Vector3.UP * 0.1, 0)
	hero.model.visible = false
	doll(b, "walk")
	lamp(0.9, Color(0.75, 0.82, 1.0), Vector3(-1, 0.6, 0), 7.0)
	var done := {}
	await film("knight", 1.8, func(k, t):
		if once(done, "a", t > 0.25):
			b.look.player.play("attack", 0.1)
		var q := b.global_position
		look(q + Vector3(-0.8, 0.5, -2.9), q + Vector3(-0.4, 0.7, -2.3), q + Vector3(0, 1.45, 0), q + Vector3(0, 1.35, 0), k, 60))


## Killed: his face.
func c_cat() -> void:
	await enter_v("bedroom")
	await world.go("bedroom", "MARK_respawn", "wake_after_death")
	hero.frozen = true
	hero.model.visible = false
	await wait(1.2)
	var f: Node3D = world.felix
	var d := f.global_basis.z
	var c := f.global_position + Vector3(0, 0.27, 0)
	lamp(0.35, Color(1.0, 0.85, 0.7), Vector3(-0.5, 0.35, 0), 3.0)
	await film("cat", 4.0, func(k, _t):
		look(c + d * 1.0 + Vector3(0.1, 0.16, 0.08), c + d * 0.62 + Vector3(0.04, 0.09, 0.04), c + Vector3(0, 0.03, 0), c + Vector3(0, 0.05, 0), ease_io(k), 48))


## The braziers of the great hall take fire.
func c_hall() -> void:
	await enter_v("hall", "selena", false, false)
	hero.teleport(Vector3(0, 0.05, 8.0), 180)
	await wait(0.3)
	var l := lamps("hall")
	var done := {}
	await film("hall", 2.4, func(k, t):
		bot.move = Vector2(0, 0.4)
		for i in 4:
			if once(done, str(i), t > 0.15 + i * 0.3):
				world.light(l[i])
				hero._hold = 0.0
		look(Vector3(-0.5, 0.9, 11.2), Vector3(0.0, 2.6, 11.4), Vector3(0, 3.0, -6), Vector3(0, 4.2, -9), ease_io(k), 78))


func c_forge() -> void:
	await enter_v("forge")
	hero.teleport(Vector3(0, 0.05, 0.75), 180)
	await wait(0.4)
	var st := {}
	for s in world.layout.stations:
		st[s.name] = s
	var done := {}
	await film("forge", 1.8, func(k, t):
		if once(done, "a", t > 0.1):
			world.crafted("cauldron", st.INT_station_cauldron, {}, false)
		if once(done, "b", t > 0.6):
			world.pop.trigger("station:INT_station_cauldron")
		look(Vector3(-2.2, 1.2, 3.3), Vector3(-1.6, 1.7, 2.7), Vector3(0.1, 1.6, -1.4), Vector3(0.1, 1.8, -1.6), ease_io(k), 76))


func c_greenhouse() -> void:
	await enter_v("greenhouse")
	hero.teleport(Vector3(-0.8, 0.05, -1.4), 200)
	await wait(0.4)
	await film("greenhouse", 1.8, func(k, _t):
		look(Vector3(-0.9, 1.0, 5.0), Vector3(0.2, 1.7, 4.2), Vector3(-0.35, 2.6, -3.0), Vector3(-0.2, 3.2, -3.0), ease_io(k), 80))


func c_library() -> void:
	await enter_v("library")
	hero.teleport(Vector3(0.9, 0.05, -1.0), 168)
	await wait(0.4)
	await film("library", 1.8, func(k, _t):
		look(Vector3(-0.8, 0.9, 4.4), Vector3(-0.6, 2.4, 4.7), Vector3(0.4, 1.9, -3.6), Vector3(0.6, 2.9, -3.6), ease_io(k), 80))


func c_observatory() -> void:
	await enter_v("observatory")
	hero.teleport(Vector3(0.75, 0.05, 0.9), 200)
	await wait(0.4)
	await film("observatory", 1.8, func(k, _t):
		look(Vector3(-0.75, 1.0, 3.7), Vector3(-0.35, 1.7, 3.5), Vector3(0.05, 2.3, -1.6), Vector3(0.1, 2.9, -1.6), ease_io(k), 82))


## Her moonlight into his raised sword.
func c_leo() -> void:
	await enter_v("outside", "leo")
	only([])
	var at := ground(Vector3(5.5, 0, 38.0))
	hero.teleport(at + Vector3.UP * 0.05, 0)
	var sis: HeroSelena = guest("selena", at + Vector3(-1.5, 0, -3.4), 23, true)
	await wait(0.8)
	lamp(0.7)
	var done := {}
	await film("leo", 2.2, func(k, t):
		bot.aim = t > 0.1 and t < 1.2
		if once(done, "s", t > 0.55):
			sis._show_shot()
			ShotFx.shot(world.level, sis.muzzle.global_position, hero.sword_spot(), "ammo_moon")
			(hero as HeroLeo).charge(20.0)
		var p := hero.global_position
		look(p + Vector3(1.0, 0.8, 2.9), p + Vector3(0.6, 1.0, 2.3), p + Vector3(-0.15, 1.25, 0), p + Vector3(-0.1, 1.4, 0), ease_io(k), 56))


## Three slashes with the glowing sword.
func c_combo() -> void:
	await enter_v("ring2", "leo")
	var b: Beast = beasts("stag")[0]
	only([b])
	var o := ground(Vector3(0, 0, 57))
	hero.teleport(o + Vector3(0, 0.1, -1.9), 0)
	put(b, o + Vector3(0, 0, 1.0), 180)
	b.b_name = "heavy"
	b.hp = 9.0
	hero.buffs["potion_moon"] = 30.0
	guest("selena", ground(o + Vector3(-1.9, 0, -3.6)), 25, true)
	await wait(0.3)
	b.set_process(false)
	lamp(0.7, Color(0.8, 0.86, 1.0), Vector3(-1, 0.6, 0), 7.0)
	var done := {}
	await film("combo", 2.2, func(k, t):
		for i in 3:
			if once(done, str(i), t > 0.05 + i * 0.36):
				bot.press("fire")
		if once(done, "die", t > 1.45):
			b.set_process(true)
			b.die(true)
		look(o + Vector3(3.0, 0.8, -1.2), o + Vector3(2.9, 1.0, 0.0), o + Vector3(0, 1.3, 0.05), o + Vector3(0, 1.2, 0.35), k, 68))


## Back to back, both ready.
func c_pair() -> void:
	await enter_v("ring4", "leo")
	only([])
	var at := ground(Vector3(0, 0, 90.0))
	hero.teleport(at + Vector3(0.48, 0.05, 0), 190)
	hero.buffs["potion_moon"] = 30.0
	guest("selena", at + Vector3(-0.45, 0, 0.05), 168, false)
	await wait(0.8)
	lamp(0.9)
	await film("pair", 2.2, func(k, _t):
		look(at + Vector3(0.0, 0.45, -3.3), at + Vector3(0.0, 0.75, -2.7), at + Vector3(0, 1.45, 0), at + Vector3(0, 1.5, 0), ease_io(k), 60))


## "Get away from her."
func c_face() -> void:
	await enter_v("mother")
	var b: Boss = world.boss()
	b.set_process(false)
	hero.teleport(Vector3(0, 0.05, 4.6), 180)
	hero.frozen = true
	hero.armed = true
	await wait(0.8)
	lamp(0.8, Color(1.0, 0.82, 0.7), Vector3(-0.6, 0.35, 0.1), 3.5)
	await film("face", 2.2, func(k, _t):
		var h: Vector3 = world.story.head(hero.model)
		look(h + Vector3(0.55, -0.02, -1.25), h + Vector3(0.38, 0.0, -0.98), h, h, ease_io(k), 38))


## The one who stands over the bed.
func c_darkness() -> void:
	await enter_v("mother")
	var b: Boss = world.boss()
	hero.teleport(Vector3(0, 0.05, 5.2), 180)
	hero.model.visible = false
	b._wake(hero)
	await wait(0.2)
	attack(b, 0, 1)
	lamp(0.9, Color(0.7, 0.75, 1.0), Vector3(-1.2, 0.8, 0), 9.0)
	await film("darkness", 2.4, func(k, _t):
		var d := b.global_position
		var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * Game.shake * 0.05
		look(d + Vector3(1.0, 0.5, 5.6), d + Vector3(0.4, 0.7, 4.3), d + Vector3(0, 2.35, 0) + j, d + Vector3(0, 2.3, 0) + j, ease_io(k), 60))


## The last shot goes straight into the picture.
func c_final() -> void:
	await enter_v("ring4")
	only([])
	hero.teleport(ground(Vector3(0, 0, 92)) + Vector3.UP * 0.1, 180)
	bot.aim = true
	await wait(0.9)
	lamp(0.7)
	var done := {}
	await film("final", 1.6, func(k, t):
		if once(done, "fire", t > 0.8):
			print("FIRE final %.2f" % t)
			Game.s.ammo = "ammo_moon"
			bot.press("fire")
		var m: Vector3 = hero.muzzle.global_position
		var f := hero.model.global_basis.z
		var r := hero.model.global_basis.x
		look(m + f * 0.95 + r * 0.12 + Vector3.UP * 0.05, m + f * 0.6 + r * 0.08 + Vector3.UP * 0.04, m - f * 1.0 + r * 0.02, m - f * 1.0 + r * 0.02, k, 52))


## Morning in the forest: the living animals.
func c_dawn() -> void:
	await enter_v("ring2", "selena", true)
	var keep := []
	print("DAWN ", world.beasts.map(func(b): return b.kind))
	for k in ["stag_day", "hare", "squirrel"]:
		keep += beasts(k)
	only(keep)
	var o := ground(Vector3(0, 0, 57))
	keep = keep.slice(0, 7)
	only(keep)
	for i in keep.size():
		put(keep[i], o + Vector3([0.5, -2.2, 2.6, -0.55, 0.45, 0.1, -1.0][i], 0, [3.6, 8.0, 9.5, 0.2, 0.7, -0.6, 1.3][i]), [130.0, 60.0, 250.0, 165.0, 215.0, 190.0, 120.0][i])
		keep[i]._pause()
	hero.teleport(o + Vector3(0, 0.1, -14), 0)
	hero.model.visible = false
	await wait(0.6)
	await film("dawn", 4.0, func(k, _t):
		look(o + Vector3(-1.0, 0.6, -3.6), o + Vector3(-0.3, 0.95, -3.0), o + Vector3(0.1, 1.0, 2.0), o + Vector3(0.1, 1.7, 3.0), ease_io(k), 62))


## She and the cat before the castle in the morning, a long shot for the title.
func c_home() -> void:
	await enter_v("outside", "selena", true)
	only([])
	var g := ground(Vector3(0.0, 0, 35.5))
	hero.teleport(g + Vector3(0.25, 0.05, 0), 183)
	var m: Node3D = world.felix
	m.set_process(false)
	m.global_position = ground(Vector3(-0.5, 0, 35.4))
	m.rotation.y = deg_to_rad(176)
	(m.find_child("AnimationPlayer", true, false) as AnimationPlayer).play("sit_idle")
	hero.cam_yaw = 0.0
	await wait(0.6)
	await film("home", 5.2, func(k, _t):
		look(g + Vector3(-0.1, 0.6, 2.8), g + Vector3(-0.1, 1.5, 5.4), g + Vector3(0, 2.6, -8), g + Vector3(0.0, 7.4, -12), ease_io(k), 70))
