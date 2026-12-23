class_name Story
extends CanvasLayer
## Short scenes played by the models of the level: a camera of their own, black bars, words. world.story.play("finale").
##   next line: interact, jump, fire, a tap       the whole scene: Escape, B, the button "Skip"
## Words: say(key) takes assets/data/texts.json[key] = {who, ru, en}; <key>_pair is said when two play, <key>_leo when Leo goes alone.
## A line with a recording in assets/audio/voice/<lang>/<key>.mp3 is spoken. A scene never stops the world: with two players each side plays
## its own copy, whoever skips it is free at once. Everything a scene changes must also be right after a skip: waits return at once then.
## In tests scenes are skipped from the start; --scenes plays them.

signal over(id: String)

const BARS := 0.105                        ## height of a black bar, part of the screen
const NAMES := {"felix": "felix", "selena": "name_selena", "leo": "name_leo", "mother": "name_mother", "darkness": "name_darkness", "shooter": "name_shooter"}
const COLORS := {"felix": Color(0.95, 0.78, 0.45), "selena": Color(1.0, 0.5, 0.45), "leo": Color(0.55, 0.72, 1.0), "mother": Color(1.0, 0.86, 0.7),
	"darkness": Color(0.72, 0.55, 1.0), "shooter": Color(0.6, 0.8, 1.0)}

var world: Node3D
var playing := false
var id := ""
var lines := []                            ## keys that were said, for the tests
var cam: Camera3D

var _skip := false
var _next := false
var _t := 0.0                              ## since the scene began
var _said := 0.0                           ## since the line began
var _guests := {}                          ## who -> Hero that is no player here: the brother or sister who comes home
var _things: Array[Node] = []
var _root: Control
var _top: ColorRect
var _low: ColorRect
var _text: Label
var _who: Label
var _black: ColorRect
var _button: Button
var _lamp: OmniLight3D
var _glide: Tween
var _roll: Control


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_black = ColorRect.new()
	_black.color = Color(0.01, 0.01, 0.025, 0.0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)
	for i in 2:
		var r := ColorRect.new()
		r.color = Color(0.0, 0.0, 0.0, 0.94)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_right = 1.0
		_root.add_child(r)
		if i == 0:
			_top = r
		else:
			_low = r
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_bottom = -18
	v.offset_top = -18
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	_root.add_child(v)
	_who = UiKit.shadowed(UiKit.label("", 21, UiKit.GOLD, "title"))
	_text = UiKit.shadowed(UiKit.label("", 27, UiKit.TEXT))
	for l: Label in [_who, _text]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 860
	_button = UiKit.button("", func(): _skip = true, 19)
	_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_button.offset_right = -24
	_button.offset_left = -24
	_button.offset_top = 14
	_button.focus_mode = Control.FOCUS_NONE
	_root.add_child(_button)
	_root.visible = false


static func shown() -> bool:
	for f in ["autotest", "rings", "coop", "duel", "tour"]:
		if Game.flags.has(f):
			return Game.flags.has("scenes")
	return true


# ------------------------------------------------------------------ begin and end
func play(what: String) -> void:
	if playing or not world.hero or not world.level or not has_method("_" + what):
		return
	playing = true
	id = what
	lines.clear()
	_skip = not shown()
	_next = false
	_t = 0.0
	var h: Hero = world.hero
	h.frozen = true
	h.invulnerable = 60.0
	h.aiming = false
	if h.input:
		h.input.clear()
	Engine.time_scale = 1.0
	world.ui.cinema(true)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 260.0
	world.level.add_child(cam)
	cam.global_transform = h.camera.global_transform
	cam.fov = h.camera.fov
	cam.make_current()
	_lamp = OmniLight3D.new()                      # a lamp beside the camera, so that a face is never a black shape
	_lamp.omni_range = 4.5
	_lamp.light_energy = 0.0
	_lamp.light_specular = 0.2
	cam.add_child(_lamp)
	_lamp.position = Vector3(-0.7, 0.5, 0.1)
	_button.text = Tx.t("skip") if Game.touch else "%s — %s" % [Game.key_label("pause"), Tx.t("skip")]
	_root.visible = true
	_words("", "")
	_black.color.a = 0.0
	if Game.touch or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_button.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	await call("_" + what)
	_end()


func _end() -> void:
	if not playing:
		return
	if _glide:
		_glide.kill()
	for g in _guests.values():
		if is_instance_valid(g):
			g.queue_free()
	_guests.clear()
	for n in _things:
		if is_instance_valid(n):
			n.queue_free()
	_things.clear()
	if _roll:
		_roll.queue_free()
		_roll = null
	if is_instance_valid(cam):
		cam.queue_free()
	Sfx.hush()
	_root.visible = false
	playing = false
	world.ui.cinema(false)
	var h: Hero = world.hero
	if h and is_instance_valid(h):
		if h.input:
			h.input.clear()
		h.frozen = false
		h.invulnerable = 2.0
		h.camera.make_current()
	Game.s.said["scene_" + id] = true
	over.emit(id)


func skip() -> void:
	_skip = true


func _input(e: InputEvent) -> void:
	if not playing or world.menus.is_open():
		return
	if e is InputEventMouseMotion:
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		if _t > 0.4:
			_skip = true
		get_viewport().set_input_as_handled()
		return
	var tap: bool = e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed
	if tap and _button.mouse_filter == Control.MOUSE_FILTER_STOP and _button.get_global_rect().grow(8.0).has_point(e.position):
		return                                        # the button gets it
	if tap or e.is_action_pressed("interact") or e.is_action_pressed("jump") or e.is_action_pressed("fire") or e.is_action_pressed("ui_accept"):
		if _said > 0.5:
			_next = true
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not playing:
		return
	_t += dt
	_said += dt
	var h := _root.size.y * BARS * clampf(_t * 2.5, 0.0, 1.0)
	_top.size = Vector2(_root.size.x, h)
	_low.position = Vector2(0, _root.size.y - h)
	_low.size = Vector2(_root.size.x, h)
	if _roll and _roll.visible:
		_roll.position.y -= dt * float(_roll.get_meta("speed"))


# ------------------------------------------------------------------ the words of the director
func pause(seconds: float) -> void:
	_next = false
	var t := 0.0
	while t < seconds and not _skip and not _next and playing:
		await get_tree().process_frame
		t += get_process_delta_time()


func black(on: bool, seconds := 0.45) -> void:
	if _skip:
		_black.color.a = 1.0 if on else 0.0
		return
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0 if on else 0.0, seconds)
	await tw.finished


## A cut to this view; with to_* the camera glides there.
func shot(from: Vector3, at: Vector3, fov := 50.0, to_from := Vector3.INF, to_at := Vector3.INF, seconds := 6.0, light := 0.0, tint := Color(1.0, 0.9, 0.78)) -> void:
	if not is_instance_valid(cam):
		return
	if _glide:
		_glide.kill()
	_view(0.0, from, at, from, at)
	cam.fov = fov
	_lamp.light_energy = light
	_lamp.light_color = tint
	if to_from != Vector3.INF:
		var b := at if to_at == Vector3.INF else to_at
		_glide = create_tween()
		_glide.tween_method(_view.bind(from, at, to_from, b), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _view(k: float, a: Vector3, at: Vector3, b: Vector3, bt: Vector3) -> void:
	if is_instance_valid(cam):
		cam.look_at_from_position(a.lerp(b, k), at.lerp(bt, k))


static func head(n: Node3D) -> Vector3:
	for sk: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
		var i := maxi(sk.find_bone("Head"), sk.find_bone("head"))
		if i >= 0:
			return sk.global_transform * sk.get_bone_global_pose(i).origin + Vector3.UP * 0.06
	return n.global_position + Vector3.UP * 1.5


## Close on a face, from `side` degrees off the front; the first side with a free view is taken.
func face(n: Node3D, side := 28.0, dist := 1.5, fov := 36.0, light := 0.55, tint := Color(1.0, 0.9, 0.78)) -> void:
	if not is_instance_valid(n):
		return
	var body: Node3D = n.model if n is Hero else n
	var h := head(body)
	var front := body.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var space := world.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var best := h + front.rotated(Vector3.UP, deg_to_rad(side)) * dist
	for a in [side, -side, side * 2.0, -side * 2.0, 0.0, side * 3.0, -side * 3.0]:
		var p: Vector3 = h + front.rotated(Vector3.UP, deg_to_rad(a)) * dist + Vector3.UP * 0.02
		var q := PhysicsRayQueryParameters3D.create(h, p + (p - h).normalized() * 0.25, Hero.LAYER_WORLD)
		if space.intersect_ray(q).is_empty():
			best = p
			break
	shot(best, h, fov, best.lerp(h, 0.12), h, 6.0, light, tint)


## The cat, seen from `deg` degrees off his front.
func cat(deg: float, dist := 1.15, up := 0.16, light := 0.6) -> void:
	if not world.felix:
		return
	var h := head(world.felix) - Vector3.UP * 0.05
	var d: Vector3 = world.felix.global_basis.z.rotated(Vector3.UP, deg_to_rad(deg))
	shot(h + d * dist + Vector3.UP * up, h, 34.0, h + d * dist * 0.93 + Vector3.UP * up, h, 6.0, light)


func key(k: String) -> String:
	if Game.paired and Tx.has(k + "_pair"):
		return k + "_pair"
	if Game.hero_id == "leo" and not Game.paired and Tx.has(k + "_leo"):
		return k + "_leo"
	return k


## Says a line and waits until it is over or the player goes on.
func say(k: String) -> void:
	k = key(k)
	var e := Tx.entry(k)
	if e.is_empty():
		return
	lines.append(k)
	if _skip or not playing:
		return
	_words(str(e.who), str(e.get(Game.lang(), e.en)))
	_said = 0.0
	var secs := clampf(1.7 + _text.text.length() * 0.062, 2.4, 9.0)
	var spoken := Sfx.voice(k)
	if spoken > 0.0:
		secs = spoken + 0.55
	elif e.who == "felix":
		Sfx.play("meow", -9.0, randf_range(0.95, 1.05))
	await pause(secs)
	if not playing:
		return
	if spoken > 0.0 and _next:
		Sfx.hush()
	_words("", "")


func speaker(k: String) -> String:
	return str(Tx.entry(key(k)).get("who", ""))


func _words(who: String, text: String) -> void:
	_who.text = Tx.t(NAMES[who]) if NAMES.has(who) else ""
	_who.add_theme_color_override("font_color", COLORS.get(who, UiKit.GOLD))
	_text.text = text


# ------------------------------------------------------------------ who is here
func me() -> Hero:
	return world.hero


## The body of selena or leo: this player, the partner when he is on this level, or the one who comes home.
func body(who: String) -> Hero:
	if me().who == who:
		return me()
	var m: Hero = world.coop.mate
	if Game.paired and m and is_instance_valid(m) and not m.away and m.who == who:
		return m
	return _guests.get(who)


func other() -> String:
	return "leo" if me().who == "selena" else "selena"


func both() -> bool:
	return Game.paired and body(other()) != null


## A brother or a sister who is no player: walks where he is told.
func guest(who: String, at: Vector3, yaw: float) -> Hero:
	var g := Hero.make(who)
	g.puppet = true
	world.level.add_child(g)
	g.remove_from_group("heroes")
	g.armed = false
	g.collision_layer = 0
	_guests[who] = g
	_put(g, at, yaw)
	return g


func _put(g: Hero, at: Vector3, yaw: float) -> void:
	var d := g.net_state()                         # with what only this hero has
	d.merge({"p": at, "yaw": deg_to_rad(yaw), "vy": 0.0, "ground": true, "aim": false, "sneak": false, "hp": 100.0, "armed": false}, true)
	g.net_apply(d)
	g.global_position = at
	g.model.rotation.y = deg_to_rad(yaw)


func walk(g: Hero, path: Array, speed: float, yaw := INF) -> void:
	for p: Vector3 in path:
		while is_instance_valid(g) and playing and not _skip:
			var v := p - g.global_position
			if Vector2(v.x, v.z).length() < 0.12:
				break
			var dt := get_process_delta_time()
			var was: Dictionary = g._net.duplicate()
			var to: Vector3 = (was.p as Vector3).move_toward(p, speed * dt)
			was.p = to
			was.yaw = lerp_angle(was.yaw, atan2(v.x, v.z), 1.0 - exp(-dt * 9.0))
			g.net_apply(was)
			await get_tree().process_frame
	if is_instance_valid(g):
		_put(g, path.back(), yaw if yaw != INF else rad_to_deg(g.model.rotation.y))


## Stands this player somewhere for the scene; the partner's side does the same with its own hero.
func stand(at: Vector3, yaw: float) -> void:
	me().teleport(at + Vector3.UP * 0.04, yaw)
	me().armed = false


func turn(h: Hero, to: Vector3) -> void:
	if h == null or not is_instance_valid(h):
		return
	var v := to - h.global_position
	h.model.rotation.y = atan2(v.x, v.z)
	if h.puppet and not h._net.is_empty() and h.track == null:
		h._net.yaw = h.model.rotation.y


# ------------------------------------------------------------------ scenes
## Waking up in the endless night.
func _intro() -> void:
	var h := me()
	shot(Vector3(-0.4, 1.9, 1.7), Vector3(0.2, 2.2, -4.5), 58.0, Vector3(-0.2, 1.8, 0.4), Vector3(0.2, 2.1, -4.5), 6.0)
	await say("s_in_1")
	face(h, 30.0, 1.5, 36.0, 0.8)
	await say("s_in_2")
	cat(35.0, 1.2, 0.2, 0.8)
	await say("s_in_3")
	face(h, -24.0, 1.7, 36.0, 0.8)
	await say("s_in_4")


## After a sunrise in a ring: where the way goes on, then the heroes.
func _morning(k: String, from: Vector3, at: Vector3, to: Vector3) -> void:
	shot(from, at, 56.0, to, at, 7.0)
	await pause(1.3)                                  # the flash of the sunrise fades
	await say(k + "_1")
	await _speak(k + "_2")


func _speak(k: String, light := 0.5) -> void:
	var b := body(speaker(k))
	face(b if b and b.global_position.distance_to(me().global_position) < 30.0 else me(), 26.0, 1.6, 36.0, light)
	await say(k)


func _dawn_outside() -> void:
	await _morning("s_r1", Vector3(-3.6, 2.2, 85.5), Vector3(2.8, 1.4, 98.0), Vector3(-1.4, 1.8, 88.0))


func _dawn_ring2() -> void:
	await _morning("s_r2", Vector3(-3.0, 3.0, 108.0), Vector3(0.0, 2.2, 124.0), Vector3(-1.6, 2.6, 111.0))


func _dawn_ring3() -> void:
	await _morning("s_r3", Vector3(-7.5, 4.6, 35.5), Vector3(1.0, 3.6, 52.0), Vector3(-5.0, 3.9, 38.0))


## The First Shooter lowers his rifle and is an old man again, for as long as it takes to say it.
func _dawn_ring4() -> void:
	var at := Vector3(0, 0.0, 102.0)
	var a := CreatureVisuals.spawn("shooter", 0.0)
	world.level.add_child(a)
	_things.append(a)
	a.global_position = _floor(at + Vector3(0, 3, 3.4))
	var v := me().global_position - a.global_position
	a.rotation.y = atan2(v.x, v.z)
	var look := CreatureVisuals.of(a)
	look.weak_glow = 0.0
	CreatureVisuals.set_loops(look.player, look.info.clips)
	look.player.play("idle")
	look.fade = 0.25
	var f := a.global_basis.z
	shot(a.global_position + f.rotated(Vector3.UP, 0.5) * 3.4 + Vector3.UP * 1.3, a.global_position + Vector3.UP * 1.35, 50.0,
			a.global_position + f.rotated(Vector3.UP, 0.35) * 2.7 + Vector3.UP * 1.45, a.global_position + Vector3.UP * 1.5, 7.0, 0.5)
	await say("s_r4_1")
	await say("s_r4_2")
	if not _skip:
		look.vanish(1.0, 1.4)
		await pause(1.2)
	await _speak("s_r4_3")


func _floor(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 8.0, Hero.LAYER_WORLD)
	var r: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(q)
	return r.position if r else p


## The first step into her room: somebody stands over the bed.
func _darkness() -> void:
	var b: Boss = world.boss()
	shot(Vector3(-2.4, 1.5, 5.6), Vector3(0.2, 2.0, -6.5), 56.0, Vector3(-1.3, 1.6, 3.4), Vector3(0.1, 1.9, -6.5), 6.0)
	await say("s_m_1")
	if b:
		var d := b.global_position
		shot(d + Vector3(1.8, 0.8, 5.4), d + Vector3(0, 2.0, 0), 50.0, d + Vector3(1.1, 0.9, 4.4), d + Vector3(0, 2.15, 0), 7.0, 0.35, Color(0.7, 0.75, 1.0))
	await say("s_m_2")
	cat(20.0, 1.3, 0.15, 0.7)
	await say("s_m_3")
	await _speak("s_m_4", 0.7)


# marks of the last scene
const BED_L := Vector3(-1.75, 0.45, -5.9)
const BED_R := Vector3(1.75, 0.45, -5.9)


func _finale() -> void:
	var m: Mother = world.sleeper
	if m == null:
		return
	var w := me().who
	var two := both()
	await black(true)
	var mine := BED_L if w == "selena" or not two else BED_R
	var bed := LevelBuilder.v3(world.layout.mother.bed)
	stand(mine, 90.0 if mine.x < 0.0 else -90.0)
	world.felix_to("FELIX_mother_bed")
	turn(me(), bed)
	# 1. the veil falls
	shot(Vector3(-0.5, 1.75, -1.2), Vector3(0.0, 1.6, -7.0), 52.0, Vector3(-0.4, 1.85, -2.6), Vector3(0.0, 1.5, -7.0), 6.5, 0.9, Color(0.75, 0.82, 1.0))
	await black(false)
	await say("s_fin_1")
	m.wake()                                          # veil 1.7 s, then four seconds
	await pause(1.6)
	# 2. she opens her eyes
	var h := head(m)
	shot(h + Vector3(0.85, 0.75, 0.75), h, 40.0, h + Vector3(0.6, 0.6, 0.65), h, 5.0, 0.7, Color(0.85, 0.88, 1.0))
	await say("s_fin_2")
	await pause(1.4)
	# 3. the sun
	if not _skip:
		await world.ui.flash_to(Color(1.0, 0.86, 0.66), 1.1)
	world.sun_up()
	shot(Vector3(0.0, 1.5, -1.4), Vector3(0.0, 3.4, -10.0), 60.0, Vector3(0.0, 1.9, -2.4), Vector3(0.0, 2.6, -10.0), 4.5, 0.3)
	world.ui.flash_from(1.6)
	await pause(3.4)
	# 4. words
	_close(m)
	await say("s_fin_3")
	await _speak("s_fin_4", 0.7)
	_close(m)
	await say("s_fin_5")
	# 5. the one who was away comes home
	var o := other()
	if not two:
		var g := guest(o, Vector3(0.0, 0.0, 8.6), 180.0)
		Sfx.play("door", -3.0)
		shot(Vector3(-1.9, 1.6, -0.6), Vector3(0.3, 1.2, 8.0), 46.0, Vector3(-1.5, 1.55, -1.2), Vector3(0.4, 1.25, 3.0), 3.2, 0.7)
		if not _skip:
			await walk(g, [Vector3(0.5, 0.0, 1.2)], 4.2, 170.0)
		else:
			_put(g, Vector3(0.5, 0.0, 1.2), 170.0)
		face(g, -22.0, 1.7, 38.0, 0.7)
		await say("s_fin_6")
	else:
		await _speak("s_fin_6", 0.7)
	cat(-55.0, 1.2, 0.2, 0.5)
	await say("s_fin_7")
	# 6. all together
	await black(true, 0.3)
	m.stand_up()
	var c := LevelBuilder.v3(world.layout.mother.stand)
	var fr := m.global_basis.z
	var near := c + fr * 0.42
	near.y = c.y
	var side := c - fr * 0.3 + m.global_basis.x * 0.66
	if w == "selena" or not two:
		stand(near, rad_to_deg(m.rotation.y) + 180.0)
	else:
		stand(side, rad_to_deg(m.rotation.y) + 300.0)
	if not two:
		_put(body(o), side, rad_to_deg(m.rotation.y) + 300.0)
	m.look.player.play("hug", 0.3)
	var mid := c + fr * 0.3 + Vector3.UP * 1.3
	var left := (m.global_basis.x * -1.0 + fr * 0.55).normalized()
	shot(mid + left * 2.5 + Vector3.UP * 0.15, mid, 42.0, mid + left * 1.9 + Vector3.UP * 0.12, mid + Vector3.UP * 0.05, 6.0, 0.7)
	await black(false, 0.3)
	await say("s_fin_8")
	await pause(1.2)
	shot(Vector3(0.6, 1.9, -0.4), Vector3(0.6, 2.4, -9.0), 54.0, Vector3(0.0, 2.2, 3.6), Vector3(0.0, 2.9, -9.0), 9.0, 0.0)
	await say("s_fin_9")
	await say("s_fin_10")
	await pause(1.6)
	await black(true, 1.2)
	await _credits()
	# after it: beside her, free
	m.stand_up()
	stand(Vector3(0.4 if w == "selena" else 1.6, 0.0, -2.9), 165.0)
	await black(false, 0.8)


## Her face while she sits in the bed.
func _close(m: Mother) -> void:
	var h := head(m)
	var f := m.global_basis.z
	shot(h + f.rotated(Vector3.UP, 0.5) * 1.35 + Vector3.UP * 0.05, h, 36.0, h + f.rotated(Vector3.UP, 0.45) * 1.15, h, 7.0, 0.55)


# ------------------------------------------------------------------ the names at the end
func _credits() -> void:
	if _skip and not shown():
		return
	_skip = false                                     # whoever has skipped the scene may still read the names, or skip them too
	_said = 0.0
	_t = 1.0
	Sfx.set_theme("credits" if Sfx.music.has("credits") else "dawn")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size.x = 900
	var put := func(text: String, size: int, color: Color, font: String, gap := 0) -> void:
		if gap > 0:
			var g := Control.new()
			g.custom_minimum_size.y = gap
			v.add_child(g)
		var l := UiKit.label(text, size, color, font)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	put.call(Tx.t("title"), 72, UiKit.GOLD, "title")
	put.call(Tx.t("cr_end"), 24, UiKit.TEXT, "text")
	for i in range(1, 8):
		put.call(Tx.t("cr_%d_h" % i), 22, UiKit.GOLD, "title", 38)
		for row in Tx.t("cr_%d" % i).split("\n"):
			put.call(row, 24, UiKit.TEXT, "text")
	put.call(Tx.t("cr_run"), 22, UiKit.GOLD, "title", 60)
	var secs := int(Game.s.time)
	for row in [Tx.t("cr_time", [secs / 3600, secs / 60 % 60]), Tx.t("cr_kills", [int(Game.s.kills)]), Tx.t("cr_deaths", [int(Game.s.deaths)])]:
		put.call(row, 24, UiKit.TEXT, "text")
	put.call(Tx.t("cr_thanks"), 34, UiKit.GOLD, "title", 90)
	put.call(Tx.t("cr_free"), 22, UiKit.MOON, "text", 10)
	v.set_meta("speed", 0.0)
	_root.add_child(v)
	_root.move_child(v, 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll = v
	await get_tree().process_frame
	v.size = v.get_combined_minimum_size()
	v.position = Vector2((_root.size.x - v.size.x) / 2.0, _root.size.y)
	v.set_meta("speed", 52.0)
	var last := (v.size.y + _root.size.y * 0.42) / 52.0      # the last words stand still in the middle
	await pause(last)
	v.set_meta("speed", 0.0)
	await pause(3.5)
	_skip = true
	_roll.queue_free()
	_roll = null
