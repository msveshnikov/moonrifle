class_name Telescope
extends Control
## The view through the telescope of the observatory: a small forest of its own, seen from the tower through a round lens.
## The four rings lie one behind the other from left to right, the moon hangs above them. Where a ring is free, the sun is up and animals
## walk about; in the first dark one its master waits; those behind it are only mist and eyes.
##   Mouse or finger: drag.  Keys: WASD.  Pad: right stick.  The buttons beside the lens (arrows, left stick) aim by themselves.
## The world of the castle goes on meanwhile, only its level is not drawn.

const AZ := {"outside": -46.0, "ring2": -17.0, "ring3": 14.0, "ring4": 45.0}
const DIST := {"outside": 72.0, "ring2": 84.0, "ring3": 98.0, "ring4": 114.0}
const RISE := {"outside": 8.5, "ring2": 9.0, "ring3": 9.5, "ring4": 11.5}
const BOSS := {"outside": "bear", "ring2": "leshy", "ring3": "mire", "ring4": "shooter"}
const FREE := {"outside": ["bear", "hare", "fox"], "ring2": ["stag", "hare", "squirrel"], "ring3": ["toad", "fox", "hedgehog"], "ring4": ["stag", "wolf", "hare"]}
const EYE := Vector3(0, 14, 0)
const MOON_AZ := -2.0
const MOON_UP := 27.0
const WIDE := 30.0

var world: Node3D
var station := {}
var first := false                          ## the first look ever: the cat sits before the lens
var spots := []                             ## {id, at, fov, yaw, pitch, state: dawn | night | far | moon, name, text, node, look}
var to := -1                                ## the spot the tube turns to by itself, -1: free
var here := -1                              ## the spot in the middle of the lens
var yaw := 0.0                              ## degrees, right is positive
var pitch := -12.0
var fov := WIDE

var _vp: SubViewport
var _cam: Camera3D
var _env: Environment
var _sun: DirectionalLight3D
var _key: SpotLight3D
var _mat: ShaderMaterial
var _lens: ColorRect
var _name: Label
var _what: Label
var _hint: Label
var _got: HBoxContainer
var _star: Button
var _tabs: Array[Button] = []
var _walkers := []
var _eyes := []
var _blur := 1.0
var _open := 0.0
var _idle := 0.0
var _speed := Vector2.ZERO
var _t := 0.0
var _roar := 2.6
var _shake := 0.0
var _cat: Node3D
var _made := false
var _hidden: Node3D


func _init(w: Node3D, d: Dictionary, first_look := false) -> void:
	world = w
	station = d
	first = first_look
	set_anchors_preset(Control.PRESET_FULL_RECT)      # before it has a parent, or the size stays 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plan()
	_page()
	_build()
	if is_instance_valid(world.level):           # one world at a time is enough for a phone
		_hidden = world.level
		_hidden.visible = false


func _exit_tree() -> void:
	if is_instance_valid(_hidden):
		_hidden.visible = true


# ------------------------------------------------------------------ what there is to see
func _plan() -> void:
	var near := true                             # the first dark ring can be seen, those behind it cannot
	for l: String in Game.RINGS:
		var up := Game.cleared(l)
		var a := deg_to_rad(AZ[l])
		var at := Vector3(sin(a) * DIST[l], RISE[l], -cos(a) * DIST[l])
		var tall := 4.3
		var text: String = Tx.t("sky_dawn")
		if not up:
			var who: String = BOSS[l]
			tall = maxf(float(CreatureVisuals.data(who).size_m[1]), 2.4) + 0.7
			text = Tx.t("sky_night", [Tx.t("sky_bear") if who == "bear" else str(CreatureVisuals.data(who)["name_" + Game.lang()])]) if near else Tx.t("sky_far")
		_spot(l, "dawn" if up else ("night" if near else "far"), at + Vector3.UP * tall * 0.36, tall * 1.95, Tx.t(l), text)
		near = near and up
	var m := deg_to_rad(MOON_AZ)
	var e := deg_to_rad(MOON_UP)
	_spot("moon", "moon", EYE + Vector3(sin(m) * cos(e), sin(e), -cos(m) * cos(e)) * 300.0, 74.0, Tx.t("scope_moon"), Tx.t("scope_moon_on" if Game.cleared("mother") else "scope_moon_still"))


func _spot(id: String, state: String, at: Vector3, height: float, title: String, text: String) -> void:
	var d := at - EYE
	spots.append({"id": id, "state": state, "at": at, "fov": rad_to_deg(2.0 * atan(height * 0.5 / d.length())), "yaw": rad_to_deg(atan2(d.x, -d.z)),
		"pitch": rad_to_deg(asin(d.normalized().y)), "name": title, "text": text, "node": null, "look": null})


# ------------------------------------------------------------------ the page
func _page() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/materials/scope_lens.gdshader")
	_mat.set_shader_parameter("brass", load("res://assets/textures/brass.jpg"))
	_lens = ColorRect.new()
	_lens.material = _mat
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_lens)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_bottom = -64
	v.offset_top = -64
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	_got = HBoxContainer.new()
	_got.alignment = BoxContainer.ALIGNMENT_CENTER
	_got.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_got.modulate.a = 0.0
	v.add_child(_got)
	_name = UiKit.shadowed(UiKit.label("", 34, UiKit.GOLD, "title"))
	_what = UiKit.shadowed(UiKit.label("", 21, UiKit.TEXT))
	_hint = UiKit.shadowed(UiKit.label(Tx.t("scope_hint"), 17, UiKit.DIM))
	for l: Label in [_name, _what, _hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	_name.modulate.a = 0.0
	_what.modulate.a = 0.0
	var left := _side(Control.PRESET_CENTER_LEFT, 22.0)
	for i in spots.size():
		var s: Dictionary = spots[i]
		var b := UiKit.button(s.name, aim.bind(i), 20)
		b.add_theme_color_override("font_color", {"dawn": UiKit.GOLD, "night": UiKit.MOON, "far": UiKit.DIM, "moon": UiKit.TEXT}[s.state])
		b.focus_entered.connect(aim.bind(i))
		left.add_child(b)
		_tabs.append(b)
	var right := _side(Control.PRESET_CENTER_RIGHT, -22.0)
	_star = UiKit.button("", catch_star, 19)
	_star.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_star)
	right.add_child(UiKit.button(Tx.t("back"), world.menus.back, 20))
	_star_text()
	var want := spots.size() - 1                  # the first dark ring; when all is well, the moon
	for i in range(spots.size() - 1, -1, -1):
		if spots[i].state == "night":
			want = i
	set_meta("first_focus", _tabs[want])
	yaw = spots[want].yaw + (24.0 if spots[want].yaw < 0.0 else -24.0)
	pitch = -4.0
	aim(want)


## The buttons stand beside the lens, not on it.
func _side(preset: Control.LayoutPreset, off: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(preset)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.grow_horizontal = Control.GROW_DIRECTION_END if off > 0.0 else Control.GROW_DIRECTION_BEGIN
	v.offset_left = off
	v.offset_right = off
	v.custom_minimum_size.x = 218
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	return v


func _star_text() -> void:
	var left: float = world.harvest_left(station.name)
	_star.text = Tx.t("star_light") if left <= 0.0 else Tx.t("star_wait", ["%d:%02d" % [int(left) / 60, int(left) % 60]])
	_star.disabled = left > 0.0 or _falling


# ------------------------------------------------------------------ the forest
func _build() -> void:
	var q := Game.quality()
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = Vector2i.ONE * [560, 720, 1000][q]
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	Game.apply_msaa(_vp)
	add_child(_vp)
	_mat.set_shader_parameter("view", _vp.get_texture())
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 900.0
	_cam.position = EYE
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_vp.add_child(_cam)
	_cam.make_current()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.01, 0.015, 0.05)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = q > 0
	_env.glow_intensity = 0.5
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_sun = DirectionalLight3D.new()
	_vp.add_child(_sun)
	_key = SpotLight3D.new()
	_key.spot_angle = 24.0
	_key.spot_range = 40.0
	_key.shadow_enabled = q > 0
	_key.shadow_bias = 0.25                       # less, and the flat ground is striped in the browser
	_key.shadow_normal_bias = 3.0
	_vp.add_child(_key)
	_sky()
	_ground()
	_trees(q)
	for s in spots:                               # one a frame: the page opens at once, and the lens is dark until then
		if s.id == "moon":
			continue
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_stage(s)
	if first or randf() < 0.2:
		_cat_before_lens()
	_made = true


func _sky() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/materials/scope_sky.gdshader")
	var day := Vector4.ZERO
	var az := Vector4.ZERO
	for i in 4:
		day[i] = 1.0 if spots[i].state == "dawn" else 0.0
		az[i] = deg_to_rad(spots[i].yaw)
	m.set_shader_parameter("day", day)
	m.set_shader_parameter("az", az)
	var ball := SphereMesh.new()
	ball.radius = 500.0
	ball.height = 1000.0
	ball.radial_segments = 48
	ball.rings = 24
	var sky := MeshInstance3D.new()
	sky.mesh = ball
	sky.material_override = m
	sky.position = EYE
	_vp.add_child(sky)
	var at: Vector3 = spots[4].at
	var moon := _card(null, 60.0, Color.WHITE)
	var face := ShaderMaterial.new()
	face.shader = load("res://assets/materials/scope_moon.gdshader")
	face.set_shader_parameter("face", load("res://assets/textures/moon.png"))
	moon.material_override = face
	moon.position = at
	_vp.add_child(moon)
	moon.look_at(EYE, Vector3.UP, true)
	spots[4].node = moon
	var halo := _card(load("res://assets/textures/fx_glow.png"), 170.0, Color(0.30, 0.38, 0.62, 0.55), true)
	halo.position = at + (at - EYE).normalized() * 4.0
	_vp.add_child(halo)
	halo.look_at(EYE, Vector3.UP, true)


## A picture that needs no light.
func _card(tex: Texture2D, size: float, tint: Color, add := false) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = tex
	m.albedo_color = tint
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Hills that rise towards the horizon, flat where something is to be seen.
static func height(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var y := maxf(0.0, r - 40.0) * 0.05 + sin(x * 0.071 + 1.3) * cos(z * 0.063) * 2.6 + sin(x * 0.19) * sin(z * 0.17 + 2.0) * 0.9
	for l in AZ:
		var a := deg_to_rad(AZ[l])
		var d := Vector2(x - sin(a) * DIST[l], z + cos(a) * DIST[l]).length()
		y = lerpf(RISE[l], y, smoothstep(9.0, 24.0, d))
	return y


func _ground() -> void:
	const N := 72
	const SIZE := 480.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N + 1:
		for i in N + 1:
			var x := (float(i) / N - 0.5) * SIZE
			var z := 24.0 - float(j) / N * 230.0
			st.set_uv(Vector2(x, z) / 5.0)
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in N:
		for i in N:
			var k := j * (N + 1) + i
			for o: int in [k, k + N + 1, k + 1, k + 1, k + N + 1, k + N + 2]:
				st.add_index(o)
	st.generate_normals()
	st.generate_tangents()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/ground_moss.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/ground_moss_n.jpg")
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	_vp.add_child(mi)


## Trees everywhere but in the clearings and in the line of sight. Grouped by direction, so that a narrow view draws few of them.
func _trees(q: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var groups := {}
	for i in [260, 420, 640][q]:
		var a := deg_to_rad(rng.randf_range(-78.0, 78.0))
		var r := sqrt(rng.randf_range(0.03, 1.0)) * 190.0
		var x := sin(a) * r
		var z := -cos(a) * r
		if _in_sight(x, z):
			continue
		var kind := "tree_fir_low" if rng.randf() < 0.6 else "tree_pine_low"
		_put(groups, kind, Vector3(x, height(x, z) - 0.2, z), rng.randf_range(0.55, 0.95), rng.randf() * 360.0)
	for l in AZ:                                  # the edge of every clearing
		var c := _at(l)
		for i in 24:
			var a := deg_to_rad(-AZ[l]) + deg_to_rad(rng.randf_range(-118.0, 118.0)) + PI
			var p := c + Vector3(sin(a), 0, cos(a)) * rng.randf_range(9.0, 15.0)
			if not _in_sight(p.x, p.z):
				_put(groups, "tree_fir_low" if i % 3 else "tree_pine_low", Vector3(p.x, height(p.x, p.z) - 0.2, p.z), rng.randf_range(0.6, 1.0), rng.randf() * 360.0)
	var wood := Node3D.new()
	_vp.add_child(wood)
	for k in groups:
		LevelBuilder._multimesh(wood, String(k).get_slice("|", 0), groups[k], k, {})


func _put(groups: Dictionary, kind: String, p: Vector3, size: float, turn: float) -> void:
	var k := "%s|%d" % [kind, int((rad_to_deg(atan2(p.x, -p.z)) + 90.0) / 20.0)]
	if not groups.has(k):
		groups[k] = []
	groups[k].append({"lib": "props", "pos": [p.x, p.y, p.z], "yaw": turn, "scale": size})


static func _at(l: String) -> Vector3:
	var a := deg_to_rad(AZ[l])
	return Vector3(sin(a) * DIST[l], RISE[l], -cos(a) * DIST[l])


static func _in_sight(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for l in AZ:
		var c := Vector2(_at(l).x, _at(l).z)
		if p.distance_to(c) < 8.5:
			return true
		var side := (p - c).dot(Vector2(-c.y, c.x).normalized())
		if p.length() > c.length() and side > 0.8 and side < 8.5:      # a gap behind it, for the sun
			return true
		var dir := c.normalized()
		var along := p.dot(dir)
		if along < c.length() and along > 0.0 and absf(p.dot(dir.orthogonal())) < 6.5:
			return true
	return false


# ------------------------------------------------------------------ the four places
func _stage(s: Dictionary) -> void:
	var l: String = s.id
	var n := Node3D.new()                         # its front, +Z, looks at the tower
	n.position = _at(l)
	n.rotation.y = -deg_to_rad(AZ[l])
	_vp.add_child(n)
	s.node = n
	match l:
		"outside":
			_thing(n, "props", "standing_stone", Vector3(-4.6, -0.1, -3.6), 20.0, 0.8)
			_thing(n, "props", "log", Vector3(4.4, 0, -1.5), 65.0)
			_thing(n, "props", "rock_moss", Vector3(5.6, 0, -4.2), 140.0)
			_thing(n, "props", "tree_oak_red", Vector3(-6.0, -0.2, -8.5), 30.0, 0.9)
			_thing(n, "props", "tree_oak_red", Vector3(11.0, -0.2, -9.0), 200.0, 0.8)
		"ring2":
			_thing(n, "props", "giant_tree", Vector3(-5.5, -0.3, -11.5), 40.0, 0.8)
			_thing(n, "props", "root_barrier", Vector3(-6.0, -0.1, -3.4), 25.0)
			_thing(n, "props", "mushroom_giant", Vector3(5.4, 0, -2.4), 10.0, 0.7)
			_thing(n, "props", "skull_lantern", Vector3(-4.4, 0, 0.6), 30.0)
		"ring3":
			_water(n, s.state == "dawn")
			_thing(n, "props", "tree_dead", Vector3(-6.4, -0.2, -4.0), 15.0)
			_thing(n, "props", "tree_dead", Vector3(6.8, -0.2, -5.6), 160.0, 0.9)
			_thing(n, "props", "mushroom_giant", Vector3(-4.6, 0.1, -1.2), 80.0, 0.5)
			_thing(n, "props", "hollow_log", Vector3(5.8, 0, -0.4), 70.0, 0.7)
		"ring4":
			_thing(n, "architecture", "first_castle", Vector3(-2.0, -0.4, -15.0), 0.0, 0.62)
			_thing(n, "architecture", "ritual_circle", Vector3(0, 0.12, 0), 0.0, 1.1)
			for g in [[-4.6, -1.8, 12.0], [4.4, -2.2, -14.0], [-3.4, 1.8, -8.0], [5.6, 0.8, 24.0]]:
				_thing(n, "props", "gravestone", Vector3(g[0], 0, g[1]), g[2])
	var rng := RandomNumberGenerator.new()
	rng.seed = l.hash()
	for i in 16:                                  # ferns
		var a := rng.randf() * TAU
		var p := Vector3(sin(a), 0, cos(a)) * rng.randf_range(4.2, 8.5)
		if absf(p.x) < 3.4 and p.z > -2.0:      # nothing before the beast
			continue
		_thing(n, "props", "fern_red" if rng.randf() < 0.5 else "fern", p, rng.randf() * 360.0, rng.randf_range(0.9, 1.7))
	match s.state:
		"dawn":
			_morning(n, l)
		"night":
			var b := CreatureVisuals.spawn(BOSS[l], 1.0)
			n.add_child(b)
			s.look = CreatureVisuals.of(b)
			s.look.player.play(s.look.info.clips.idle.name if s.look.info.clips.idle is Dictionary and s.look.info.clips.idle.has("name") else "idle")
			_sparks(n, Color(0.55, 0.75, 1.0), 14)
		"far":
			_mist(n)


func _thing(n: Node3D, lib: String, asset: String, at: Vector3, turn := 0.0, size := 1.0) -> Node3D:
	var x: Node3D = LevelBuilder._scene(lib, asset).instantiate()
	KitMaterials.apply(x)
	for c in x.find_children("*", "Node3D", true, false):
		if c is CollisionObject3D or c is OmniLight3D and Game.quality() == 0:
			c.queue_free()
	x.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turn)).scaled(Vector3.ONE * size), at)
	n.add_child(x)
	return x


func _water(n: Node3D, day: bool) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 7.0
	c.bottom_radius = 7.0
	c.height = 0.12
	c.radial_segments = 40
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.20, 0.34, 0.36) if day else Color(0.025, 0.06, 0.075)
	m.roughness = 0.12
	m.metallic = 0.3
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/ground_moss_n.jpg")
	m.normal_scale = 0.25
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = m
	mi.position.y = 0.08
	n.add_child(mi)


## The curse is gone: a low sun, golden dust, and the animals are animals again.
func _morning(n: Node3D, l: String) -> void:
	var glow := _card(load("res://assets/textures/fx_glow.png"), 40.0, Color(1.0, 0.55, 0.24, 0.42), true)
	glow.position = Vector3(4.8, 1.4, -52.0)
	n.add_child(glow)
	var disc := _card(load("res://assets/textures/fx_glow.png"), 9.0, Color(1.0, 0.88, 0.62), true)
	disc.position = glow.position + Vector3(0, 0, 0.5)
	n.add_child(disc)
	_sparks(n, Color(1.0, 0.80, 0.42), 26)
	var i := 0
	for k: String in FREE[l]:
		var b := CreatureVisuals.spawn(CreatureVisuals.by_day(k), 0.0)
		n.add_child(b)
		var look := CreatureVisuals.of(b)
		look.weak_glow = 0.0
		if i == 0:                                # the big one stands and grazes
			b.position = Vector3(-0.9, 0.0, 0.0)
			b.rotation.y = deg_to_rad(38.0)
			_clip(look, "eat" if look.player.has_animation("eat") else "idle")
			_walkers.append({"node": b, "look": look, "stand": true, "t": 4.0})
		else:                                     # the small ones run round it
			_clip(look, "walk")
			_walkers.append({"node": b, "look": look, "stand": false, "a": 2.1 * i, "r": 2.3 + 1.0 * i, "v": float(look.info.walk_speed) * (1.0 if i == 1 else -1.0), "t": 3.0 + i * 1.7, "rest": false})
		i += 1


func _clip(look: CreatureVisuals, n: String, blend := 0.3) -> void:
	if look.player and look.player.has_animation(n):
		look.player.play(n, blend)


func _sparks(n: Node3D, c: Color, count: int) -> void:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.0, 1.8, 3.0)
	p.position = Vector3(0, 2.0, 0.5)
	p.direction = Vector3(0.4, 0.6, 0)
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.12
	p.initial_velocity_max = 0.4
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.16
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = load("res://assets/textures/fx_glow.png")
	m.albedo_color = c
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	p.color_ramp = g
	n.add_child(p)


## Nobody can say what is there. It looks back.
func _mist(n: Node3D) -> void:
	for i in 7:
		var c := _card(load("res://assets/textures/fx_smoke.png"), 9.0 + i, Color(0.16, 0.17, 0.32, 0.62))
		c.position = Vector3((i - 3) * 2.1, 1.6 + 0.6 * sin(i * 2.0), 1.6 + 0.5 * (i % 3))
		n.add_child(c)
		_walkers.append({"mist": c, "x": c.position.x, "a": float(i)})
	var tall := float(CreatureVisuals.data(BOSS[_id_of(n)]).size_m[1])
	for x: float in [-0.24, 0.24]:
		var e := _card(load("res://assets/textures/fx_glow.png"), 0.95, Color(1.0, 0.16, 0.10), true)
		e.position = Vector3(x * tall * 0.42, tall * 0.62, 4.2)
		n.add_child(e)
		_eyes.append(e)


func _id_of(n: Node3D) -> String:
	for s in spots:
		if s.node == n:
			return s.id
	return "ring4"


## Somebody sits on the wrong end of the tube.
func _cat_before_lens() -> void:
	_cat = CreatureVisuals.spawn("felix", 0.0)
	_cam.add_child(_cat)
	_cat.position = Vector3(0.02, -0.36, -0.86)
	_cat.rotation.y = deg_to_rad(-14.0)
	var look := CreatureVisuals.of(_cat)
	if look and look.player:
		var list := look.player.get_animation_list()
		for c in ["sit", "sit_idle", "idle"]:
			if c in list:
				look.player.play(c)
				break
	var lamp := OmniLight3D.new()
	lamp.omni_range = 2.0
	lamp.light_energy = 1.6
	lamp.position = Vector3(-0.35, 0.3, 0.1)
	lamp.light_color = Color(1.0, 0.8, 0.6)
	_cam.add_child(lamp)
	var tw := create_tween()
	tw.tween_interval(1.7)
	tw.tween_callback(func(): Sfx.play("meow", -4.0))
	tw.tween_interval(0.35)
	tw.tween_property(_cat, "position", Vector3(0.55, -1.5, -0.7), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_cat.queue_free()
		lamp.queue_free()
		_cat = null
		if first:                                 # the charges that lay in the tube, given by World
			got("ammo_pierce", 2))


# ------------------------------------------------------------------ the tube
func aim(i: int) -> void:
	if to != i:
		to = i
		Sfx.play("toggle", -16.0, 0.8)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_push(-e.relative / maxf(size.y, 1.0) * fov * 1.1)
		accept_event()


## The hand takes over: degrees to the right and down.
func _push(d: Vector2) -> void:
	to = -1
	_idle = 0.0
	yaw = clampf(yaw + d.x, -66.0, 66.0)
	pitch = clampf(pitch - d.y, -34.0, 42.0)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_star_text()
	var hand := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	hand += Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	_speed = _speed.lerp(hand.limit_length(1.0) * fov * 1.1, minf(1.0, dt * 7.0))
	if hand.length() > 0.1 or _speed.length() > 0.4 and to < 0:
		_push(_speed * dt)
	_idle += dt
	# where it points
	var best := -1
	var off := 99.0
	for i in spots.size():
		var o := Vector2(wrapf(spots[i].yaw - yaw, -180.0, 180.0), spots[i].pitch - pitch).length()
		if o < off:
			off = o
			best = i
	if to < 0 and _idle > 0.45 and off < 7.0:      # the hand rests near something: the lens finds it
		to = best
	if to >= 0:
		var k := 1.0 - exp(-dt * 3.2)
		yaw += (spots[to].yaw - yaw) * k
		pitch += (spots[to].pitch - pitch) * k
	var on := best if off < 2.2 and not _cat else -1
	if on != here:
		here = on
		_tell()
	var s: Dictionary = spots[best]
	var near := smoothstep(9.0, 1.0, off)
	fov = lerpf(fov, 40.0 if _cat else lerpf(WIDE, s.fov, near), 1.0 - exp(-dt * (9.0 if _cat else 2.6)))      # the cat is too near for any zoom
	var goal := lerpf(0.42, 0.0, smoothstep(3.0, 0.6, off))
	if s.state == "far":
		goal = maxf(goal, 0.55 + 0.25 * sin(_t * 1.7))      # it turns the ring to and fro and finds nothing
	if _cat:
		goal = 0.10
	_blur = lerpf(_blur, goal, 1.0 - exp(-dt * 2.2))
	_open = minf(1.0, _open + dt * (1.1 if _made or not _vp else 0.0))
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_mat.set_shader_parameter("radius", clampf((size.x * 0.5 - 256.0) / maxf(size.y * 0.5, 1.0) / 1.115, 0.66, 0.89))
	_mat.set_shader_parameter("blur", _blur)
	_mat.set_shader_parameter("open", smoothstep(0.0, 1.0, _open))
	_mat.set_shader_parameter("turn", deg_to_rad(yaw) * 3.0)
	_hint.modulate.a = clampf(9.0 - _t, 0.0, 1.0)
	if _made:
		_look(dt, s, near)


func _tell() -> void:
	var tw := create_tween().set_parallel()
	if here < 0:
		tw.tween_property(_name, "modulate:a", 0.0, 0.25)
		tw.tween_property(_what, "modulate:a", 0.0, 0.25)
		return
	var s: Dictionary = spots[here]
	_name.text = s.name
	_what.text = s.text
	_what.add_theme_color_override("font_color", {"dawn": UiKit.GOLD, "night": UiKit.MOON, "far": UiKit.DIM, "moon": UiKit.TEXT}[s.state])
	tw.tween_property(_name, "modulate:a", 1.0, 0.5)
	tw.tween_property(_what, "modulate:a", 1.0, 0.8)
	_roar = 2.6


func _look(dt: float, s: Dictionary, near: float) -> void:
	_shake = maxf(0.0, _shake - dt)
	var sway := Vector2(sin(_t * 0.83) + 0.5 * sin(_t * 1.9), cos(_t * 0.71) + 0.4 * sin(_t * 2.3)) * fov * 0.006 + Vector2(sin(_t * 47.0), cos(_t * 53.0)) * _shake * fov * 0.012
	_cam.rotation = Vector3(deg_to_rad(pitch + sway.y), -deg_to_rad(yaw + sway.x), 0.0)
	_cam.fov = clampf(fov, 2.0, 60.0)
	# the hour of the place in the middle
	var day := 0.0
	for x in spots:
		if x.state == "dawn":
			day = maxf(day, smoothstep(22.0, 7.0, absf(x.yaw - yaw)))
	_env.ambient_light_color = Color(0.30, 0.38, 0.75).lerp(Color(0.60, 0.66, 0.86), day)
	_env.ambient_light_energy = lerpf(0.55, 0.75, day)
	_env.fog_light_color = Color(0.13, 0.11, 0.26).lerp(Color(0.92, 0.68, 0.52), day)
	_env.fog_density = lerpf(0.0030, 0.0009, day)
	_sun.light_color = Color(0.50, 0.63, 1.0).lerp(Color(1.0, 0.84, 0.62), day)
	_sun.light_energy = lerpf(0.75, 1.5, day)
	var a := deg_to_rad(yaw)
	var back := Vector3(sin(a), 0, -cos(a))        # away from the tower
	var side := Vector3(cos(a), 0, sin(a))
	_sun.look_at_from_position(Vector3.ZERO, -(side * 0.75 + Vector3.UP * lerpf(0.9, 0.42, day) + back * lerpf(-0.35, 0.25, day)), Vector3.UP)
	if s.id != "moon":
		var at := _at(s.id)
		_key.position = at + Vector3.UP * 13.0 - back * 9.0 + side * (-8.0 if day < 0.5 else 8.0)
		_key.look_at(at + Vector3.UP * 1.2)
		_key.light_color = Color(0.62, 0.76, 1.0).lerp(Color(1.0, 0.88, 0.68), day)
		_key.light_energy = near * lerpf(16.0, 9.0, day) * (0.0 if s.state == "far" else 1.0)
	_live(dt, s, near)


func _live(dt: float, s: Dictionary, near: float) -> void:
	for w in _walkers:
		if w.has("mist"):
			w.mist.position.x = w.x + sin(_t * 0.31 + w.a) * 1.7
			w.mist.rotation.z = sin(_t * 0.17 + w.a) * 0.5
			continue
		w.t -= dt
		if w.stand:
			if w.t <= 0.0:                        # it lifts its head and looks about
				w.t = randf_range(3.0, 6.0)
				var p: AnimationPlayer = w.look.player
				_clip(w.look, "idle" if p.current_animation == "eat" else ("eat" if p.has_animation("eat") else "idle"), 0.5)
			continue
		if w.t <= 0.0:
			w.rest = not w.rest
			w.t = randf_range(1.6, 3.2) if w.rest else randf_range(3.0, 7.0)
			_clip(w.look, ("eat" if w.look.player.has_animation("eat") else "idle") if w.rest else "walk")
		if not w.rest:
			w.a += w.v / w.r * dt
		w.node.position = Vector3(sin(w.a) * w.r, 0, cos(w.a) * w.r * 0.7)
		w.node.rotation.y = atan2(cos(w.a) * signf(w.v), -sin(w.a) * 0.7 * signf(w.v))
	var lid := 1.0 if fmod(_t, 3.7) > 0.16 else 0.05
	for e: MeshInstance3D in _eyes:
		e.scale.y = lid * 0.8
	if s.state == "night" and s.look and near > 0.9 and not _cat:
		_roar -= dt
		if _roar <= 0.0:                          # it has felt the look. The voice needs a moment to come over the forest
			_roar = randf_range(8.0, 13.0)
			_clip(s.look, "roar", 0.25)
			s.look.player.queue("idle")
			var tw := create_tween()
			tw.tween_interval(0.75)
			tw.tween_callback(func():
				_shake = 0.7
				Sfx.play("bear_roar" if s.id == "outside" else "boss_roar", -13.0, 0.92))


# ------------------------------------------------------------------ starlight
var _falling := false


## A star falls into the lens and stays there as light.
func catch_star() -> void:
	if _falling or world.harvest_left(station.name) > 0.0:
		return
	_falling = true
	Sfx.play("recharge", -6.0, 0.8)
	if _made:
		var q := _card(load("res://assets/textures/fx_streak.png"), 1.0, Color(0.75, 0.92, 1.0), true)
		(q.mesh as QuadMesh).size = Vector2(0.16, 1.1)
		_cam.add_child(q)
		var g := _card(load("res://assets/textures/fx_glow.png"), 0.34, Color(0.85, 0.96, 1.0), true)
		_cam.add_child(g)
		var tan_ := tan(deg_to_rad(_cam.fov * 0.5))
		var from := Vector3(1.15, 1.25, -1.0) * Vector3(tan_, tan_, 1.0) * 2.0
		var end := Vector3(0, 0, -2.0)
		var size_ := tan_ * 2.0
		q.rotation.z = atan2(-(from.x - end.x), from.y - end.y)
		var fly := create_tween()
		fly.tween_method(func(k: float):
			var p := from.lerp(end, k * k)
			g.position = p
			g.scale = Vector3.ONE * size_ * (0.5 + 1.2 * k)
			q.position = p + (from - end).normalized() * 0.5 * size_
			q.scale = Vector3.ONE * size_, 0.0, 1.0, 0.85)
		fly.tween_callback(func():
			q.queue_free()
			g.queue_free())
		await fly.finished
	var tw := create_tween()
	tw.tween_method(func(k: float): _mat.set_shader_parameter("flash", k), 1.0, 0.0, 0.9)
	_falling = false
	world.take_starlight(station)
	got(Game.loot.starlight.item, int(Game.loot.starlight.count))
	_star_text()


## What came in through the lens: the messages of the game are hidden behind this page.
func got(item: String, n: int) -> void:
	for x in _got.get_children():
		x.queue_free()
	_got.add_child(UiKit.icon(item, 40))
	_got.add_child(UiKit.shadowed(UiKit.label("%s  +%d" % [Game.item_name(item), n], 22, Game.item_color(item).lerp(Color.WHITE, 0.45), "bold")))
	var tw := create_tween()
	tw.tween_property(_got, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.0)
	tw.tween_property(_got, "modulate:a", 0.0, 0.8)
