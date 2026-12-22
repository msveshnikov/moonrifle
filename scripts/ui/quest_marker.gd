class_name QuestMarker
extends Control
## The golden diamond over the place of the task, with the distance; at the edge of the screen an arrow when it is out of view.

var world: Node3D
var at: Variant = null                     ## the point in the world, also read by the autotest
var on_screen := false
var _a := 0.0
var _t := 0.0
var _p := Vector2.ZERO
var _dir := Vector2.ZERO


func _process(dt: float) -> void:
	var h: Hero = world.hero
	var want := 0.0
	if h and is_instance_valid(h) and h.alive and world.level and not world.busy and not world.menus.is_open() and Game.settings.guide:
		at = Quests.point(world.step.get("target", {}), world)
		if at != null:
			_place(h.camera, at)
			want = clampf((h.global_position + Vector3.UP).distance_to(at) - 1.6, 0.0, 1.0) * (1.0 - 0.75 * h.aim_blend)
	else:
		at = null
	_a = move_toward(_a, want, dt / maxf(Engine.time_scale, 0.01) * 4.0)
	_t += dt
	queue_redraw()


## The projection is done here: this control and the 3D view have different scales on phones.
func _place(cam: Camera3D, p: Vector3) -> void:
	var v := cam.global_transform.affine_inverse() * p
	var f := 1.0 / tan(deg_to_rad(cam.fov) * 0.5)
	var ndc := Vector2(v.x * f * size.y / size.x, -v.y * f) / maxf(absf(v.z), 0.05)
	var box := Rect2(Vector2(70, 92), size - Vector2(140, 210))
	_p = (ndc * 0.5 + Vector2.ONE * 0.5) * size
	on_screen = v.z < 0.0 and box.has_point(_p)
	_dir = Vector2.ZERO
	if on_screen:
		return
	var c := box.get_center()
	var d := _p - c
	if v.z >= 0.0:                         # behind her: left or right, a little low
		d = Vector2(signf(v.x) if absf(v.x) > 0.01 else 1.0, 0.35)
	_dir = d.normalized()
	var k := minf(box.size.x * 0.5 / maxf(absf(_dir.x), 0.001), box.size.y * 0.5 / maxf(absf(_dir.y), 0.001))
	_p = c + _dir * k


func _draw() -> void:
	if _a < 0.01 or at == null:
		return
	var r := 10.0 + sin(_t * 3.2) * 1.2
	var c := Color(UiKit.GOLD, _a)
	var dark := Color(0.02, 0.02, 0.05, 0.75 * _a)
	draw_circle(_p, r * 2.1, Color(UiKit.GOLD, 0.09 * _a))
	for s in [[r + 3.5, dark], [r, c], [r - 4.0, dark], [r - 6.5, c]]:
		var k: float = s[0]
		draw_colored_polygon(PackedVector2Array([_p + Vector2(0, -k * 1.25), _p + Vector2(k, 0), _p + Vector2(0, k * 1.25), _p + Vector2(-k, 0)]), s[1])
	if _dir != Vector2.ZERO:
		var n := _dir.orthogonal()
		var tip := _p + _dir * (r + 18.0)
		draw_colored_polygon(PackedVector2Array([tip + _dir * 3.0, _p + _dir * (r + 4.0) + n * 11.0, _p + _dir * (r + 4.0) - n * 11.0]), dark)
		draw_colored_polygon(PackedVector2Array([tip, _p + _dir * (r + 6.0) + n * 7.5, _p + _dir * (r + 6.0) - n * 7.5]), c)
	var far: float = world.hero.global_position.distance_to(at)
	if far > 5.0:
		var f := UiKit.font("bold")
		var text := "%d %s" % [roundi(far), Tx.t("m")]
		var o := _p + Vector2(-40, 34 if _dir.y < 0.7 else -24)
		draw_string_outline(f, o, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, 6, Color(0.02, 0.02, 0.05, 0.85 * _a))
		draw_string(f, o, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, Color(UiKit.TEXT, _a))
