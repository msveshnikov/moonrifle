class_name TouchControls
extends Control
## Phone controls: a floating stick on the left, drag to look on the right, round buttons. Every finger is tracked by its index,
## so she can run, look and shoot at once. It writes into HeroInputLocal.

const STICK := 92.0

var world: Node3D
var _stick := -1
var _stick_at := Vector2.ZERO
var _stick_v := Vector2.ZERO
var _look := {}                            ## finger -> last position
var _held := {}                            ## finger -> button
var _aim_on := false
var _tap := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func active() -> bool:
	return Game.touch and world.playing and not world.menus.is_open()


## name -> [centre, radius, icon]
func buttons() -> Dictionary:
	var s := size
	var b := {
		"aim": [Vector2(s.x - 210, s.y - 92), 46.0, "aim"],
		"jump": [Vector2(s.x - 72, s.y - 72), 38.0, "jump"],
		"shove": [Vector2(s.x - 70, s.y - 268), 34.0, "shove"],
		"ammo_next": [Vector2(s.x - 176, s.y - 254), 34.0, "ammo"],
		"pause": [Vector2(s.x - 44, 44), 26.0, "pause"],
	}
	var out: bool = world.hero and world.hero.armed
	if out:
		b["fire"] = [Vector2(s.x - 96, s.y - 172), 52.0, "fire"]
	else:
		b.erase("aim")
		b.erase("ammo_next")
	if world.hero is HeroLeo:                 # his own set around the same thumb
		b.erase("shove")
		b.erase("ammo_next")
		b.erase("aim")
		b["dodge"] = [Vector2(s.x - 188, s.y - 84), 42.0, "dodge"]
		if out:
			b["fire"] = [Vector2(s.x - 100, s.y - 174), 52.0, "sword"]
			b["aim"] = [Vector2(s.x - 214, s.y - 190), 42.0, "shield"]
			b["heavy"] = [Vector2(s.x - 66, s.y - 278), 38.0, "heavy"]
	if Game.potion() != "":                   # a column of small ones on the left, over the stick
		b["drink"] = [Vector2(48, s.y - 372), 30.0, "potion"]
		b["throw"] = [Vector2(120, s.y - 372), 26.0, "throw"]
		b["potion_next"] = [Vector2(182, s.y - 372), 22.0, "next"]
	if Game.paired:
		b["mark"] = [Vector2(s.x - 44, 104), 26.0, "mark"]
	if not world.use.is_empty() or (world.hero and world.hero.down):
		b["interact"] = [(Vector2(s.x - 172, s.y - 284) if world.hero is HeroLeo else Vector2(s.x - 232, s.y - 180)) if out else Vector2(s.x - 96, s.y - 172), 42.0, "hand"]
	return b


func _input(e: InputEvent) -> void:
	if not active():
		_release()
		return
	var inp := world.hero.input as HeroInputLocal if world.hero else null
	if inp == null:
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = make_input_local(e).position
		if e.pressed:
			var all := buttons()
			for k in all:
				if p.distance_to(all[k][0]) < all[k][1] * 1.18:
					_held[e.index] = k
					_down(k, inp)
					if k in ["aim", "fire"]:
						_look[e.index] = p      # keep turning with the thumb that shoots
					get_viewport().set_input_as_handled()
					return
			if world.ui.quest_rect().has_point(p):
				world.menus.journal()
				get_viewport().set_input_as_handled()
				return
			if p.x < size.x * 0.42 and _stick < 0:
				_stick = e.index
				_stick_at = p
				_stick_v = Vector2.ZERO
			else:
				_look[e.index] = p
		else:
			if e.index == _stick:
				_stick = -1
				_stick_v = Vector2.ZERO
				inp.touch_move = Vector2.ZERO
			_look.erase(e.index)
			if _held.get(e.index, "") == "aim" and world.hero is HeroLeo:
				_aim_on = false                  # the shield is up while the finger is down
			_held.erase(e.index)
	elif e is InputEventScreenDrag:
		var p: Vector2 = make_input_local(e).position
		if e.index == _stick:
			var v := p - _stick_at
			if v.length() > STICK:              # the base follows the thumb
				_stick_at = p - v.normalized() * STICK
				v = p - _stick_at
			_stick_v = v / STICK
			var m := Vector2(_stick_v.x, -_stick_v.y)
			inp.touch_move = m if m.length() > 0.14 else Vector2.ZERO
		elif _look.has(e.index):
			inp.touch_look += p - _look[e.index]
			_look[e.index] = p


func _down(k: String, inp: HeroInputLocal) -> void:
	_tap[k] = 1.0
	match k:
		"aim":
			_aim_on = not _aim_on or world.hero is HeroLeo
		"pause":
			world.pause()
		_:
			inp.press(k)


func _release() -> void:
	if _stick >= 0 or not _look.is_empty() or _aim_on:
		_stick = -1
		_look.clear()
		_held.clear()
		_aim_on = false
		if world.hero and world.hero.input is HeroInputLocal:
			world.hero.input.touch_move = Vector2.ZERO
			world.hero.input.touch_aim = false


func _process(dt: float) -> void:
	visible = active()
	if not visible:
		return
	if world.hero and world.hero.input is HeroInputLocal:
		if not world.hero.armed or not world.hero.alive:
			_aim_on = false
		world.hero.input.touch_aim = _aim_on
	for k in _tap:
		_tap[k] = move_toward(_tap[k], 0.0, dt * 4.0)
	queue_redraw()


func _draw() -> void:
	if not active() or not is_instance_valid(world.hero):
		return
	var a := 0.55
	if _stick >= 0:
		draw_circle(_stick_at, STICK, Color(0.05, 0.05, 0.12, 0.28))
		draw_arc(_stick_at, STICK, 0, TAU, 48, Color(UiKit.BRASS, 0.7), 2.0, true)
		draw_circle(_stick_at + _stick_v * STICK, 34, Color(UiKit.GOLD, 0.5))
	else:
		var p := Vector2(150, size.y - 190)
		draw_arc(p, STICK * 0.8, 0, TAU, 48, Color(UiKit.BRASS, 0.32), 2.0, true)
		draw_circle(p, 26, Color(UiKit.GOLD, 0.16))
	var all := buttons()
	for k in all:
		var c: Vector2 = all[k][0]
		var r: float = all[k][1]
		var on: bool = k in _held.values() or (k == "aim" and _aim_on)
		var t: float = _tap.get(k, 0.0)
		draw_circle(c, r, Color(0.05, 0.05, 0.12, 0.5) if not on else Color(0.3, 0.22, 0.16, 0.7))
		draw_arc(c, r, 0, TAU, 48, Color(UiKit.GOLD if on else UiKit.BRASS, 0.95), 2.0 + t * 3.0, true)
		if k == "shove" and world.hero.energy() < 1.0:
			draw_arc(c, r - 5, -PI / 2, -PI / 2 + TAU * world.hero.energy(), 32, UiKit.MOON, 3.0, true)
		_glyph(all[k][2], c, r * 0.5, Color(0.95, 0.92, 0.86, a + 0.35))


func _glyph(g: String, c: Vector2, r: float, col: Color) -> void:
	match g:
		"aim":
			draw_arc(c, r * 0.72, 0, TAU, 32, col, 2.5, true)
			for k in 4:
				var d := Vector2.RIGHT.rotated(k * PI / 2)
				draw_line(c + d * r * 0.45, c + d * r * 1.1, col, 2.5, true)
		"fire":
			for k in 8:
				var d := Vector2.RIGHT.rotated(k * PI / 4)
				draw_line(c + d * r * 0.35, c + d * r * (1.0 if k % 2 == 0 else 0.68), col, 3.5, true)
			draw_circle(c, r * 0.2, col)
		"jump":
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, r * 0.15), c + Vector2(0, -r * 0.6), c + Vector2(r * 0.7, r * 0.15)]), col, 4.0, true)
			draw_line(c + Vector2(-r * 0.55, r * 0.7), c + Vector2(r * 0.55, r * 0.7), col, 3.0, true)
		"shove":
			for k in 3:
				draw_arc(c + Vector2(-r * 0.7, 0), r * (0.55 + k * 0.45), -0.75, 0.75, 16, col, 3.0, true)
		"ammo":
			var t := UiKit.icon_texture(Game.s.ammo)
			if t:
				draw_texture_rect(t, Rect2(c - Vector2.ONE * r * 1.35, Vector2.ONE * r * 2.7), false)
		"sword", "heavy":
			var d := Vector2(0.72, -0.72) * r
			draw_line(c - d * 0.55, c + d * 1.1, col, 5.0 if g == "heavy" else 4.0, true)
			draw_line(c - d * 0.3 - d.orthogonal() * 0.42, c - d * 0.3 + d.orthogonal() * 0.42, col, 3.5, true)
			draw_line(c - d * 0.55, c - d * 0.95, col, 3.0, true)
			if g == "heavy":
				draw_arc(c + Vector2(-r * 0.05, r * 0.05), r * 1.15, 0.15, 1.45, 16, col, 3.0, true)
			else:
				draw_arc(c, r * 1.05, -PI * 0.95, -PI * 0.55, 16, col, 2.5, true)
		"shield":
			draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.95), c + Vector2(r * 0.75, -r * 0.6), c + Vector2(r * 0.68, r * 0.2), c + Vector2(0, r * 1.0),
				c + Vector2(-r * 0.68, r * 0.2), c + Vector2(-r * 0.75, -r * 0.6), c + Vector2(0, -r * 0.95)]), col, 3.0, true)
			draw_circle(c + Vector2(0, -r * 0.05), r * 0.2, col)
		"dodge":
			draw_arc(c, r * 0.75, -PI * 0.75, PI * 0.75, 24, col, 3.5, true)
			var t := c + Vector2.from_angle(PI * 0.75) * r * 0.75
			draw_polyline(PackedVector2Array([t + Vector2(r * 0.52, -r * 0.02), t, t + Vector2(r * 0.06, r * 0.5)]), col, 3.5, true)
		"potion":
			var t := UiKit.icon_texture(Game.potion())
			if t:
				draw_texture_rect(t, Rect2(c - Vector2.ONE * r * 1.6, Vector2.ONE * r * 3.2), false)
				draw_string_outline(UiKit.font("bold"), c + Vector2(r * 0.9, r * 1.7), str(Game.count(Game.potion())), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color.BLACK)
				draw_string(UiKit.font("bold"), c + Vector2(r * 0.9, r * 1.7), str(Game.count(Game.potion())), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiKit.TEXT)
		"throw":
			draw_arc(c + Vector2(0, r * 0.7), r * 1.05, -PI * 0.92, -PI * 0.25, 20, col, 3.0, true)
			var t := c + Vector2(0, r * 0.7) + Vector2.from_angle(-PI * 0.25) * r * 1.05
			draw_polyline(PackedVector2Array([t + Vector2(-r * 0.6, 0), t, t + Vector2(0, -r * 0.6)]), col, 3.0, true)
		"next":
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.35, -r * 0.7), c + Vector2(r * 0.4, 0), c + Vector2(-r * 0.35, r * 0.7)]), col, 3.5, true)
		"mark":
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.7), c + Vector2(r * 0.9, -r * 0.7), c + Vector2(r * 0.9, r * 0.45), c + Vector2(-r * 0.1, r * 0.45),
				c + Vector2(-r * 0.5, r * 0.95), c + Vector2(-r * 0.5, r * 0.45), c + Vector2(-r * 0.9, r * 0.45), c + Vector2(-r * 0.9, -r * 0.7)]), col, 2.5, true)
		"pause":
			for x in [-0.4, 0.4]:
				draw_line(c + Vector2(r * x, -r * 0.6), c + Vector2(r * x, r * 0.6), col, 5.0)
		"hand":
			draw_arc(c, r * 0.8, 0, TAU, 32, Color(UiKit.GOLD, 0.9), 2.5, true)
			draw_circle(c, r * 0.32, Color(UiKit.GOLD, 0.95))
