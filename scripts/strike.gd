class_name Strike
extends Node3D
## One drawn attack: a sign on the ground, then a ring, roots, a wave, bolts, a beam, falling moon stones, a screech or a tongue.
## The owner of the beast starts it with Beast.cast(); the partner's side builds the same one from the same numbers and seed. Every side
## judges only the hero of its own screen, on its own picture: whoever jumps in time on his screen has jumped.
##
##   Strike.make(beast, spec, from, yaw, at, seed)
## spec is an attack of bosses.json: {clip, kind, windup, reach_m, damage, ...}. Until `windup` it is only a sign, and a beast that
## is made to reel in that time loses the attack.
##
## What it means for the hero: jump over a ring, step out of a red field, stand in a gap of the wave, put a stone between him and a beam.

const RED := Color(1.0, 0.16, 0.12)
const ROOT := "root_barrier"

const LEO_BEARS := 0.65
const MERCY := 0.1                          ## so much weaker a boss hits after every fall before it, four times at most

var a := {}
var by: Beast
var from := Vector3.ZERO
var yaw := 0.0
var at := Vector3.ZERO
var t := 0.0
var wind := 0.0
var done := false                          ## the hero of this screen has had his share
var rng := RandomNumberGenerator.new()
var things := []                           ## roots, bolts, stones: {node, pos, t, ...}
var hurts := 0                             ## for the tests
var tint := RED

var _life := 6.0
var _sign: MeshInstance3D
var _shape: MeshInstance3D
var _mat: StandardMaterial3D
var _went := false
var _dir := Vector3.BACK
var _aim := Vector3.ZERO


static func make(b: Beast, spec: Dictionary, p: Vector3, y: float, q: Vector3, s: int) -> Strike:
	if spec.is_empty() or not b.is_inside_tree():
		return null
	var x := Strike.new()
	x.a = spec
	x.by = b
	x.from = p
	x.yaw = y
	x.at = q
	x.rng.seed = s
	x.wind = float(spec.get("windup", 0.0))
	x._dir = Vector3(sin(y), 0, cos(y))
	x.name = "Strike"
	x.process_mode = Node.PROCESS_MODE_PAUSABLE
	x.add_to_group("strikes")
	b.get_parent().add_child(x)
	x.global_transform = Transform3D.IDENTITY
	x._begin()
	return x


# ------------------------------------------------------------------ helpers
## The hero whose bites are counted on this screen.
func me() -> Hero:
	for h: Hero in get_tree().get_nodes_in_group("heroes"):
		if not h.puppet:
			return h if h.alive and not h.frozen else null
	return null


func ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 6.0, Hero.LAYER_WORLD)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if h else p


func covered(p: Vector3, q: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, Hero.LAYER_WORLD)).is_empty()


func bite(h: Hero, amount: float, origin: Vector3) -> bool:
	hurts += 1
	var boss := is_instance_valid(by) and by is Boss
	if boss:
		amount *= 1.0 - MERCY * minf(float(Game.s.falls.get(Game.s.level, 0)), 4.0)
	if boss and h.who == "leo":                # he has to stand close to it
		amount *= LEO_BEARS
	var blocked := h.hurt(amount, origin, by if is_instance_valid(by) and a.get("kind") in ["melee", "grab"] else null)
	if not blocked:
		Sfx.play_at("bite", h.global_position, -2.0)
	return not blocked


static func glow_mat(c: Color, tex := "", add := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	m.albedo_color = c
	if tex != "":
		m.albedo_texture = load("res://assets/textures/%s.png" % tex)
	return m


func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## A sector on the ground that follows it: bright at the rim, faint inside. arc in degrees.
func _field(p: Vector3, face: float, r: float, arc: float, inner := 0.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(8, int(arc / 12.0))
	var rows := [inner, lerpf(inner, r, 0.55), r * 0.93, r]
	var alpha := [0.05, 0.16, 0.75, 0.0] if inner == 0.0 else [0.0, 0.5, 0.8, 0.0]
	var h := []
	for i in n + 1:
		var w := face + deg_to_rad(-arc * 0.5 + arc * i / n)
		for k in 4:
			var q := p + Vector3(sin(w), 0, cos(w)) * maxf(rows[k], 0.05)
			q = ground(q) if k == 1 or k == 2 else Vector3(q.x, (h[-1] as Vector3).y if k == 3 else p.y, q.z)
			q.y = clampf(q.y, p.y - 0.8, p.y + 0.8)
			h.append(q)
			st.set_color(Color(1, 1, 1, alpha[k] * (1.0 if arc > 350.0 or (i > 0 and i < n) else 0.3)))
			st.add_vertex(q + Vector3.UP * 0.07)
	for i in n:
		for k in 3:
			var o := i * 4 + k
			for j in [o, o + 1, o + 4, o + 1, o + 5, o + 4]:
				st.add_index(j)
	return _mesh(st.commit(), glow_mat(tint))


func _lit(mi: MeshInstance3D, power: float) -> void:
	(mi.material_override as StandardMaterial3D).albedo_color = Color(tint.r * power, tint.g * power, tint.b * power, 1.0)


# ------------------------------------------------------------------ the beginning: signs
func _begin() -> void:
	tint = Color(a.color[0], a.color[1], a.color[2]) if a.has("color") else RED
	match str(a.kind):
		"melee", "grab":
			_sign = _field(from, yaw, float(a.reach_m), float(a.arc))
		"ring":
			if a.get("under_hero", false):
				wind = float(a.sign_s)
				from = ground(at)
			_sign = _field(from, 0.0, float(a.reach_m), 360.0)
		"wall":
			if a.has("speed_mps"):
				_plan_wave()
			else:
				_plan_roots()
		"bolt":
			_plan_bolts()
		"rain":
			_plan_rain()
		"beam":
			_plan_beam()
		"screech":
			_sign = _field(from, 0.0, float(a.reach_m), 360.0)
		"tongue":
			var d := Beast._flat(at - from)
			at = from + d.normalized() * minf(d.length() + 0.6, float(a.reach_m)) + Vector3.UP * (at.y - from.y)
			_sign = _strip(from, at, float(a.width))
		_:
			_life = 0.1
	if _sign:
		_lit(_sign, 0.0)


func _strip(p: Vector3, q: Vector3, w: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := Beast._flat(q - p).normalized().cross(Vector3.UP) * w
	for i in 9:
		var c := ground(p.lerp(q, i / 8.0)) + Vector3.UP * 0.08
		for s in [-1.0, 1.0]:
			st.set_color(Color(1, 1, 1, 0.55))
			st.add_vertex(c + side * s)
	return _mesh(st.commit(), glow_mat(tint))


func _stopped() -> bool:
	return not is_instance_valid(by) or by.state == Beast.DEAD or (by.state == Beast.STAGGER and by.open_t > 0.0)


func _process(dt: float) -> void:
	dt *= by.pace if is_instance_valid(by) else 1.0
	t += dt
	if t < wind and _stopped():
		queue_free()
		return
	if _sign:
		if t < wind:
			_lit(_sign, 0.2 + 0.9 * pow(t / maxf(wind, 0.01), 2.0) + (0.5 if fmod(t, 0.16) < 0.08 and t > wind - 0.35 else 0.0))
		else:
			_lit(_sign, maxf(0.0, 1.6 - (t - wind) * 6.0))
	match str(a.kind):
		"melee", "grab": _melee()
		"ring": _ring()
		"wall": _wave(dt) if a.has("speed_mps") else _roots(dt)
		"bolt": _bolts(dt)
		"rain": _rain()
		"beam": _beam()
		"screech": _screech()
		"tongue": _tongue()
	if t > _life:
		queue_free()


# ------------------------------------------------------------------ a swipe, a grip
func _melee() -> void:
	_life = wind + 0.5
	if t < wind or done:
		return
	var h := me()
	if h and t < wind + 0.14:
		var d := Beast._flat(h.global_position - from)
		if d.length() < float(a.reach_m) and absf(h.global_position.y - from.y) < 3.0 and (d.length() < 0.8 or rad_to_deg(d.angle_to(_dir)) < float(a.arc) * 0.5):
			done = true
			if bite(h, float(a.damage), from) and a.kind == "grab":
				h.stun(1.3)
	elif h:
		done = true
	if not _went:
		_went = true
		Sfx.play_at("swing_heavy", from, 2.0, 0.7)
		Game.shake = maxf(Game.shake, 0.25)


# ------------------------------------------------------------------ the ring: jump over it
func _ring() -> void:
	var v := float(a.get("ring_speed", 7.0))
	var far := float(a.get("ring_m", 5.0))
	_life = wind + far / v + 0.25
	if t < wind:
		return
	if not _went:
		_went = true
		Sfx.play_at("slam", from, 4.0, 0.8)
		Game.shake = maxf(Game.shake, 0.6)
		ShotFx._lamp(get_parent(), from + Vector3.UP * 0.6, tint, 6.0, 9.0, 0.5)
		Effects.burst(get_parent(), "anvil_strike", from + Vector3.UP * 0.2, {"color": [tint.r, tint.g, tint.b], "amount": 2.0, "scale": 1.8})
		_shape = _mesh(_hoop(), glow_mat(tint, "fx_streak"))
		_shape.global_position = from
		var h := me()                             # right under the fist nothing helps but the roll
		if h and Beast._flat(h.global_position - from).length() < float(a.reach_m) * 0.8 and absf(h.global_position.y - from.y) < 1.6:
			done = true
			bite(h, float(a.damage), from)
	var r := float(a.reach_m) * 0.5 + (t - wind) * v
	_shape.scale = Vector3(r, 1.0 - 0.5 * r / far, r)
	var fade := clampf((far - r) * 1.2, 0.0, 1.0)
	(_shape.material_override as StandardMaterial3D).albedo_color = Color(tint.r * 1.6, tint.g * 1.6, tint.b * 1.6, fade)
	if done or r > far:
		return
	var h := me()
	if h:
		var d := Beast._flat(h.global_position - from).length()
		if absf(d - r) < 0.5 and absf(h.global_position.y - ground(h.global_position + Vector3.UP * 0.2).y) < 0.42 and absf(h.global_position.y - from.y) < 1.6:
			done = true
			bite(h, float(a.damage) * lerpf(1.0, 0.6, r / far), from)


## A low burning wall, radius 1: bright at the ground, nothing at the top.
static func _hoop() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	for i in n + 1:
		var w := TAU * i / n
		var c := Vector3(sin(w), 0, cos(w))
		for k in 3:
			st.set_uv(Vector2(i * 0.5, k * 0.5))
			st.set_color(Color(1, 1, 1, [0.95, 0.5, 0.0][k]))
			st.add_vertex(c * [1.0, 1.0, 1.03][k] + Vector3.UP * [-0.25, 0.25, 0.8][k])
	for i in n:
		for k in 2:
			var o := i * 3 + k
			for j in [o, o + 1, o + 3, o + 1, o + 4, o + 3]:
				st.add_index(j)
	return st.commit()


# ------------------------------------------------------------------ roots: they stand for a while, fire takes them away
func _plan_roots() -> void:
	var n := int(a.count)
	_life = wind + float(a.life) + 1.4
	var d := Beast._flat(at - from)
	var far := clampf(d.length(), 3.0, float(a.reach_m))
	var mid := atan2(d.x, d.z)
	for i in n:                                     # an arc behind the prey, open at one side
		var w := mid + (i - (n - 1) * 0.5) * 2.5 / far
		var p := ground(from + Vector3(sin(w), 0, cos(w)) * (far + (0.0 if i % 2 else 0.7)))
		var s := _field(p, 0.0, 1.35, 360.0)
		_lit(s, 0.0)
		things.append({"pos": p, "sign": s, "yaw": w + rng.randf_range(-0.3, 0.3), "up": wind + 0.09 * i, "node": null, "gone": false})


func _roots(_dt: float) -> void:
	for x in things:
		if t < x.up:
			_lit(x.sign, 0.25 + 1.2 * pow(t / x.up, 3.0))
			continue
		if x.node == null:
			_lit(x.sign, 0.0)
			x.node = _root(x.pos, x.yaw)
			Sfx.play_at("roots", x.pos, 0.0, rng.randf_range(0.9, 1.15))
			var h := me()
			if h and not done and Beast._flat(h.global_position - x.pos).length() < 1.35 and absf(h.global_position.y - x.pos.y) < 1.5:
				done = true
				bite(h, float(a.damage), x.pos)
		if not x.gone and (t > wind + float(a.life) or not is_instance_valid(by) or by.state == Beast.DEAD):
			_fall(x)


func _root(p: Vector3, w: float) -> Node3D:
	var n := (load("res://assets/props/%s.gltf" % ROOT) as PackedScene).instantiate() as Node3D
	for c in n.find_children("*", "StaticBody3D", true, false):
		c.queue_free()
	add_child(n)
	n.global_position = p + Vector3.DOWN * 2.0
	n.rotation.y = w + PI * 0.5
	n.scale = Vector3(0.62, 0.72, 0.8)
	var tw := n.create_tween()
	tw.tween_property(n, "global_position:y", p.y - 0.15, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var body := StaticBody3D.new()
	body.collision_layer = Hero.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var cap := CylinderShape3D.new()
	cap.radius = 0.85
	cap.height = 2.4
	cs.shape = cap
	body.add_child(cs)
	add_child(body)
	body.global_position = p + Vector3.UP * 1.0
	n.set_meta("body", body)
	Effects.burst(get_parent(), "harvest", p + Vector3.UP * 0.3, {"color": [0.5, 0.3, 0.2], "amount": 1.4, "scale": 1.2})
	return n


func _fall(x: Dictionary, burnt := false) -> void:
	x.gone = true
	var n: Node3D = x.node
	if n == null or not is_instance_valid(n):
		return
	(n.get_meta("body") as Node).queue_free()
	if burnt:
		n.add_child(Effects.make("fire_sparks", {"amount": 3.0, "scale": 1.6}))
		Sfx.play_at("ignite", x.pos, 2.0)
	var tw := n.create_tween()
	if burnt:
		tw.tween_interval(0.5)
	tw.tween_property(n, "global_position:y", n.global_position.y - 2.6, 0.9).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)


## Fire (or a heavy blow) meets roots somewhere: the place of what went, or null.
static func burn(tree: SceneTree, p: Vector3, how: String) -> Variant:
	if how not in ["fire", "burst", "heavy"]:
		return null
	for s: Strike in tree.get_nodes_in_group("strikes"):
		for x in s.things:
			if x.has("up") and x.get("node") and not x.gone and Beast._flat(x.pos - p).length() < (1.7 if how != "burst" else 3.0) and absf(p.y - x.pos.y) < 3.0:
				s._fall(x, true)
				return x.pos
	return null


# ------------------------------------------------------------------ a wall of water with gaps
func _plan_wave() -> void:
	var w := float(a.width)
	var d := Beast._flat(at - from).normalized()
	_dir = d if d.length() > 0.1 else _dir
	_life = wind + float(a.reach_m) / float(a.speed_mps) + 0.4
	var n := int(w / 1.5)
	var gaps := {}
	while gaps.size() < int(a.gaps):
		var g := rng.randi_range(0, n - 2)
		gaps[g] = true
	var side := _dir.cross(Vector3.UP)
	_sign = _strip(from + _dir * 2.0, from + _dir * float(a.reach_m) * 0.7, w * 0.5)
	for i in n:
		if gaps.has(i) or gaps.has(i - 1):
			continue
		var m := _mesh(_crest(), glow_mat(Color(0.25, 0.75, 0.6), "", false))
		m.visible = false
		things.append({"node": m, "off": side * ((i - (n - 1) * 0.5) * 1.5)})


static func _crest() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var pts := [[-1.3, -0.2, 0.0], [-0.5, 0.7, 0.55], [0.0, 1.45, 0.8], [0.35, 1.6, 1.0], [0.5, 1.2, 0.75], [0.35, 0.3, 0.6], [0.5, -0.2, 0.5]]
	for p in pts:
		for s in [-0.8, 0.8]:
			st.set_color(Color(0.10 + 0.75 * pow(p[2], 5.0), 0.30 + 0.6 * pow(p[2], 5.0), 0.26 + 0.6 * pow(p[2], 5.0), 0.35 + 0.6 * p[2]))
			st.add_vertex(Vector3(s, p[1], p[0]))
	return st.commit()


func _wave(_dt: float) -> void:
	if t < wind:
		return
	if not _went:
		_went = true
		Sfx.play_at("wave", from, 4.0)
	var go := 1.5 + (t - wind) * float(a.speed_mps)
	var h := me()
	for x in things:
		var p: Vector3 = from + x.off + _dir * go
		var n: MeshInstance3D = x.node
		n.visible = true
		n.global_transform = Transform3D(Basis(Vector3.UP, atan2(_dir.x, _dir.z)), Vector3(p.x, maxf(from.y - 0.1, p.y), p.z))
		n.scale.y = clampf(go * 0.4, 0.2, 1.0) * clampf((float(a.reach_m) - go) * 0.4, 0.05, 1.0)
		if h and not done:
			var d := Beast._flat(h.global_position - p)
			if absf(d.dot(_dir)) < 0.7 and absf(d.dot(_dir.cross(Vector3.UP))) < 0.85 and h.global_position.y - from.y < 1.3 and not covered(from + Vector3.UP * 0.8 + _dir, h.global_position + Vector3.UP * 0.8):
				done = true
				bite(h, float(a.damage), p - _dir)
				h.slow(1.5)


# ------------------------------------------------------------------ bolts of slime that leave puddles
func _plan_bolts() -> void:
	var n := int(a.count)
	var times: Array = by.info.clips[a.clip].get("cast_times", [wind])
	for i in n:
		var p := at + (Vector3.ZERO if i == 0 else Vector3(rng.randf_range(-2.6, 2.6), 0, rng.randf_range(-2.6, 2.6)))
		p = ground(p)
		var s := _field(p, 0.0, 1.3, 360.0)
		_lit(s, 0.0)
		things.append({"to": p, "sign": s, "go": float(times[mini(i, times.size() - 1)]), "node": null, "hit": -1.0, "bit": 0.0})
	_life = float(times[-1]) + 3.0 + float(a.get("puddle_s", 0.0))


func _bolts(dt: float) -> void:
	var h := me()
	for x in things:
		if t < x.go:
			_lit(x.sign, 0.25 * t / x.go)
			continue
		if x.node == null:
			var mouth := by.model.find_child("MARK_mouth", true, false) as Node3D if is_instance_valid(by) else null
			x.start = mouth.global_position if mouth else from + Vector3.UP * 2.0 + _dir
			var ball := SphereMesh.new()
			ball.radius = 0.26
			ball.height = 0.52
			ball.radial_segments = 10
			ball.rings = 5
			x.node = _mesh(ball, glow_mat(Color(0.35, 0.8, 0.45), "", false))
			x.fly = (x.start as Vector3).distance_to(x.to) / float(a.speed_mps)
			Sfx.play_at("spit", x.start, 1.0, rng.randf_range(0.9, 1.1))
		var k: float = (t - x.go) / x.fly
		if k < 1.0:
			x.node.global_position = (x.start as Vector3).lerp(x.to, k) + Vector3.UP * sin(k * PI) * x.fly * 1.6
			_lit(x.sign, 0.3 + k)
			continue
		if x.hit < 0.0:
			x.hit = t
			x.node.scale = Vector3(4.6, 0.12, 4.6)
			x.node.global_position = x.to + Vector3.UP * 0.05
			(x.node.material_override as StandardMaterial3D).albedo_color = Color(0.12, 0.42, 0.22, 0.8)
			_lit(x.sign, 0.12)
			Sfx.play_at("splash", x.to, 0.0)
			if h and Beast._flat(h.global_position - x.to).length() < 1.25 and absf(h.global_position.y - x.to.y) < 1.4:
				bite(h, float(a.damage), x.to)
		var left: float = float(a.get("puddle_s", 0.0)) - (t - float(x.hit))
		x.node.visible = left > 0.0
		x.node.scale = Vector3(4.6, 0.12, 4.6) * clampf(left, 0.01, 1.0)
		if left > 0.0 and h and Beast._flat(h.global_position - x.to).length() < 1.2 and h.on_ground:
			h.slow(0.3)
		elif left <= 0.0:
			_lit(x.sign, 0.0)


# ------------------------------------------------------------------ stones of the moon
func _plan_rain() -> void:
	var n := int(a.count)
	for i in n:
		var p := at if i == 0 else at + Vector3(sin(i * 2.4 + rng.randf()), 0, cos(i * 2.4 + rng.randf())) * rng.randf_range(1.5, 8.0)
		things.append({"to": ground(p), "sign": null, "go": wind + i * 0.17, "node": null, "hit": false})
	_life = wind + n * 0.17 + float(a.sign_s) + 0.9


func _rain() -> void:
	var r := float(a.radius)
	for x in things:
		if t < x.go:
			continue
		if x.sign == null:
			x.sign = _field(x.to, 0.0, r, 360.0)
			var c := PrismMesh.new()
			c.size = Vector3(0.7, 1.7, 0.7)
			x.node = _mesh(c, glow_mat(Color(0.55, 0.75, 1.0) if tint == RED else tint, "", false))
			x.node.rotation = Vector3(PI, rng.randf() * TAU, 0.25)
		var k: float = (t - x.go) / float(a.sign_s)
		_lit(x.sign, 0.2 + 1.1 * k * k if k < 1.0 else maxf(0.0, 1.6 - (k - 1.0) * 6.0))
		x.node.visible = k < 1.0 and k > 0.55
		x.node.global_position = x.to + Vector3(0.0, 24.0, 6.0) * (1.0 - k) / 0.45
		if k >= 1.0 and not x.hit:
			x.hit = true
			ShotFx.flash(get_parent(), x.to + Vector3.UP * 0.4, Color(0.6, 0.8, 1.0), r * 2.0, 0.25)
			Effects.burst(get_parent(), "anvil_strike", x.to + Vector3.UP * 0.2, {"color": [0.6, 0.8, 1.0], "amount": 1.5, "scale": 1.4})
			Sfx.play_at("moonfall", x.to, 1.0, rng.randf_range(0.9, 1.15))
			Game.shake = maxf(Game.shake, 0.2)
			var h := me()
			if h and not done and Beast._flat(h.global_position - x.to).length() < r and absf(h.global_position.y - x.to.y) < 2.0:
				done = true
				bite(h, float(a.damage), x.to)


# ------------------------------------------------------------------ the beam: a stone between them saves
func _plan_beam() -> void:
	_mat = glow_mat(tint)
	_shape = _mesh(_rod(), _mat)
	_life = wind + (1.35 if a.has("sweep") else 0.35)
	_aim = at + Vector3.UP * 1.0
	for i in int(a.get("decoys", 0)):              # shadows aim too, but only with light
		var w := yaw + (1.3 if i % 2 == 0 else -1.3) + rng.randf_range(-0.3, 0.3)
		var p := ground(at - Vector3(sin(w), 0, cos(w)) * 13.0) + Vector3.UP * 1.4
		things.append({"pos": p, "node": _mesh(_rod(), glow_mat(Color(0.5, 0.35, 0.9)))})


static func _rod() -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 0
	return c


func _muzzle() -> Vector3:
	if is_instance_valid(by):
		for n in ["MARK_muzzle", "MARK_mouth"]:
			var m := by.model.find_child(n, true, false) as Node3D
			if m:
				return m.global_position
	return from + Vector3.UP * 1.5


func _lay(n: MeshInstance3D, p: Vector3, q: Vector3, r: float) -> void:
	var d := q - p
	var l := maxf(d.length(), 0.05)
	var up := d / l
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	n.global_transform = Transform3D(Basis(side * r, up * l, side.cross(up) * r), (p + q) * 0.5)


## Where a ray ends: on a stone, on the ground or far away.
func _end(p: Vector3, dir: Vector3) -> Vector3:
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + dir * float(a.reach_m), Hero.LAYER_WORLD))
	return h.position if h else p + dir * float(a.reach_m)


func _beam() -> void:
	var m := _muzzle()
	var prey: Hero = by.hero if is_instance_valid(by) else null
	if a.has("sweep"):
		var k := clampf((t - wind) / 1.2, 0.0, 1.0)
		var w := yaw + deg_to_rad(float(a.sweep)) * (k - 0.5) * (1.0 if rng.seed % 2 else -1.0)
		var dir := Vector3(sin(w), -0.08, cos(w)).normalized()
		var e := _end(m, dir)
		_lay(_shape, m, e, 0.03 if t < wind else 0.22 + 0.05 * sin(t * 50.0))
		_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.5 if t < wind else 0.95)
		if t < wind:
			return
		if not _went:
			_went = true
			Sfx.play_at("wail", m, 4.0)
		var h := me()
		if h and not done:
			var c := h.global_position + Vector3.UP * 1.0
			var on := Geometry3D.get_closest_point_to_segment(c, m, e)
			if Beast._flat(on - c).length() < 0.6 and absf(on.y - c.y) < 1.6 and not covered(m, c):
				done = true
				bite(h, float(a.damage), from)
		return
	if t < wind - 0.28 and prey and prey.alive:      # the thin line follows, then it stands still: now move
		_aim = _aim.lerp(prey.global_position + Vector3.UP * 1.05, 0.25)
	var dir := (_aim - m).normalized()
	var e := _end(m, dir)
	for x in things:
		_lay(x.node, x.pos, _end(x.pos, (_aim - (x.pos as Vector3)).normalized()), 0.012)
		x.node.visible = t < wind
	if t < wind:
		var hot := t > wind - 0.28
		_lay(_shape, m, e, 0.03 if hot else 0.013)
		_mat.albedo_color = Color(1.0, 0.75, 0.6, 1.0) if hot else Color(tint.r, tint.g, tint.b, 0.35 + 0.4 * t / wind)
		return
	_lay(_shape, m, e, 0.09 * maxf(0.0, 1.0 - (t - wind) * 3.0) + 0.001)
	if _went:
		return
	_went = true
	Sfx.play_at("shot_boss", m, 5.0)
	ShotFx.flash(get_parent(), m, Color(1.0, 0.5, 0.35), 1.8, 0.15)
	Game.shake = maxf(Game.shake, 0.35)
	var h := me()
	var got := false
	if h:
		var c := h.global_position + Vector3.UP * 0.95
		var on := Geometry3D.get_closest_point_to_segment(c, m, e)
		got = on.distance_to(c) < 0.75
		if got:
			bite(h, float(a.damage), from)
	if a.get("breaks_cover", false):
		ShotFx.explosion(get_parent(), e, 2.4)
		Sfx.play_at("explosion", e, 0.0)
		if h and not got and h.global_position.distance_to(e) < 2.4:
			bite(h, float(a.damage) * 0.5, e)


# ------------------------------------------------------------------ the owl and the toad
func _screech() -> void:
	_life = wind + 0.6
	if t < wind or _went:
		return
	_went = true
	Sfx.play_at("screech", from + Vector3.UP * 2.0, 4.0)
	ShotFx._ring(get_parent(), from + Vector3.UP * 0.2, Color(0.7, 0.6, 1.0), float(a.reach_m), 0.45)
	var h := me()
	if h and h.global_position.distance_to(from) < float(a.reach_m) and not (h is HeroLeo and h.blocking()) \
			and not covered(from + Vector3.UP * 2.0, h.global_position + Vector3.UP * 1.5):
		h.stun(float(a.stun))


func _tongue() -> void:
	_life = wind + 0.8
	if t < wind or _went:
		return
	_went = true
	if is_instance_valid(by):
		ToadTongue.lash(by.model, at + Vector3.UP * 0.7)
	Sfx.play_at("tongue", from, 2.0)
	var h := me()
	if h:
		var on := Geometry3D.get_closest_point_to_segment(h.global_position, from, at)
		if Beast._flat(on - h.global_position).length() < float(a.width) + 0.3 and absf(h.global_position.y - from.y) < 1.8 and not covered(from + Vector3.UP * 0.8, h.global_position + Vector3.UP * 0.8):
			if bite(h, float(a.damage), from):
				h.pull(from + (h.global_position - from).normalized() * 1.6, 0.45)
				h.stun(0.45)
