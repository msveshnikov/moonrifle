class_name Beacons
extends Node3D
## The old beacons of rings 2 to 4 (assets/data/beacons.json). A hero kindles a bowl, the night sends its beasts in waves; when the last one has
## fallen the beacon burns for good (Game.s.lit[level]) and its gift lies beside it. Who goes far away or falls lets it go out: nothing is lost,
## it can be kindled again. In a pair the waves live on the side that runs the beasts, the other one asks and is told (message "beacon").

const FILE := "res://assets/data/beacons.json"
const COLD := Color(0.55, 0.78, 1.0)
const NEAR := 2.6

static var _data := {}

var world: Node3D
var list := []                             ## {name, pos, waves, gift, node, fire, beam}
var active := -1
var wave := 0
var mine := false                          ## the waves are run here
var called := []                           ## Beast of the wave that is out
var _t := 0.0
var _far := 0.0
var _beam_mat: StandardMaterial3D


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


static func of(level: String) -> Array:
	return data().get(level, [])


static func left(level: String) -> int:
	return of(level).filter(func(b): return not Game.is_lit(level, b.name)).size()


static func make(w: Node3D, level: String) -> Beacons:
	var x := Beacons.new()
	x.name = "Beacons"
	x.world = w
	x.process_mode = Node.PROCESS_MODE_PAUSABLE
	for d in of(level):
		var o: Dictionary = d.duplicate()
		o.pos = LevelBuilder.v3(d.pos)
		x.list.append(o)
	return x


## The ground is known once the level is in the tree.
func _ready() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	for o in list:
		var g := _ground(o.pos)
		o.pos = g if g != Vector3.INF else o.pos
		var n := Node3D.new()
		n.name = o.name
		add_child(n)
		n.global_position = o.pos
		var bowl: Node3D = LevelBuilder._scene("architecture", "brazier").instantiate()
		KitMaterials.apply(bowl)
		n.add_child(bowl)
		for c in bowl.find_children("*", "GeometryInstance3D", true, false):
			c.visibility_range_end = 70.0
		var b := StaticBody3D.new()
		b.collision_layer = Hero.LAYER_WORLD
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.42
		cy.height = 1.2
		cs.shape = cy
		cs.position.y = 0.6
		b.add_child(cs)
		n.add_child(b)
		o["node"] = n
		if Game.is_lit(world.level_id, o.name):
			_show(o, 1.0)
	ready_now = true


var ready_now := false


func _ground(p: Vector3) -> Vector3:
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 5.0, Hero.LAYER_WORLD))
	return h.position if h else Vector3.INF


## 0: cold, 0..1: kindled, 1: burns for good, with a beam that is seen over the trees.
func _show(o: Dictionary, k: float) -> void:
	if not o.has("fire"):
		var f := Effects._halo({"color": [COLD.r, COLD.g, COLD.b], "energy": 0.8, "texture": "fx_halo", "size": [3.0, 3.0], "view_range": 90.0}, {})
		o.node.add_child(f)
		f.position.y = 1.35
		var l := OmniLight3D.new()
		l.light_color = COLD
		l.omni_range = 11.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 34.0
		l.distance_fade_length = 10.0
		o.node.add_child(l)
		l.position.y = 2.2
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.75
		c.bottom_radius = 0.22
		c.height = 34.0
		c.radial_segments = 12
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		c.material = _beam()
		m.mesh = c
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.node.add_child(m)
		m.position.y = 18.2
		o["fire"] = f
		o["lamp"] = l
		o["beam"] = m
	o.fire.visible = k > 0.0
	o.lamp.visible = k > 0.0
	o.fire.scale = Vector3.ONE * (1.4 + 2.0 * k)
	o.lamp.light_energy = 1.0 + 2.2 * k
	o.beam.visible = k >= 1.0


func _beam() -> StandardMaterial3D:
	if _beam_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(COLD.r, COLD.g, COLD.b, 0.0))
		g.set_color(1, Color(COLD.r, COLD.g, COLD.b, 0.34))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 4
		t.height = 128
		t.fill_from = Vector2(0, 0)
		t.fill_to = Vector2(0, 0.5)              # the side of a cylinder is the upper half of its map
		_beam_mat = StandardMaterial3D.new()
		_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam_mat.disable_fog = true
		_beam_mat.albedo_texture = t
	return _beam_mat


# ------------------------------------------------------------------ what a hero does
## The bowl within reach that can be kindled, or -1.
func here(p: Vector3) -> int:
	if not ready_now or active >= 0 or Game.cleared(world.level_id):
		return -1
	for i in list.size():
		if not Game.is_lit(world.level_id, list[i].name) and p.distance_to(list[i].pos) < NEAR:
			return i
	return -1


func kindle(i: int) -> void:
	if i < 0 or i >= list.size() or active >= 0 or not ready_now or Game.is_lit(world.level_id, list[i].name):
		return
	if not world.coop.owner_here:
		world.coop.beacon_ask(i)
		return
	mine = true
	called.clear()
	_far = 0.0
	_stage(i, 1)
	_t = 1.2


## Told by the side that runs the waves; also how that side shows it to itself.
func _stage(i: int, w: int) -> void:
	if i < 0 or i >= list.size():
		return
	var o: Dictionary = list[i]
	if w <= 0:
		active = -1
		wave = 0
		mine = false
		if not Game.is_lit(world.level_id, o.name):
			_show(o, 0.0)
			Sfx.play_at("melt", o.pos, 0.0, 0.7)
			world.ui.toast(Tx.t("beacon_out"), UiKit.DIM)
	else:
		if active != i:
			Sfx.play_at("ignite", o.pos, 2.0, 0.8)
		active = i
		wave = w
		_show(o, 0.25 * w)
		Sfx.play_at("circle", o.pos, -4.0, 0.7 + 0.1 * w)
		world.ui.toast(Tx.t("beacon_wave", [w, o.waves.size()]), UiKit.MOON)
	if world.coop.owner_here:
		world.coop.beacon_tell(i, w)


func told(i: int, w: int) -> void:
	if not world.coop.owner_here and ready_now:
		_stage(i, w)


## Burns for good: on both sides, each hero finds a gift.
func burns(n: String) -> void:
	for i in list.size():
		var o: Dictionary = list[i]
		if o.name != n or not o.has("node"):
			continue
		if active == i:
			active = -1
			wave = 0
			mine = false
		_show(o, 1.0)
		o.beam.scale = Vector3(0.1, 1, 0.1)
		o.beam.create_tween().tween_property(o.beam, "scale", Vector3.ONE, 1.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		Sfx.play_at("circle", o.pos, 3.0)
		Sfx.play("room_lit", -4.0)
		Effects.burst(world.level, "anvil_runes", o.pos + Vector3.UP * 1.4, {"amount": 2.0, "color": [COLD.r, COLD.g, COLD.b]})
		var all := list.size()
		world.ui.toast(Tx.t("beacon_burns", [all - left(world.level_id), all]), UiKit.GOLD)
		var to := Beast._flat(world.hero.global_position - o.pos)
		for k in o.gift:
			if k != "crystal":                     # only trophies lie on the ground
				Game.give(k, int(o.gift[k]), true)
				world.ui.item_toast(k, int(o.gift[k]))
				continue
			world._drop(k, int(o.gift[k]), o.pos + (to.normalized() if to.length() > 0.2 else Vector3.BACK) * 1.7)


# ------------------------------------------------------------------ the waves
func _process(dt: float) -> void:
	if active < 0 or world.busy:
		return
	if not world.coop.owner_here:
		return
	if not mine:                                 # the one who ran them has gone: nobody knows whose beasts these are
		_stage(active, 0)
		return
	var o: Dictionary = list[active]
	var near := INF
	for h in get_tree().get_nodes_in_group("heroes"):
		if is_instance_valid(h) and h.alive and h.visible:
			near = minf(near, h.global_position.distance_to(o.pos))
	_far = _far + dt if near > float(data().far) else 0.0
	if _far > float(data().far_s):
		_dismiss()
		_stage(active, 0)
		return
	called = called.filter(func(b): return is_instance_valid(b) and b.state != Beast.DEAD)
	_t -= dt
	var sent: bool = o.get("sent", 0) == wave
	if not sent:
		if _t <= 0.0:
			o["sent"] = wave
			_send(o)
			_t = float(data().wave_s)
		return
	if not called.is_empty() and (_t > 0.0 or wave >= o.waves.size()):
		return
	if wave >= o.waves.size():
		o["sent"] = 0
		var n: String = o.name
		Game.set_lit(world.level_id, n)
		burns(n)
		Game.save()
		world.check_ring()
		return
	_t = float(data().pause_s)
	_stage(active, wave + 1)


func _send(o: Dictionary) -> void:
	var who: Array = o.waves[wave - 1].duplicate()
	if Game.paired:
		who.append(who[0])
	var a := randf() * TAU
	for i in who.size():
		var b: Beast = world.send_beast(who[i], _place(o.pos, a + TAU * i / who.size()))
		if b:
			called.append(b)


## Open ground 9 m from the fire, nearer if it must be.
func _place(c: Vector3, a: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = Hero.LAYER_WORLD
	var low := float(world.hero.mire.get("slow", -99.0))
	for r in [9.0, 7.0, 5.0, 3.5]:
		for k in 12:
			var w: float = a + ceilf(k * 0.5) * (1.0 if k % 2 else -1.0) * TAU / 12.0
			var g := _ground(c + Vector3(sin(w), 0, cos(w)) * r)
			if g == Vector3.INF or absf(g.y - c.y) > 1.2 or g.y < low:
				continue
			q.transform.origin = g + Vector3.UP * 0.95
			q.motion = c + Vector3.UP * 1.9 - q.transform.origin
			if space.cast_motion(q)[0] > 0.8:
				return g
	return c + Vector3(sin(a), 0, cos(a)) * 3.0


func _dismiss() -> void:
	if active >= 0:
		list[active]["sent"] = 0
	for b in called:
		if is_instance_valid(b) and b.state != Beast.DEAD:
			Effects.burst(world.level, "anvil_runes", b.global_position + Vector3.UP * 0.8, {"amount": 1.0, "color": [1.0, 0.2, 0.2]})
			world.beasts.erase(b)
			b.queue_free()
	called.clear()
