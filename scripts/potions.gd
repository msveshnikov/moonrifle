class_name Potions
extends RefCounted
## The potions as things: the flask, the splash when one works, the shine around a hero. What they do is in Hero.enchant() and coop.json.

const IDS := ["potion_heal", "potion_moon", "potion_stone", "potion_speed", "potion_torch"]

static var _glass: ArrayMesh
static var _cork: ArrayMesh


## Turns a profile of [radius, height] around the axis.
static func _lathe(p: Array, sides := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		for k in p.size() - 1:
			var q := []
			for v in [[a, k], [b, k], [b, k + 1], [a, k + 1]]:
				q.append(Vector3(cos(v[0]) * p[v[1]][0], p[v[1]][1], sin(v[0]) * p[v[1]][0]))
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.set_smooth_group(0)
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## A round corked flask with glowing liquid, about 20 cm tall.
static func flask(item: String, size := 1.0) -> Node3D:
	if _glass == null:
		_glass = _lathe([[0.001, 0.0], [0.045, 0.004], [0.072, 0.03], [0.08, 0.065], [0.068, 0.1], [0.036, 0.128], [0.026, 0.145], [0.026, 0.168], [0.032, 0.172]])
		_cork = _lathe([[0.022, 0.155], [0.025, 0.2], [0.001, 0.204]], 10)
	var c := Game.item_color(item)
	var n := Node3D.new()
	var g := StandardMaterial3D.new()
	g.albedo_color = c.lerp(Color.BLACK, 0.35)
	g.roughness = 0.12
	g.metallic_specular = 0.9
	g.emission_enabled = true
	g.emission = c
	g.emission_energy_multiplier = 1.1
	g.rim_enabled = true
	g.rim = 1.0
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	var k := StandardMaterial3D.new()
	k.albedo_color = Color(0.42, 0.27, 0.15)
	k.roughness = 0.95
	k.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in [[_glass, g], [_cork, k]]:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.material_override = m[1]
		n.add_child(mi)
	var halo := ShotFx._quad(0.55, ShotFx._mat(c, "fx_glow", 0.5))
	halo.position.y = 0.07
	n.add_child(halo)
	n.scale = Vector3.ONE * size
	return n


static func splash(h: Hero, item: String) -> void:
	if not h.is_inside_tree():
		return
	var c := Game.item_color(item)
	var at := h.global_position + Vector3.UP * 1.0
	ShotFx.flash(h.get_parent(), at, c, 2.0, 0.35)
	ShotFx._lamp(h.get_parent(), at, c, 3.0, 6.0, 0.6)
	ShotFx._ring(h.get_parent(), h.global_position + Vector3.UP * 0.08, c, 1.5, 0.6)
	Effects.burst(h.get_parent(), "harvest", at, {"color": [c.r, c.g, c.b], "amount": 1.4, "scale": 1.0})
	Sfx.play_at("potion_work", at, 0.0, {"potion_heal": 1.0, "potion_moon": 1.18, "potion_stone": 0.75, "potion_speed": 1.35, "potion_torch": 0.9}.get(item, 1.0))


## Laid over the sword while it is charged.
static func blade_glow() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.42, 0.68, 1.0, 0.85)
	m.grow = true
	m.grow_amount = 0.008
	m.disable_fog = true
	return m


## Rings around the feet of a hero under a potion, one for each.
class Aura extends Node3D:
	var _rings := {}
	func show_of(h: Hero) -> void:
		for k in ["potion_stone", "potion_speed", "potion_torch"]:
			var on: bool = h.buffed(k)
			if on and not _rings.has(k):
				var q := ShotFx._quad(1.0, ShotFx._mat(Game.item_color(k), "fx_ring", 0.55), false)
				(q.mesh as QuadMesh).orientation = PlaneMesh.FACE_Y
				add_child(q)
				_rings[k] = q
			elif not on and _rings.has(k):
				_rings[k].queue_free()
				_rings.erase(k)
		var i := 0
		for k in _rings:
			var t := Time.get_ticks_msec() * 0.001
			var left: float = h.buffs[k]
			_rings[k].position.y = 0.06 + 0.02 * i
			_rings[k].scale = Vector3.ONE * (1.05 + 0.28 * i + 0.05 * sin(t * 2.6 + i))
			_rings[k].visible = left > 4.0 or fmod(left, 0.5) > 0.2      # it blinks before it is over
			i += 1
