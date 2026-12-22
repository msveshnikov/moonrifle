class_name ToadTongue
extends MeshInstance3D
## The tongue of the giant toad: a wet red rope with a club at its end, from MARK_mouth to a point and back.
## Times: clips.tongue.cast_time and back_time of creatures.json.
##
##   ToadTongue.lash(toad_model, point, 0.12, 0.30)

static var _shape: ArrayMesh
var _from: Node3D
var _to := Vector3.ZERO
var _out := 0.0


static func lash(model: Node3D, to: Vector3, out := 0.12, hold := 0.18, back := 0.22) -> ToadTongue:
	var t := ToadTongue.new()
	t.mesh = _make()
	t.top_level = true
	t._from = model.find_child("MARK_mouth", true, false)
	t._to = to
	t._from.add_child(t)
	var tw := t.create_tween()
	tw.tween_property(t, "_out", 1.0, out).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(hold)
	tw.tween_property(t, "_out", 0.0, back).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(t.queue_free)
	t._process(0.0)
	return t


func _process(_d: float) -> void:
	var a := _from.global_position
	var v := (_to - a) * maxf(_out, 0.02)
	var up := Vector3.UP if absf(v.normalized().y) < 0.95 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(v, up).scaled_local(Vector3(1.0, 1.0, v.length())), a)


## Length 1 along -Z.
static func _make() -> ArrayMesh:
	if _shape:
		return _shape
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [[0.0, 0.11], [0.15, 0.075], [0.5, 0.055], [0.86, 0.06], [0.91, 0.12], [0.96, 0.135], [0.99, 0.10], [1.0, 0.0]]
	var n := 10
	for i in ring.size():
		for k in n + 1:
			var a := TAU * k / n
			st.set_uv(Vector2(float(k) / n, ring[i][0] * 6.0))
			st.add_vertex(Vector3(cos(a) * ring[i][1], sin(a) * ring[i][1] * 0.7, -ring[i][0]))
	for i in ring.size() - 1:
		for k in n:
			var p := i * (n + 1) + k
			for j in [p, p + 1, p + n + 1, p + 1, p + n + 2, p + n + 1]:
				st.add_index(j)
	st.generate_normals()
	_shape = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.10, 0.13)
	m.roughness = 0.18
	m.emission_enabled = true
	m.emission = Color(0.20, 0.01, 0.02)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shape.surface_set_material(0, m)
	return _shape
