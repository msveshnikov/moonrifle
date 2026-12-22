extends Node
## --duel=<beast>:<what> [--hero=leo]: puts the hero before one beast, plays a move and saves every frame, to look at the timing of a fight.
## what: combo | heavy | lunge | parry | block | break | dodge | fight | walk | death | pair. Pictures: renders/duel/<beast>_<what>/NNN.png, see tools/duel.sh.

var world: Node3D
var bot: HeroInput
var hero: HeroLeo
var beast: Beast
var _dir := ""
var _n := 0
var _t := 0.0
var _on := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run.call_deferred()


func wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await get_tree().process_frame
		t += get_process_delta_time()


func run() -> void:
	var a := str(Game.flags.duel).split(":")
	var what: String = a[1] if a.size() > 1 else "combo"
	_dir = ProjectSettings.globalize_path("res://renders/duel/%s_%s/" % [a[0], what])
	DirAccess.make_dir_recursive_absolute(_dir)
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + f)
	seed(3)
	Game.s = Game.fresh()
	Game.s.intro = true
	await world.start("outside", "MARK_spawn")
	hero = world.hero
	hero.input.queue_free()
	bot = HeroInput.new()
	hero.input = bot
	hero.add_child(bot)
	for b in world.beasts.duplicate():
		if beast == null and b.kind == a[0]:
			beast = b
		else:
			b.process_mode = Node.PROCESS_MODE_DISABLED
			b.visible = false
			b.remove_from_group("beasts")
	var far := {"lunge": 6.0, "fight": 9.0, "walk": 9.0, "parry": 0.8, "block": 0.8, "break": 0.8, "dodge": 0.8}.get(what, 2.1) as float
	var spot := Vector3(4.5, 1.2, 36.0) if what in ["stats", "pair"] else Vector3(3.0, 1.2, 46.0)      # the numbers need a place without rocks
	beast.home = spot
	beast.global_position = spot
	beast._yaw = PI
	hero.teleport(spot + Vector3(0, 0, -far - beast.reach()), 0)
	hero.cam_yaw = PI + float(Game.flags.get("side", "0")) * PI / 180.0
	hero.cam_pitch = -0.18
	world.ui.root.visible = Game.flags.has("hud")
	if Game.flags.has("bright"):
		LevelBuilder.apply_preset(world.level, "dawn")
	if what == "stats":
		await wait(1.5)
		spot = beast.global_position
		await _stats(spot)
		get_tree().quit()
		return
	await wait(0.6)
	hero.global_position.y = beast.global_position.y
	_on = true
	match what:
		"combo":
			beast.b_name = "heavy"
			for i in 3:
				bot.press("fire")
				await wait(0.33)
			await wait(1.2)
		"heavy":
			bot.press("heavy")
			await wait(2.6)
		"lunge":
			bot.sprint = true
			var cb := Basis(Vector3.UP, hero.cam_yaw)      # at the beast, however the camera is turned
			var to := (beast.global_position - hero.global_position).normalized()
			bot.move = Vector2(to.dot(cb.x), -to.dot(cb.z)).normalized()
			await wait(0.45)
			bot.press("fire")
			await wait(0.3)
			bot.move = Vector2.ZERO
			bot.sprint = false
			await wait(1.0)
		"parry", "block", "break", "dodge":
			beast.hero = hero
			beast._attack()
			beast._next = Beast.RETREAT
			var t0 := float(beast.info.clips.attack.hit_window[0])
			if what == "break":
				hero.stamina = 6.0
			await wait(t0 - {"parry": 0.12, "dodge": 0.1}.get(what, 0.36))
			if what == "dodge":
				bot.move = Vector2(1, 0)
				bot.press("dodge")
				await wait(0.1)
				bot.move = Vector2.ZERO
				await wait(1.0)
			else:
				bot.aim = true
				await wait(0.45)
				bot.aim = false
				if what == "parry":
					bot.press("fire")
				await wait(1.3)
		"pair":                                # a portrait of the two, for renders/previews; the bot holds still
			beast.visible = false
			var sis := Hero.make("selena")
			sis.puppet = true
			world.add_child(sis)
			sis.armed = true
			hero.teleport(Vector3(5.5, beast.global_position.y + 0.3, 37.0), 0)
			await wait(0.7)
			hero.model.rotation.y = 0.18
			sis.model.rotation.y = -0.2
			sis.global_position = hero.global_position + Vector3(-0.98, 0, 0.05)
			hero.set_process(false)
			var cam := Camera3D.new()
			world.add_child(cam)
			cam.fov = 26.0
			var mid := hero.global_position + Vector3(-0.49, 0.98, 0)
			cam.look_at_from_position(mid + Vector3(0.0, 0.25, 5.4), mid)
			cam.make_current()
			await wait(0.6)
			hero.set_process(true)
			hero.set("armed", false)
			hero.weapon.reparent(hero._back, false)
			hero.model.rotation.y = 0.3
			await wait(0.5)
			cam.fov = 9.0
			var face := hero.global_position + Vector3(0, 1.6, 0)
			cam.look_at_from_position(face + Vector3(0.5, 0.05, 4.0), face)
			await wait(0.4)
		"death":
			hero.hurt(999.0, beast.global_position)
			await wait(1.9)
		"walk":
			for m in [Vector2(0, 0.3), Vector2(0, 1), Vector2(1, 0), Vector2(0, -1)]:
				bot.move = m
				await wait(0.7)
		"fight":
			var brain: RefCounted = load("res://scripts/duel_brain.gd").new()
			brain.hero = hero
			brain.bot = bot
			var t := 0.0
			while t < 14.0 and is_instance_valid(beast) and beast.state != Beast.DEAD:
				brain.step(beast, get_process_delta_time())
				await get_tree().process_frame
				t += get_process_delta_time()
			bot.clear()
			await wait(1.0)
	get_tree().quit()


## Without pictures: how often each cut meets the body and the weak spot of a beast that stands and looks at him.
func _stats(spot: Vector3) -> void:
	hero.struck.disconnect(world._on_struck)
	var got := {"weak": 0, "body": 0}
	hero.struck.connect(func(_b: Beast, h: Dictionary): got["weak" if h.weak else "body"] += 1)
	for open in [false, true]:
		for a in HeroLeo.ATTACKS:
			got.weak = 0
			got.body = 0
			for i in 24:
				beast._pause()
				beast._for = 99.0
				beast.hero = null
				beast.state = Beast.STAGGER
				beast.open_t = 9.0 if open else 0.0
				beast.global_position = spot
				var r := beast.reach() + (randf_range(2.5, 4.0) if a == "lunge" else randf_range(0.7, 2.6))
				var w := randf() * TAU
				beast._yaw = w + randf_range(-0.7, 0.7)
				hero._end()
				hero.stamina = 100.0
				hero.teleport(spot + Vector3(sin(w), 0, cos(w)) * r, rad_to_deg(w) + 180.0)
				hero.global_position.y += 0.05
				hero.cam_yaw += randf_range(-0.4, 0.4)
				await wait(0.15)
				hero._attack(a)
				await wait(0.95)
			print("DUEL %-9s %-8s %s  body %2d  weak %2d  miss %2d" % [beast.kind, a, "open  " if open else "closed", got.body, got.weak, 24 - got.body - got.weak])


func _process(_dt: float) -> void:
	if not _on:
		return
	_n += 1
	var every := int(Game.flags.get("every", "1"))
	if _n % every:
		return
	var n := _n
	var note := "%s %.2f  b%d %.2f st%d" % [hero.act, hero.act_t, beast.state if is_instance_valid(beast) else -1, beast.hp if is_instance_valid(beast) else 0.0, int(hero.stamina)]
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_dir + "%03d.jpg" % n, 0.9)
	print("DUEL %03d %s" % [n, note])
