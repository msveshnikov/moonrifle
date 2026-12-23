class_name ShotFx
extends RefCounted
## Short effects of the weapons, built in code. The rifle and the shove: tracer, muzzle flash, impact, explosion, wave.
## The sword: the trail of the blade, sparks of a cut, the slam, the rune shield and the parry.

const COLOR := {"ammo_moon": Color(0.55, 0.78, 1.0), "ammo_fire": Color(1.0, 0.5, 0.16), "ammo_burst": Color(0.76, 0.36, 1.0), "ammo_pierce": Color(0.35, 1.0, 0.86)}


static func _mat(c: Color, tex := "", energy := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, 1.0)
	if tex != "":
		m.albedo_texture = load("res://assets/textures/%s.png" % tex)
	return m


static func _quad(size: float, m: StandardMaterial3D, billboard := true) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _lamp(parent: Node, at: Vector3, c: Color, energy: float, reach: float, seconds: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = reach
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, seconds)
	tw.tween_callback(l.queue_free)


static func flash(parent: Node, at: Vector3, c: Color, size: float, seconds := 0.12) -> void:
	var m := _mat(c, "fx_glow", 2.0)
	var q := _quad(size, m)
	parent.add_child(q)
	q.global_position = at
	var tw := q.create_tween().set_parallel(true)
	tw.tween_property(q, "scale", Vector3.ONE * 1.6, seconds)
	tw.tween_property(m, "albedo_color", Color(0, 0, 0, 0), seconds)
	tw.chain().tween_callback(q.queue_free)


static func shot(parent: Node, from: Vector3, to: Vector3, ammo: String) -> void:
	var c: Color = COLOR[ammo]
	flash(parent, from, c, 0.75)
	_lamp(parent, from, c, 3.0, 7.0, 0.18)
	var d := to - from
	var n := d.length()
	if n > 0.3:
		var box := CylinderMesh.new()
		box.top_radius = 0.012
		box.bottom_radius = 0.028
		box.height = n
		box.radial_segments = 6
		box.rings = 0
		var m := _mat(c, "", 1.8)
		box.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		var up := d / n
		var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
		mi.global_transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
		var tw := mi.create_tween()
		tw.tween_property(m, "albedo_color", Color(0, 0, 0, 0), 0.22)
		tw.tween_callback(mi.queue_free)


static func impact(parent: Node, at: Vector3, ammo: String, weak: bool) -> void:
	var c: Color = COLOR[ammo]
	flash(parent, at, Color(1.0, 0.25, 0.2) if weak else c, 1.3 if weak else 0.6, 0.22)
	Effects.burst(parent, "anvil_strike" if ammo != "ammo_fire" else "ignite", at, {"color": [c.r, c.g, c.b], "amount": 0.8, "scale": 0.8})


static func explosion(parent: Node, at: Vector3, radius: float) -> void:
	var c: Color = COLOR.ammo_burst
	flash(parent, at, c, radius * 1.6, 0.35)
	_lamp(parent, at + Vector3.UP * 0.6, c, 6.0, radius * 3.0, 0.5)
	Effects.burst(parent, "harvest", at, {"color": [c.r, c.g, c.b], "amount": 2.5, "scale": 1.6})
	_ring(parent, at + Vector3.UP * 0.15, c, radius, 0.4)


static func _ring(parent: Node, at: Vector3, c: Color, radius: float, seconds: float) -> void:
	var m := _mat(c, "fx_ring", 1.4)
	var q := _quad(1.0, m, false)
	(q.mesh as QuadMesh).orientation = PlaneMesh.FACE_Y
	parent.add_child(q)
	q.global_position = at
	q.scale = Vector3.ONE * 0.4
	var tw := q.create_tween().set_parallel(true)
	tw.tween_property(q, "scale", Vector3.ONE * radius * 2.2, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "albedo_color", Color(0, 0, 0, 0), seconds)
	tw.chain().tween_callback(q.queue_free)


## The shove: three rings that fly ahead of her and a ring on the ground.
static func wave(parent: Node, at: Vector3, dir: Vector3, reach: float) -> void:
	var c := Color(0.5, 0.72, 1.0)
	_lamp(parent, at, c, 2.5, 6.0, 0.35)
	_ring(parent, at + Vector3.DOWN * 0.85, c, reach * 0.75, 0.45)
	for i in 3:
		var m := _mat(c, "fx_ring", 0.9)
		var q := _quad(1.0, m, false)
		parent.add_child(q)
		q.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), at).scaled_local(Vector3.ONE * 0.4)
		var tw := q.create_tween().set_parallel(true)
		var t := 0.32 + i * 0.07
		tw.tween_property(q, "global_position", at + dir * reach * (1.0 - i * 0.22), t).set_ease(Tween.EASE_OUT)
		tw.tween_property(q, "scale", Vector3.ONE * (2.6 - i * 0.5), t).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color", Color(0, 0, 0, 0), t).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(q.queue_free)


# ------------------------------------------------------------------ the sword
const STEEL := Color(0.62, 0.8, 1.0)


## A cut into a body: a bright streak along the way of the blade and sparks; a weak spot bursts red and gold.
static func cut(parent: Node, at: Vector3, dir: Vector3, weak: bool, strong: bool) -> void:
	flash(parent, at, Color(1.0, 0.35, 0.22) if weak else STEEL, 1.5 if weak else (0.8 if strong else 0.55), 0.2 if weak else 0.12)
	_streak(parent, at, dir, Color(1.0, 0.7, 0.45) if weak else Color(0.8, 0.9, 1.0), 2.0 if weak else (1.5 if strong else 1.1))
	Effects.burst(parent, "anvil_strike", at, {"color": [1.0, 0.62, 0.35] if weak else [0.75, 0.86, 1.0], "amount": 1.4 if weak else (0.9 if strong else 0.55), "scale": 0.8})
	if weak:
		_lamp(parent, at, Color(1.0, 0.45, 0.3), 4.0, 6.0, 0.3)


## A thin star that flares for a moment, turned at random.
static func _streak(parent: Node, at: Vector3, _dir: Vector3, c: Color, size: float) -> void:
	var m := _mat(c, "fx_glow", 2.2)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 0.05)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	m.no_depth_test = true
	parent.add_child(mi)
	mi.global_position = at
	var cam := parent.get_viewport().get_camera_3d()
	if cam:
		mi.global_basis = cam.global_basis * Basis(Vector3.BACK, randf_range(-0.9, 0.9))
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.25, 0.2, 1.0), 0.13)
	tw.tween_property(m, "albedo_color", Color(0, 0, 0, 0), 0.14).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## The heavy blow meets the ground: a rune ring, dust and light.
static func slam(parent: Node, at: Vector3, _dir: Vector3) -> void:
	_lamp(parent, at + Vector3.UP * 0.4, STEEL, 4.0, 6.0, 0.3)
	_ring(parent, at, STEEL, 1.7, 0.35)
	_ring(parent, at + Vector3.UP * 0.02, Color(0.4, 0.6, 1.0), 1.0, 0.5)
	Effects.burst(parent, "anvil_strike", at + Vector3.UP * 0.1, {"color": [0.6, 0.8, 1.0], "amount": 1.2, "scale": 1.1})


static func parry(parent: Node, at: Vector3) -> void:
	flash(parent, at, Color(0.8, 0.66, 0.42), 1.5, 0.16)
	_lamp(parent, at, Color(1.0, 0.88, 0.6), 3.5, 8.0, 0.3)
	_streak(parent, at, Vector3.ZERO, Color(1.0, 0.93, 0.75), 3.0)
	_streak(parent, at, Vector3.ZERO, Color(1.0, 0.93, 0.75), 2.2)
	Effects.burst(parent, "anvil_strike", at, {"color": [1.0, 0.85, 0.5], "amount": 2.0, "scale": 1.1})


## The ribbon behind the edge. Points come from the baked way of the blade, so it is smooth at any frame rate.
class Trail extends MeshInstance3D:
	const LIFE := 0.13
	var _pts := []                             ## [base, tip, age, strength]
	var _count := 0
	var _im := ImmediateMesh.new()
	var power := 1.0                           ## more when the sword is charged

	func _init() -> void:
		top_level = true
		mesh = _im
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true
		m.disable_fog = true
		material_override = m
		extra_cull_margin = 4.0

	func clear() -> void:
		_pts.clear()
		_count = 0

	func add(base: Vector3, tip: Vector3) -> void:
		_count += 1                            # it grows out of nothing at the start of the cut
		_pts.append([base, tip, 0.0, smoothstep(0.0, 14.0, _count)])

	func step(dt: float) -> void:
		global_transform = Transform3D.IDENTITY
		if _pts.is_empty() and _im.get_surface_count() == 0:
			return
		for p in _pts:
			p[2] += dt
		while not _pts.is_empty() and _pts[0][2] > LIFE:
			_pts.pop_front()
		_im.clear_surfaces()
		if _pts.size() < 2:
			return
		for lane in [[0.3, 0.78, 0.0, 0.22], [0.78, 1.0, 0.22, 1.0]]:      # faint towards the hilt, bright at the edge
			_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in _pts.size():
				var p: Array = _pts[i]
				var a := pow(1.0 - float(p[2]) / LIFE, 1.5) * float(p[3])
				for s in 2:
					var e: float = lane[2 + s] * a * power
					_im.surface_set_color(Color(0.22 * e, 0.40 * e, 0.80 * e, 1.0))
					_im.surface_add_vertex((p[0] as Vector3).lerp(p[1], lane[s]))
			_im.surface_end()


## The shield of runes before his left hand.
class Shield extends MeshInstance3D:
	var _power := 0.0
	var _flash := 0.0
	var _up_t := 0.0
	var _m := ShaderMaterial.new()

	func _init() -> void:
		top_level = true
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 1.5
		mesh = q
		_m.shader = load("res://assets/materials/rune_shield.gdshader")
		material_override = _m
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visible = false

	func flash(power: float) -> void:
		_flash = power

	func shatter() -> void:
		_flash = 1.0
		_power = 0.0
		Effects.burst(get_parent().get_parent(), "harvest", global_position, {"color": [0.45, 0.7, 1.0], "amount": 1.6, "scale": 1.2})

	func step(dt: float, up: bool, palm: Vector3, front: Vector3) -> void:
		_power = move_toward(_power, 1.0 if up else 0.0, dt * (11.0 if up else 7.0))
		_flash = move_toward(_flash, 0.0, dt * 4.5)
		_up_t = _up_t + dt if up else 0.0
		visible = _power > 0.01
		if not visible:
			return
		front.y = 0.0
		front = front.normalized()
		global_transform = Transform3D(Basis.looking_at(-front, Vector3.UP), palm + front * 0.16)
		_m.set_shader_parameter("power", _power)
		_m.set_shader_parameter("flash", _flash)
		_m.set_shader_parameter("burn", clampf((_up_t - 1.0) / 0.6, 0.0, 1.0))
