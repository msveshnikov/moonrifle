extends Node
## Films the clips of the trailer: godot --fixed-fps 30 --path . res://tools/promo/promo.tscn -- --clips=hall,bear --out=/folder [--step=30]
## Every clip becomes <out>/<clip>/0001.jpg ... ; --step=30 saves every 30th frame only, to look at the staging. See make.py for the edit.

const FPS := 30.0

var world: Node3D
var cam: Camera3D
var hero: Hero
var bot: HeroInput
var out := ""
var every := 1


func _ready() -> void:
	Game.save_enabled = false
	out = Game.flags.get("out", ProjectSettings.globalize_path("res://renders/promo"))
	every = int(Game.flags.get("step", 1))
	seed(7)
	world = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(world)
	run.call_deferred()


func run() -> void:
	for n in str(Game.flags.clips).split(","):
		var t0 := Time.get_ticks_msec()
		await call("c_" + n)
		print("PROMO %s %d s" % [n, (Time.get_ticks_msec() - t0) / 1000])
	get_tree().quit()


# ------------------------------------------------------------------ helpers
## A fresh world with the given lamps, she is driven by the script and nothing of the interface is seen.
func enter(level: String, lit := [], dawn := false) -> void:
	Game.s = Game.fresh()
	Game.s.intro = true
	Game.s.ring1 = dawn
	Game.s.visited = {level: true}
	Game.s.doors = {"INT_door_greenhouse": true, "INT_door_library": true}
	Game.s.items = {"ammo_moon": 12, "ammo_fire": 8, "ammo_burst": 6}
	for l in lit:
		Game.s.lit.get_or_add(level, {})[l] = true
	await world.start(level, "MARK_spawn")
	world.ui.visible = false
	hero = world.hero
	hero.input.queue_free()
	bot = HeroInput.new()
	hero.input = bot
	hero.add_child(bot)
	hero.invulnerable = 1000.0
	if not cam:
		cam = Camera3D.new()
		cam.far = 260.0
		cam.near = 0.05
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		add_child(cam)
	cam.make_current()
	await wait(0.6)


func wait(s: float) -> void:
	for i in ceili(s * FPS):
		await get_tree().process_frame


## Runs `f(k, t)` before every frame (k 0..1, t seconds) and saves the pictures.
func film(clip: String, secs: float, f: Callable) -> void:
	var dir := "%s/%s" % [out, clip]
	DirAccess.make_dir_recursive_absolute(dir)
	var n := roundi(secs * FPS)
	for i in n:
		await get_tree().process_frame
		f.call(float(i) / (n - 1), i / FPS)
		if i % every == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%04d.jpg" % [dir, i + 1], 0.95)


func ease_io(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


func look(a: Vector3, b: Vector3, ta: Vector3, tb: Vector3, k: float, fov := 70.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(a.lerp(b, k), ta.lerp(tb, k))


func beasts(kind: String) -> Array:
	return world.beasts.filter(func(b): return is_instance_valid(b) and b.kind == kind and b.state != Beast.DEAD)


func only(keep: Array) -> void:
	for b in world.beasts.duplicate():
		if not b in keep:
			world.beasts.erase(b)
			b.queue_free()


func put(b: Beast, p: Vector3, yaw: float) -> void:
	b.global_position = ground(p)
	b.home = b.global_position
	b._yaw = deg_to_rad(yaw)
	b.rotation.y = b._yaw


func ground(p: Vector3) -> Vector3:
	var h: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN * 10.0, 1))
	return h.position if h else p


func aim_at(p: Vector3, k := 0.6) -> void:
	var d := (p - hero.camera.global_position).normalized()
	hero.cam_yaw = lerp_angle(hero.cam_yaw, atan2(-d.x, -d.z), k)
	hero.cam_pitch = lerpf(hero.cam_pitch, asin(clampf(d.y, -1, 1)), k)


func lamps(level: String) -> Array:
	return LevelBuilder.load_layout(level).lights.map(func(l): return l.name)


# ------------------------------------------------------------------ the clips
## The castle over the moat, from the edge of the forest.
func c_castle() -> void:
	await enter("outside")
	only([])
	hero.teleport(Vector3(0, 0.6, 6), 0)
	await film("castle", 4.6, func(k, _t):
		look(Vector3(-3.4, 1.3, 53), Vector3(0.6, 4.6, 40), Vector3(1.5, 9.0, 0), Vector3(0.6, 14.0, 0), ease_io(k), 78))


## Felix on the bed, she stands at the window.
func c_cat() -> void:
	await enter("bedroom")
	world.felix.queue_free()
	world.felix = null
	var m: Node3D = world.pop.place_felix("FELIX_bed")
	(m.find_child("AnimationPlayer", true, false) as AnimationPlayer).play("lie")
	hero.teleport(Vector3(1.5, 0.05, -1.9), 160)
	await wait(0.8)
	var c := LevelBuilder.v3(world.pop.post("FELIX_bed").pos) + Vector3(0.1, 0.22, 0)
	await film("cat", 4.6, func(k, _t):
		look(c + Vector3(2.5, 0.75, 1.55), c + Vector3(1.0, 0.22, 0.5), c + Vector3(0.5, 0.35, -0.3), c, ease_io(k), 62))


## She walks into the great hall and the braziers take fire one after another.
func c_hall() -> void:
	await enter("hall")
	world.felix.global_position = Vector3(1.6, 0, 6.4)
	hero.teleport(Vector3(0, 0.05, 11.0), 180)
	await wait(0.3)
	var l := lamps("hall")
	var done := {}
	await film("hall", 5.6, func(k, t):
		bot.move = Vector2(0, 0.4)
		for i in 4:
			if t > 0.7 + i * 0.55 and not done.has(i):
				done[i] = true
				world.light(l[i])
				hero._hold = 0.0
		look(Vector3(-0.9, 1.0, 13.8), Vector3(0.0, 6.2, 9.5), Vector3(0, 2.6, -6), Vector3(0, 3.0, -9), ease_io(k), 76))


## The cauldron answers her spell.
func c_forge() -> void:
	await enter("forge", lamps("forge"))
	hero.teleport(Vector3(0, 0.05, 0.75), 180)
	await wait(0.4)
	var st := {}
	for s in world.layout.stations:
		st[s.name] = s
	var done := {}
	await film("forge", 2.8, func(k, t):
		if t > 0.25 and not done.has(1):
			done[1] = true
			world.crafted("cauldron", st.INT_station_cauldron, {}, false)
		if t > 1.4 and not done.has(2):
			done[2] = true
			world.pop.trigger("station:INT_station_cauldron")
		look(Vector3(-3.4, 1.7, 3.6), Vector3(-2.2, 2.3, 2.4), Vector3(0.6, 1.2, -1.4), Vector3(0.4, 1.4, -1.6), ease_io(k), 74))


## The greenhouse wakes up.
func c_greenhouse() -> void:
	var l := lamps("greenhouse")
	await enter("greenhouse", l.slice(0, l.size() - 1))
	hero.teleport(Vector3(-0.8, 0.05, -2.9), 180)
	await wait(0.4)
	var done := {}
	await film("greenhouse", 3.2, func(k, t):
		if t > 0.35 and not done.has(1):
			done[1] = true
			world.light(l[-1])
		look(Vector3(-1.8, 1.2, 5.6), Vector3(0.6, 2.9, 4.4), Vector3(-0.35, 2.0, -3.0), Vector3(-0.2, 2.4, -3.0), ease_io(k), 86))


## Down through the three floors of the library.
func c_library() -> void:
	var l := lamps("library")
	await enter("library", l)
	hero.teleport(Vector3(1.54, 0.05, -1.5), 168)
	await wait(0.4)
	await film("library", 3.8, func(k, _t):
		var e := ease_io(k)
		look(Vector3(-0.4, 7.3, 3.2), Vector3(-1.0, 1.9, 4.5), Vector3(-2.4, 1.5, -3.4), Vector3(0.7, 2.0, -3.6), e, 86))


## Over the bridge into the night.
func c_bridge() -> void:
	await enter("outside")
	hero.teleport(Vector3(0, 0.6, 7.0), 0)
	await wait(0.4)
	await film("bridge", 3.0, func(k, _t):
		bot.move = Vector2(0, 1)
		var p := hero.global_position
		look(p + Vector3(1.6, 0.7, 3.6), p + Vector3(-0.9, 1.5, 4.0), p + Vector3(0, 1.3, 0), p + Vector3(0, 1.5, -2), k, 74))


## Red eyes between the trees: the pack comes.
func c_wolves() -> void:
	await enter("outside")
	var w := beasts("wolf")
	only(w)
	var o := Vector3(-30, 0, 57)
	hero.teleport(ground(o) + Vector3.UP * 0.1, -40)
	hero.model.visible = false
	for i in w.size():
		put(w[i], o + Vector3([-6.0, -9.5, -3.5][i], 0, [8.0, 6.0, 10.5][i]), 140)
	var c := ground(o) + Vector3(-0.3, 0.55, 0.6)
	for b in w:
		b.hear(hero.global_position, 40.0)
	await film("wolves", 2.4, func(k, _t):
		look(c, c + Vector3(-0.5, 0.05, 0.6), o + Vector3(-6, 1.0, 8), o + Vector3(-6, 0.9, 8), k, 50))


## Real play with the interface: aim, slow time, one shot into the star.
func c_play() -> void:
	await enter("outside")
	var f := beasts("fox")
	only([f[0], f[1]])
	hero.teleport(ground(Vector3(27, 0, 52)) + Vector3.UP * 0.1, 135)
	put(f[0], hero.global_position + Vector3(6.0, 0, -6.0), -45)
	put(f[1], hero.global_position + Vector3(9.5, 0, -4.0), -60)
	hero.camera.make_current()
	world.ui.visible = true
	world.ui._quest.get_parent().visible = false
	world.ui._speech.get_parent().visible = false
	world.ui._toasts.visible = false
	world.ui._banner.visible = false
	world.ui.marker.set_process(false)
	world.ui.marker.visible = false
	await wait(0.2)
	var st := {"n": 0}
	await film("play", 4.6, func(_k, t):
		if t < 0.5:
			bot.move = Vector2(0, 1)
			return
		bot.move = Vector2.ZERO
		bot.aim = t < 3.9
		var b: Beast = f[0] if is_instance_valid(f[0]) and f[0].state != Beast.DEAD else (f[1] if is_instance_valid(f[1]) else null)
		if b == null or b.state == Beast.DEAD:
			return
		aim_at(b.look.weak_position(), 0.16 if t < 1.5 else 0.5)
		if hero.aim_blend > 0.95 and hero.target == b and hero.shot_t <= 0.0 and t > 1.7:
			bot.press("fire"))
	cam.make_current()


## She fires past the camera.
func c_shot() -> void:
	await enter("outside")
	only([])
	hero.teleport(ground(Vector3(4.5, 0, 36)) + Vector3.UP * 0.1, 20)
	bot.aim = true
	await wait(0.8)
	var done := {}
	await film("shot", 1.6, func(k, t):
		if t > 0.55 and not done.has(1):
			done[1] = true
			Game.s.ammo = "ammo_fire"
			bot.press("fire")
		var p := hero.global_position
		var f := hero.model.global_basis.z
		var r := hero.model.global_basis.x
		look(p + f * 2.3 + r * 1.15 + Vector3.UP * 1.25, p + f * 1.9 + r * 0.95 + Vector3.UP * 1.35, p + Vector3.UP * 1.4, p + Vector3.UP * 1.45, k, 58))


## A burst charge among the hares.
func c_burst() -> void:
	await enter("outside")
	var h := beasts("hare") + beasts("hedgehog")
	only(h)
	var o := Vector3(4.0, 0, 48.0)
	for i in h.size():
		put(h[i], o + Vector3(cos(i * 1.3), 0, sin(i * 1.3)) * 1.5, i * 70.0)
	hero.teleport(ground(Vector3(3.0, 0, 38.5)) + Vector3.UP * 0.1, 6)
	await wait(0.4)
	bot.aim = true
	Game.s.ammo = "ammo_burst"
	var st := {"n": 0}
	var c := ground(o)
	await film("burst", 2.0, func(k, t):
		aim_at(c + Vector3.UP * 0.2, 0.7)
		if t > 0.45 and st.n == 0:
			st.n = 1
			bot.press("fire")
		look(c + Vector3(-3.4, 0.9, 4.4), c + Vector3(-2.6, 1.2, 4.2), c + Vector3(0, 0.8, -1), c + Vector3(0, 1.0, -1), k, 70))


## A boar runs at her, the shove throws it back.
func c_boar() -> void:
	await enter("outside")
	var b: Beast = beasts("boar")[0]
	only([b])
	hero.teleport(ground(Vector3(-2, 0, 44)) + Vector3.UP * 0.1, 0)
	put(b, hero.global_position + Vector3(0.4, 0, 8.5), 180)
	await wait(0.2)
	b.hero = hero
	b._go(Beast.CHARGE, 5.0)
	b._dir = Vector3(-0.05, 0, -1).normalized()
	var st := {"n": 0}
	await film("boar", 2.2, func(k, _t):
		hero.cam_yaw = PI
		if st.n == 0 and b.global_position.distance_to(hero.global_position) < 3.0:
			st.n = 1
			bot.press("shove")
		var p := hero.global_position
		look(p + Vector3(-1.7, 0.8, -1.5), p + Vector3(-2.1, 0.9, -0.9), p + Vector3(0.1, 0.8, 2.6), p + Vector3(0.2, 0.8, 3.0), k, 72))


## Killed: she comes to beside the bed, and he has seen it before.
func c_again() -> void:
	await enter("bedroom")
	await world.go("bedroom", "MARK_respawn", "wake_after_death")
	hero.frozen = true
	hero.model.visible = false                    # she would stand before the camera
	await wait(1.2)
	var f: Node3D = world.felix
	var d := f.global_basis.z
	var c := f.global_position + Vector3(0, 0.27, 0)
	await film("again", 2.0, func(k, _t):
		look(c + d * 0.9 + Vector3(0.08, 0.16, 0.08), c + d * 0.68 + Vector3(0.05, 0.1, 0.05), c + Vector3(0, 0.02, 0), c + Vector3(0, 0.04, 0), k, 58))


## The bear stands up, roars, and one shot ends it.
func c_bear() -> void:
	await enter("outside")
	var b: Beast = beasts("bear")[0]
	only([b])
	var o := b.home
	hero.teleport(o + Vector3(-1.0, 0.8, -7.0), 8)
	hero.model.visible = false
	await wait(0.3)
	b.hero = hero
	b._yaw = PI
	b._start_roar()
	var st := {"n": 0}
	await film("bear", 3.4, func(k, t):
		var p := b.global_position
		if t > 2.75 and st.n == 0:
			st.n = 1
			ShotFx.shot(world.level, p + Vector3(-1.4, 1.2, -5.5), b.look.weak_position(), "ammo_moon")
			ShotFx.impact(world.level, b.look.weak_position(), "ammo_moon", true)
			b.die(true)
		look(p + Vector3(-1.7, 0.45, -4.2), p + Vector3(-0.8, 0.6, -3.1), p + Vector3(0, 1.5, 0), p + Vector3(0, 1.6, 0), ease_io(k), 68))


## Dawn: the beasts graze.
func c_dawn() -> void:
	await enter("outside", [], true)
	var keep := []
	for k in ["hare", "fox", "squirrel"]:
		keep += beasts(k)
	only(keep)
	var o := Vector3(3.0, 0, 46.0)
	for i in keep.size():
		put(keep[i], o + Vector3([-1.2, 1.6, 0.4, 2.6, -2.6, 3.4, -0.4, 1.0][i % 8], 0, [0.4, 1.6, 3.0, -0.6, 2.6, 3.4, 5.0, 6.4][i % 8]), 160.0 + i * 35.0)
		keep[i]._pause()
	hero.teleport(Vector3(0, 0.6, 6), 0)
	await wait(0.5)
	var c := ground(o)
	await film("dawn", 3.8, func(k, _t):
		look(c + Vector3(-1.2, 0.75, -3.5), c + Vector3(0.4, 1.0, -3.8), c + Vector3(0.6, 0.6, 2.0), c + Vector3(0.6, 1.3, 3.0), ease_io(k), 72))


## She and the cat look at the castle in the morning.
func c_home() -> void:
	await enter("outside", [], true)
	only([])
	var g := ground(Vector3(0.3, 0, 35.5))
	hero.teleport(g + Vector3.UP * 0.05, 183)
	var m: Node3D = world.felix
	m.set_process(false)
	m.global_position = ground(Vector3(-0.65, 0, 35.3))
	m.rotation.y = deg_to_rad(176)
	(m.find_child("AnimationPlayer", true, false) as AnimationPlayer).play("sit_idle")
	hero.cam_yaw = 0.0
	await wait(0.6)
	await film("home", 4.0, func(k, _t):
		look(g + Vector3(-0.4, 0.75, 3.0), g + Vector3(-0.3, 1.9, 5.2), g + Vector3(0, 2.6, -8), g + Vector3(0.2, 5.6, -12), ease_io(k), 74))
