class_name Effects
extends RefCounted
## Particle effects from assets/data/effects.json.
##   var fx := Effects.make("brew_steam")                       # Node3D, add it anywhere
##   var fx := Effects.make("embers", {"amount": 0.5, "box": [4, 1, 4]})     # fields of the kind can be replaced
##   Effects.burst(level, "anvil_strike", position)              # a one shot, frees itself
##   Effects.set_amount(fx, 0.3)                                 # 0 = off
##   Effects.light_sweep(level, ["INT_light_hall_1"], "lit_room")
##   Effects.quality = 0.5                                       # before building a level: half of the particles (phones)
## `amount` in an override is a factor on the amount of the kind. The fields are described in README.md.

const DB := "res://assets/data/effects.json"
const TEX := "res://assets/textures/%s.png"
const OVERRIDES := ["box", "radius", "inner", "height", "lifetime", "color", "points", "size", "energy", "offset"]

static var quality := 1.0
static var _db := {}
static var _cache := {}
static var _loot := {}


static func data() -> Dictionary:
	if _db.is_empty():
		_db = JSON.parse_string(FileAccess.get_file_as_string(DB))
	return _db


static func loot() -> Dictionary:
	if _loot.is_empty():
		_loot = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/loot.json"))
	return _loot


static func has(kind: String) -> bool:
	return data().kinds.has(kind)


static func clear_cache() -> void:
	_cache.clear()


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func make(kind: String, o := {}) -> Node3D:
	var k: Dictionary = data().kinds[kind].duplicate()
	var plain := true
	for f in OVERRIDES:
		if o.has(f):
			k[f] = o[f]
			plain = false
	var n: Node3D
	match k.get("type", "particles"):
		"halo":
			n = _halo(k, o)
		"particles":
			n = _particles(kind, k, o, plain)
		_:
			push_error("Effects.make: %s is not a node, call light_sweep()" % kind)
			return Node3D.new()
	n.name = "FX_" + kind
	n.set_meta("fx", kind)
	n.scale *= float(o.get("scale", 1.0))
	set_amount(n, float(o.get("amount", 1.0)) if not n is GPUParticles3D else 1.0)
	return n


## One-shot kinds free themselves; a looping one (trophy_glow) stays until its node is freed.
static func burst(parent: Node, kind: String, at: Vector3, o := {}) -> Node3D:
	var n := make(kind, o)
	parent.add_child(n)
	n.global_position = at
	if n is GPUParticles3D:
		if n.one_shot:
			n.finished.connect(n.queue_free)
		n.restart()
	return n


## 0 = off, 1 = everything the effect was built with.
static func set_amount(n: Node3D, a: float) -> void:
	n.visible = a > 0.001
	if n is GPUParticles3D:
		n.emitting = n.visible
		n.amount_ratio = clampf(a, 0.0, 1.0)


# ------------------------------------------------------------------ particles
static func _particles(kind: String, k: Dictionary, o: Dictionary, plain: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var one: bool = k.get("one_shot", false)
	p.amount = maxi(1, roundi(float(k.amount) * float(o.get("amount", 1.0)) * (1.0 if one else quality)))
	p.lifetime = k.lifetime
	p.one_shot = one
	p.explosiveness = k.get("explosiveness", 0.0)
	p.preprocess = 0.0 if one else float(k.lifetime)      # a level starts with its mist already there
	p.randomness = 0.4
	p.fixed_fps = 30
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _cache.has(kind) or not plain:
		var made := [_process(k), _mesh(k)]
		if not plain:
			p.process_material = made[0]
			p.draw_pass_1 = made[1]
		else:
			_cache[kind] = made
	if plain:
		p.process_material = _cache[kind][0]
		p.draw_pass_1 = _cache[kind][1]
	if k.get("align", "") == "velocity":
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	if k.has("view_range"):
		p.visibility_range_end = k.view_range
		p.visibility_range_end_margin = 2.0
	p.visibility_aabb = _bounds(k)
	return p


static func _bounds(k: Dictionary) -> AABB:
	var b := AABB(Vector3.ZERO, Vector3.ZERO)
	match k.shape:
		"box":
			b = AABB(-_v(k.box), _v(k.box) * 2.0)
		"sphere", "ring":
			b = AABB(-Vector3.ONE * float(k.radius), Vector3.ONE * float(k.radius) * 2.0)
		"points":
			b = AABB(_v(k.points[0]) if k.has("points") else Vector3.ZERO, Vector3.ZERO)
			for q in k.get("points", []):
				b = b.expand(_v(q))
	var g := _v(k.get("gravity", [0, 0, 0])).length()
	var reach: float = k.speed[1] * k.lifetime * 0.7 + 0.5 * g * k.lifetime * k.lifetime + k.size[1] * 0.7
	return b.grow(reach + 0.3)


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 4.0
	for q in points:
		c.add_point(Vector2(q[0], q[1]), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	var t := CurveTexture.new()
	t.curve = c
	t.width = 64
	return t


static func _process(k: Dictionary) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	match k.shape:
		"sphere":
			m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			m.emission_sphere_radius = k.radius
		"box":
			m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			m.emission_box_extents = _v(k.box)
		"ring":
			m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			m.emission_ring_axis = _v(k.get("axis", [0, 1, 0]))
			m.emission_ring_radius = k.radius
			m.emission_ring_inner_radius = k.get("inner", 0.0)
			m.emission_ring_height = k.get("height", 0.0)
		"points":
			var pts: Array = k.get("points", [[0, 0, 0]])
			var im := Image.create_empty(pts.size(), 1, false, Image.FORMAT_RGBF)
			for i in pts.size():
				im.set_pixel(i, 0, Color(pts[i][0], pts[i][1], pts[i][2]))
			m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
			m.emission_point_texture = ImageTexture.create_from_image(im)
			m.emission_point_count = pts.size()
	m.emission_shape_offset = _v(k.get("offset", [0, 0, 0]))
	m.direction = _v(k.get("direction", [0, 1, 0]))
	m.spread = k.get("spread", 0.0)
	m.initial_velocity_min = k.speed[0]
	m.initial_velocity_max = k.speed[1]
	m.gravity = _v(k.get("gravity", [0, 0, 0]))
	if k.has("damping"):
		m.damping_min = k.damping[0]
		m.damping_max = k.damping[1]
	if k.has("radial"):
		m.radial_velocity_min = k.radial[0]
		m.radial_velocity_max = k.radial[1]
	if k.has("turbulence"):
		m.turbulence_enabled = true
		m.turbulence_noise_strength = k.turbulence.strength
		m.turbulence_noise_scale = k.turbulence.scale
		m.turbulence_influence_min = 0.03
		m.turbulence_influence_max = 0.09
	m.scale_min = k.size[0] / k.size[1]          # the quad has the largest size
	m.scale_max = 1.0
	if k.has("size_curve"):
		m.scale_curve = _curve(k.size_curve)
	if k.has("spin"):
		m.angle_min = -180.0 if not k.texture == "fx_mist" else -12.0      # mist stays flat
		m.angle_max = -m.angle_min
		m.angular_velocity_min = k.spin[0]
		m.angular_velocity_max = k.spin[1]
	var f: Array = k.get("frames", [1, 1])
	if f[0] * f[1] > 1:
		m.anim_offset_max = 1.0
	var g := Gradient.new()
	var a: Array = k.alpha
	var gain: float = k.get("compat", {}).get("alpha", 1.0) if is_compat() else 1.0
	var end: Array = k.get("color_end", k.color)
	g.offsets = PackedFloat32Array(a.map(func(q): return q[0]))
	g.colors = PackedColorArray(a.map(func(q):
		var c := Color(1, 1, 1).lerp(Color(end[0] / maxf(k.color[0], 0.01), end[1] / maxf(k.color[1], 0.01), end[2] / maxf(k.color[2], 0.01)), q[0]) if k.has("color_end") else Color.WHITE
		c.a = minf(1.0, q[1] * gain)
		return c))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.use_hdr = true
	gt.width = 64
	m.color_ramp = gt
	return m


static func is_compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func _mesh(k: Dictionary) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(k.size[1], k.size[1] * float(k.get("stretch", 1.0)))
	if k.get("align", "") == "ground":
		q.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.albedo_texture = load(TEX % k.texture)
	var c := Color(k.color[0], k.color[1], k.color[2]).srgb_to_linear() * float(k.get("energy", 1.0))
	c.a = 1.0
	m.albedo_color = c.linear_to_srgb()
	if k.blend == "add":
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = true
	if k.get("align", "billboard") == "billboard":
		var f: Array = k.get("frames", [1, 1])
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = f[0]
		m.particles_anim_v_frames = f[1]
	if k.has("near_fade"):                          # no wall of fog in front of the lens
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = k.near_fade[0]
		m.distance_fade_max_distance = k.near_fade[1]
	q.material = m
	return q


# ------------------------------------------------------------------ halo
static func _halo(k: Dictionary, o: Dictionary) -> MeshInstance3D:
	var key := "halo %s %s" % [k.color, k.energy]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/materials/halo.gdshader")
		m.set_shader_parameter("tex", load(TEX % k.texture))
		m.set_shader_parameter("color", Color(k.color[0], k.color[1], k.color[2]))
		m.set_shader_parameter("energy", k.energy)
		var q := QuadMesh.new()
		q.material = m
		_cache[key] = q
	var mi := MeshInstance3D.new()
	mi.mesh = _cache[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = k.get("view_range", 40.0)
	var s: Variant = o.get("size", k.size)
	var w := Vector2(s, s) if not s is Array else Vector2(s[0], s[1])
	mi.scale = Vector3(w.x, w.y, w.x)
	mi.custom_aabb = AABB(-Vector3.ONE * 0.7, Vector3.ONE * 1.4)
	return mi


# ------------------------------------------------------------------ the room lights up
## Lamps of `groups` (INT_light_*, "base") catch fire one after another, by their distance from the first group. With to_preset the
## ambient light moves to that preset. Afterwards the lamps have the energy of the level's preset. Returns the tween.
static func light_sweep(level: Node3D, groups: Array, to_preset := "", from := Vector3.INF) -> Tween:
	var k: Dictionary = data().kinds.room_lights_up
	var at := from
	if at == Vector3.INF:
		var m := level.find_child(groups[0], true, false) as Node3D
		at = m.global_position if m else Vector3.ZERO
	var tw := level.create_tween().set_parallel(true)
	tw.tween_interval(0.01)
	for n: Node3D in LevelBuilder.light_nodes(level):
		if not n.get_meta("light_group") in groups or n.get_meta("lit", false):
			continue
		var wait := n.global_position.distance_to(at) / float(k.speed)
		var lamps := n.find_children("LIGHT_*", "Light3D", true, false)
		var full := lamps.map(func(l): return l.get_meta("energy", l.light_energy))
		tw.tween_callback(func():
			LevelBuilder.set_node_lit(n, true)
			var flame := n.find_child("FLAME_*", true, false) as MeshInstance3D
			burst(level, k.spark, flame.global_transform * flame.get_aabb().get_center() if flame else n.global_position)).set_delay(wait)
		for i in lamps.size():
			var l: Light3D = lamps[i]
			tw.tween_method(func(f: float):
				l.set_meta("energy", full[i] * f)
				l.light_energy = full[i] * f, 0.0, float(k.overshoot), 0.18).set_delay(wait)
			tw.tween_method(func(f: float):
				l.set_meta("energy", full[i] * f)
				l.light_energy = full[i] * f, float(k.overshoot), 1.0, float(k.settle)).set_delay(wait + 0.18)
	_wave(level, at, k, tw)
	if to_preset != "":
		var e: Environment = (level.get_node("Environment") as WorldEnvironment).environment
		var p: Dictionary = level.get_meta("layout").lighting.presets[to_preset]
		var t: float = k.ambient_time
		tw.tween_property(e, "ambient_light_color", LevelBuilder.col(p.ambient), t)
		tw.tween_property(e, "ambient_light_energy", p.ambient_energy, t)
		tw.tween_property(e, "adjustment_saturation", p.saturation, t)
		tw.tween_property(e, "tonemap_exposure", p.exposure, t)
	return tw


## A warm ring on the floor and a lamp that grows with it.
static func _wave(level: Node3D, at: Vector3, k: Dictionary, tw: Tween) -> void:
	var root := Node3D.new()
	root.name = "FX_wave"
	level.add_child(root)
	var hit := level.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 4.0))
	root.global_position = Vector3(at.x, (hit.position.y if hit else at.y - 1.0) + 0.04, at.z)
	var c := Color(k.ring[0], k.ring[1], k.ring[2])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = load(TEX % k.texture)
	var ring := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.material = m
	ring.mesh = q
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var lamp := OmniLight3D.new()
	lamp.light_color = c
	lamp.position.y = 1.6
	root.add_child(lamp)
	var r: float = k.radius
	tw.tween_method(func(f: float):
		ring.scale = Vector3.ONE * maxf(0.05, r * 2.0 * f)
		m.albedo_color = Color(c.r, c.g, c.b, k.ring_energy * pow(1.0 - f, 1.4))
		lamp.omni_range = 2.0 + r * f
		lamp.light_energy = float(k.wave_energy) * (1.0 - f) * minf(1.0, f * 8.0), 0.0, 1.0, r / float(k.speed))
	tw.tween_callback(root.queue_free).set_delay(r / float(k.speed) + 0.05)
