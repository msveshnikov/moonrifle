class_name Crust
extends RefCounted
## The crust of an armoured beast: plates of black stone with a red glow between them, grown over the weak spot.

static var _mesh: ArrayMesh
static var _mat: StandardMaterial3D
static var _glow: StandardMaterial3D


static func _setup() -> void:
	if _mesh:
		return
	# one jagged stone: a low dome with a random edge, flat shaded
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := []
	var low := []
	for i in 7:
		var a := TAU * i / 7.0
		var r := rng.randf_range(0.62, 1.0)
		ring.append(Vector3(cos(a) * r * 0.6, rng.randf_range(0.42, 0.62), sin(a) * r * 0.6))
		low.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	var top := Vector3(0.1, 0.95, -0.06)
	for i in 7:
		var j := (i + 1) % 7
		for t in [[top, ring[i], ring[j]], [ring[i], low[i], low[j]], [ring[i], low[j], ring[j]]]:
			var n: Vector3 = ((t[1] - t[0]) as Vector3).cross(t[2] - t[0]).normalized()
			if n.y < 0.0 and t[0] == top or n.dot(t[0] + t[1] + t[2]) < 0.0:
				t = [t[0], t[2], t[1]]
				n = -n
			for v in [t[0], t[2], t[1]]:                 # clockwise is the front in Godot
				st.set_normal(n)
				st.add_vertex(v)
	_mesh = st.commit()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.085, 0.07, 0.085)
	_mat.roughness = 0.55
	_mat.metallic = 0.25
	_mat.rim_enabled = true
	_mat.rim = 0.6
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color(0.9, 0.09, 0.05)


## `radius` of the weak spot. The front of the socket is not known, so the plates cover a ball.
static func make(radius: float) -> Node3D:
	_setup()
	var n := Node3D.new()
	n.name = "Crust"
	var core := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius * 0.86
	s.height = radius * 1.72
	s.radial_segments = 10
	s.rings = 5
	s.material = _glow
	core.mesh = s
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(core)
	for i in 14:
		var y := 1.0 - 2.0 * (i + 0.5) / 14.0
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var p := MeshInstance3D.new()
		p.mesh = _mesh
		p.material_override = _mat
		var b := Basis(Quaternion(Vector3.UP, d)) * Basis(Vector3.UP, i * 1.7)
		p.transform = Transform3D(b.scaled_local(Vector3.ONE * radius * (0.60 + 0.12 * (i % 3))), d * radius * 0.74)
		n.add_child(p)
	return n


static func shatter(parent: Node, at: Vector3, radius: float) -> void:
	_setup()
	ShotFx.flash(parent, at, Color(1.0, 0.3, 0.15), 1.4, 0.2)
	Effects.burst(parent, "anvil_strike", at, {"color": [1.0, 0.45, 0.2], "amount": 1.6, "scale": 1.0})
	for i in 9:
		var p := MeshInstance3D.new()
		p.mesh = _mesh
		p.material_override = _mat
		p.scale = Vector3.ONE * radius * randf_range(0.4, 0.7)
		parent.add_child(p)
		p.global_position = at
		var v := Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1)).normalized() * randf_range(1.6, 3.6)
		var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var tw := p.create_tween()
		tw.tween_method(func(t: float):
			p.global_position = at + v * t + Vector3.DOWN * 6.5 * t * t
			p.rotation = spin * t, 0.0, 0.75, 0.75)
		tw.parallel().tween_property(p, "scale", Vector3.ONE * 0.001, 0.25).set_delay(0.5)
		tw.tween_callback(p.queue_free)
