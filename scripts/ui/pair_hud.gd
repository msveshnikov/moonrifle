class_name PairHud
extends Control
## Everything about the other player on the screen: his portrait, health and what he is doing (top right), the sign over his head that is
## seen through walls, the marks both put into the world, the four gestures, and the clock of a fallen hero.

const W := 268.0
const ROW := 54.0                          ## one gesture button

var coop: Coop
var world: Node3D
var touch: TouchControls
var open_t := 0.0                          ## the row of gestures is on the screen
var _faces := {}
var _hp := 1.0
var _glow := 0.0
var _t := 0.0
var _place := {"p": Vector2.ZERO, "dir": Vector2.ZERO, "in": false}
var _a := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for h in ["leo", "selena"]:
		_faces[h] = load("res://assets/ui/portrait_%s.png" % h)


func begins() -> void:
	_glow = 1.0
	_hp = 1.0


func toggle() -> void:
	open_t = 0.0 if open_t > 0.0 else 5.0
	Sfx.play("toggle", -8.0)


# ------------------------------------------------------------------ where things are
func panel() -> Rect2:
	return Rect2(size.x - W - (92.0 if Game.touch else 26.0), 20, W, 78)


func gesture(i: int) -> Rect2:
	var w := 150.0
	return Rect2(size.x * 0.5 + (i - 2) * (w + 10.0) + 5.0, size.y - 210.0 if not Game.touch else size.y * 0.5 - 27.0, w, ROW)


func _input(e: InputEvent) -> void:
	if open_t <= 0.0 or not Game.paired or world.menus.is_open():
		return
	for i in 4:
		if e.is_action_pressed("mark_%d" % (i + 1)):
			_choose(i)
			return
	if e is InputEventScreenTouch and e.pressed:
		var p: Vector2 = make_input_local(e).position
		for i in 4:
			if gesture(i).has_point(p):
				_choose(i)
				return


func _choose(i: int) -> void:
	open_t = 0.0
	get_viewport().set_input_as_handled()
	coop.mark(Coop.MARKS[i])


func _process(dt: float) -> void:
	visible = Game.paired and coop != null and coop.mate != null and not (world and world.story and world.story.playing)
	if not visible:
		open_t = 0.0
		return
	_t += dt
	open_t = maxf(0.0, open_t - dt)
	_glow = maxf(0.0, _glow - dt / 6.0)
	var m := coop.mate
	_hp = move_toward(_hp, m.health / m.max_health if m.alive or m.down else 0.0, dt * 1.2)
	queue_redraw()


# ------------------------------------------------------------------ drawing
func _text(p: Vector2, text: String, s: int, c: Color, f := "bold", width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := UiKit.font(f)
	draw_string_outline(font, p, text, align, width, s, 6, Color(0.02, 0.02, 0.05, 0.85 * c.a))
	draw_string(font, p, text, align, width, s, c)


func _draw() -> void:
	if world.menus.is_open() or not world.hero or not is_instance_valid(coop.mate):
		return
	_panel()
	if not world.busy and world.level:
		_mate_sign()
		for m in coop.marks:
			_mark(m)
	if open_t > 0.0:
		_row()
	if world.hero.down:
		_fallen()


## What the partner is doing, and in which colour.
func state() -> Array:
	var m := coop.mate
	if not Net.connected():
		return [Tx.t("mate_lost"), UiKit.BAD]
	if Net.weak:
		return [Tx.t("mate_weak"), UiKit.BAD]
	if m.down:
		return [Tx.t("mate_down", [int(coop.mate_down_t)]), UiKit.BAD]
	if m.track.empty() or coop.their_level == "":
		return [Tx.t("mate_door"), UiKit.DIM]
	if not m.track.last().alive:
		return [Tx.t("mate_asleep"), UiKit.DIM]
	if coop.mate_menu:
		return [Tx.t("mate_menu"), UiKit.DIM]
	if coop.their_level != world.level_id:
		return [Tx.t(coop.their_level), UiKit.MOON]
	return ["", UiKit.DIM]


func _panel() -> void:
	var r := panel()
	var m := coop.mate
	var aim: float = 1.0 - 0.55 * world.hero.aim_blend
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_rect(r, Color(0.04, 0.04, 0.09, 0.62 * aim))
	draw_rect(r, Color(UiKit.BRASS.lerp(UiKit.GOLD, _glow), (0.7 + 0.3 * _glow) * aim), false, 1.5 + 2.0 * _glow)
	var f := Rect2(r.position + Vector2(5, 5), Vector2(68, 68))
	var bad := not Net.connected() or m.down
	draw_texture_rect(_faces["selena" if m is HeroSelena else "leo"], f, false, Color(0.55, 0.45, 0.5, aim) if bad else Color(1, 1, 1, aim))
	draw_rect(f, Color(UiKit.BAD if m.down and fmod(_t, 0.8) < 0.4 else UiKit.BRASS, aim), false, 1.5)
	var x := f.end.x + 10.0
	var w := r.end.x - x - 10.0
	_text(Vector2(x, r.position.y + 23), coop.mate_name(), 19, Color(UiKit.GOLD, aim), "bold", w)
	var b := Rect2(x, r.position.y + 32, w, 9)
	draw_rect(b.grow(1.5), Color(0.02, 0.02, 0.05, 0.8 * aim))
	draw_rect(Rect2(b.position, Vector2(b.size.x * _hp, b.size.y)), Color(0.82, 0.24, 0.24, aim))
	var e := Rect2(x, r.position.y + 45, w, 4)
	draw_rect(e, Color(0.02, 0.02, 0.05, 0.8 * aim))
	var energy: float = 1.0 if m.track.empty() else m.track.last().stamina * 0.01
	draw_rect(Rect2(e.position, Vector2(e.size.x * clampf(energy, 0.0, 1.0), e.size.y)), Color(UiKit.MOON, 0.9 * aim))
	var s := state()
	if s[0] != "":
		_text(Vector2(x, r.position.y + 69), s[0], 16, Color(s[1], aim), "text", w)
	else:
		var i := 0
		for k in m.buffs:                         # what he has drunk
			var t := UiKit.icon_texture(k)
			if t:
				draw_texture_rect(t, Rect2(x + i * 24.0, r.position.y + 51, 24, 24), false, Color(1, 1, 1, aim))
				i += 1


## Screen position of a point in the world, held at the edge when it is out of view.
func project(p: Vector3) -> Dictionary:
	var cam: Camera3D = world.hero.camera
	var v := cam.global_transform.affine_inverse() * p
	var f := 1.0 / tan(deg_to_rad(cam.fov) * 0.5)
	var at := (Vector2(v.x * f * size.y / size.x, -v.y * f) / maxf(absf(v.z), 0.05) * 0.5 + Vector2.ONE * 0.5) * size
	var box := Rect2(Vector2(90, 120), size - Vector2(180, 260))
	if v.z < 0.0 and Rect2(Vector2(30, 30), size - Vector2(60, 60)).has_point(at):
		return {"p": at, "dir": Vector2.ZERO, "in": true}
	var c := box.get_center()
	var d := at - c
	if v.z >= 0.0:
		d = Vector2(signf(v.x) if absf(v.x) > 0.01 else 1.0, 0.35)
	d = d.normalized()
	return {"p": c + d * minf(box.size.x * 0.5 / maxf(absf(d.x), 0.001), box.size.y * 0.5 / maxf(absf(d.y), 0.001)), "dir": d, "in": false}


func _arrow(q: Dictionary, c: Color, r: float) -> void:
	if q.dir == Vector2.ZERO:
		return
	var n: Vector2 = q.dir.orthogonal()
	var p: Vector2 = q.p + q.dir * (r + 4.0)
	draw_colored_polygon(PackedVector2Array([p + q.dir * 15.0, p + n * 9.0, p - n * 9.0]), c)


func _mate_sign() -> void:
	if not Net.connected() or coop.mate.track.empty():
		return
	var m := coop.mate
	var at: Variant = null
	var here := not m.away
	if here:
		at = m.global_position + Vector3.UP * (1.1 if m.down else 2.25)
	elif coop.their_level != "" and coop.their_level != world.level_id:
		at = Quests.point({"level": coop.their_level}, world)      # over the door that leads to him
	if at == null:
		return
	var q := project(at)
	var far: float = world.hero.global_position.distance_to(at)
	var a: float = (0.35 if world.hero.aim_blend > 0.5 else 0.95) * clampf((far - 1.0) / 1.5, 0.25, 1.0) * (1.0 - world.ui._big.modulate.a)      # not through a title
	var c := Color(UiKit.BAD if m.down else UiKit.MOON, a)
	var p: Vector2 = q.p
	var r := 7.0 + (sin(_t * 7.0) * 2.0 if m.down else 0.0)
	if not q["in"]:                                # at the edge his face says who it is
		draw_circle(p, 25, Color(0.02, 0.02, 0.05, 0.7 * a))
		draw_texture_rect(_faces["selena" if m is HeroSelena else "leo"], Rect2(p - Vector2(17, 17), Vector2(34, 34)), false, Color(1, 1, 1, a))
		draw_arc(p, 25, 0, TAU, 40, c, 2.0, true)
		_arrow(q, c, 25)
		return
	draw_colored_polygon(PackedVector2Array([p + Vector2(-r - 2.5, -r - 1.5), p + Vector2(r + 2.5, -r - 1.5), p + Vector2(0, r + 3)]), Color(0.02, 0.02, 0.05, 0.7 * a))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(0, r)]), c)
	if world.hero.down:                            # the clock of the fallen says his name
		return
	var text := coop.mate_name() + ("   %d %s" % [roundi(far), Tx.t("m")] if far > 8.0 else "")
	_text(p + Vector2(-110, -14), text, 17, Color(UiKit.TEXT, a), "bold", 220, HORIZONTAL_ALIGNMENT_CENTER)


func _mark(m: Dictionary) -> void:
	var q := project(m.pos)
	var a := clampf(m.t, 0.0, 1.0)
	var c := Color(UiKit.GOLD if m.mine else UiKit.MOON, a)
	var p: Vector2 = q.p
	var r := 21.0 + sin(_t * 5.0) * 1.5
	draw_circle(p, r, Color(0.03, 0.03, 0.08, 0.75 * a))
	draw_arc(p, r, 0, TAU, 40, c, 2.5, true)
	_sign(m.kind, p, 11.0, c)
	_arrow(q, c, r)
	_text(p + Vector2(-110, r + 20), Tx.t("mark_" + m.kind), 17, Color(UiKit.TEXT, a), "bold", 220, HORIZONTAL_ALIGNMENT_CENTER)


## The four signs, drawn: an arrow down, a cross, a heart, an open hand.
func _sign(kind: String, c: Vector2, r: float, col: Color) -> void:
	match kind:
		"here":
			draw_line(c + Vector2(0, -r), c + Vector2(0, r * 0.5), col, 4.0, true)
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, 0), c + Vector2(0, r * 0.85), c + Vector2(r * 0.7, 0)]), col, 4.0, true)
		"help":
			draw_line(c + Vector2(0, -r), c + Vector2(0, r * 0.25), col, 5.0, true)
			draw_circle(c + Vector2(0, r * 0.85), 3.0, col)
		"thanks":
			var pts := PackedVector2Array()
			for i in 24:
				var t := i * TAU / 24.0
				pts.append(c + Vector2(16.0 * pow(sin(t), 3), -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))) * r / 16.0)
			draw_colored_polygon(pts, col)
		"stop":
			draw_arc(c, r * 0.9, 0, TAU, 9, col, 3.0, true)
			draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(r * 0.5, 0), col, 4.5, true)


func _row() -> void:
	for i in 4:
		var r := gesture(i)
		draw_rect(r, Color(0.04, 0.04, 0.09, 0.85))
		draw_rect(r, UiKit.BRASS, false, 1.5)
		_sign(Coop.MARKS[i], r.position + Vector2(27, ROW * 0.5), 11.0, UiKit.MOON)
		_text(r.position + Vector2(48, ROW * 0.5 + 6), Tx.t("mark_" + Coop.MARKS[i]), 17, UiKit.TEXT, "bold", r.size.x - 50)
		if not Game.touch:
			var k: String = str(i + 1) if Game.last_device != "pad" else ["▲", "►", "▼", "◄"][i]
			_text(r.position + Vector2(6, 15), k, 14, UiKit.GOLD)


func _fallen() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.2)      # above the place where the partner and his marks are
	var k := clampf(coop.down_t / float(Net.coop_data().down.seconds), 0.0, 1.0)
	draw_circle(c, 46, Color(0.03, 0.03, 0.08, 0.7))
	draw_arc(c, 46, -PI / 2, -PI / 2 + TAU * k, 64, UiKit.BAD.lerp(UiKit.GOLD, k), 5.0, true)
	_text(c + Vector2(-46, 13), str(ceili(coop.down_t)), 36, UiKit.TEXT, "bold", 92, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(-400, 84), Tx.t("down_wait", [coop.mate_name()]), 23, UiKit.GOLD, "bold", 800, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(-400, 114), Tx.t("down_give_up", [Tx.t("btn_interact") if Game.touch else Game.key_label("interact")]), 18, UiKit.DIM, "text", 800, HORIZONTAL_ALIGNMENT_CENTER)
