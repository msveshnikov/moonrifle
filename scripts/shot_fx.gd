class_name ShotFx
extends RefCounted
## Short effects of the rifle and the shove, built in code: tracer, muzzle flash, impact, explosion, wave.

const COLOR := {"ammo_moon": Color(0.55, 0.78, 1.0), "ammo_fire": Color(1.0, 0.5, 0.16), "ammo_burst": Color(0.76, 0.36, 1.0)}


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
