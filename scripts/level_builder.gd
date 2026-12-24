class_name LevelBuilder
extends RefCounted
## Builds a level from assets/levels/<id>_layout.json and switches its lighting presets.
##   var level := LevelBuilder.build("hall")        # Node3D, not in the tree yet
##   add_child(level)
##   LevelBuilder.apply_preset(level, "night")      # night | dark_room | lit_room, outside: night | dawn
##   LevelBuilder.set_lit(level, "INT_light_library_1", true)
## The layout stays available as level.get_meta("layout"). The format is described in decisions.md, "Task 3".

const LIB := {"architecture": "res://assets/architecture/%s.gltf", "props": "res://assets/props/%s.gltf"}
const NO_SHADOW := ["fern", "fern_red", "bush", "ivy_hanging", "reeds", "mushroom_small", "cliff_rock", "cover_green", "cover_red", "cover_sedge"]
const FAR := {"fern": 48.0, "fern_red": 48.0, "bush": 70.0, "ivy_hanging": 90.0, "reeds": 60.0, "cover_green": 34.0, "cover_red": 34.0, "cover_sedge": 34.0}
const FAR_RINGS := {"fern": 29.0, "fern_red": 29.0, "bush": 38.0, "reeds": 44.0, "mushroom_small": 36.0, "cover_green": 24.0, "cover_red": 24.0, "cover_sedge": 25.0, "rock_moss": 50.0, "log": 50.0, "gravestone": 60.0,
	"brazier": 64.0, "candles_melted": 44.0, "tomb": 60.0, "skull_lantern": 64.0, "lantern_hanging": 60.0, "boat_wreck": 64.0, "mushroom_giant": 74.0, "ruin_wall": 76.0, "grave_angel": 80.0, "standing_stone": 84.0, "book_pile": 40.0, "chest": 40.0, "barrel": 44.0,
	"wall_4x4": 92.0, "wall_2x4": 92.0, "wall_arch_4x4": 92.0, "wall_window_4x4": 92.0, "wall_window_lit_4x4": 92.0, "wall_r9_plain": 92.0, "wall_r9_window": 92.0}

const MOON := preload("res://assets/textures/moon.png")

static var _scenes := {}
static var reach := 1.0                     ## phones see small things not so far, see Game.apply_settings; counts from the next level on


static func load_layout(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/levels/%s_layout.json" % id))


static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func col(a: Array) -> Color:
	return Color(a[0], a[1], a[2])


static func build(id: String) -> Node3D:
	var d := load_layout(id)
	var root := Node3D.new()
	root.name = "Level_" + id
	root.set_meta("layout", d)
	var groups := {}
	for n in ["Structure", "Props", "Markers", "Areas", "FX"]:
		var g := Node3D.new()
		g.name = n
		root.add_child(g)
		groups[n] = g
	var mm: Array = d.get("multimesh", [])
	var cells := {}
	for i in d.instances:
		if i.asset in mm and not i.has("id") and (not i.has("light") or i.get("no_light", false)):      # a lamp or a gate stays a node of its own
			var c: float = d.get("multimesh_cell", 26)
			var key := "%s|%d|%d" % [i.asset, floori(i.pos[0] / c), floori(i.pos[2] / c)]
			if not cells.has(key):
				cells[key] = []
			cells[key].append(i)
		else:
			_instance(groups["Structure" if i.group == "structure" else "Props"], i, d)
	for key in cells:
		_multimesh(groups.Props, cells[key][0].asset, cells[key], key, FAR_RINGS if d.has("terrain") else FAR)
	for m in d.markers:
		_marker(groups.Markers, m)
	for list in [d.stations, d.lights]:
		for m in list:
			_marker(groups.Markers, m)
	for a in d.areas:
		var ar := Area3D.new()
		ar.name = a.name
		ar.set_meta("data", a)
		ar.collision_layer = 0
		ar.monitorable = false
		_box(ar, v3(a.min), v3(a.max))
		groups.Areas.add_child(ar)
	for c in d.colliders:
		var b := StaticBody3D.new()
		b.name = "COL_" + c.name
		_box(b, v3(c.min), v3(c.max))
		groups.Structure.add_child(b)
	if d.has("terrain"):
		_ground_look(groups.Structure, d.terrain)
	for f in d.fx:
		if f.kind == "mist_wall":
			_mist(groups.FX, f)
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = Environment.new()
	root.add_child(we)
	for n in ["Sun", "Fill"]:
		var l := DirectionalLight3D.new()
		l.name = n
		l.visible = false
		root.add_child(l)
	return root


## Every ring has its own ground: tint and brightness of the shared terrain shader, colours of the water.
static func _ground_look(parent: Node3D, t: Dictionary) -> void:
	for n in parent.find_children("*", "MeshInstance3D", true, false):
		for i in n.mesh.get_surface_count():
			var m: Material = n.get_surface_override_material(i)
			if m == KitMaterials.SWAP.M_terrain:
				if not t.has("_mat"):
					t["_mat"] = m.duplicate()
					for k in ["tint", "brightness", "path_brightness"]:
						if t.has(k):
							t._mat.set_shader_parameter(k, v3(t[k]) if t[k] is Array else t[k])
				n.set_surface_override_material(i, t._mat)


static func _scene(lib: String, asset: String) -> PackedScene:
	var p: String = LIB[lib] % asset
	if not _scenes.has(p):
		_scenes[p] = load(p)
	return _scenes[p]


static func clear_cache() -> void:
	_scenes.clear()


static func _xf(i: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(i.yaw)).scaled(Vector3.ONE * float(i.get("scale", 1.0))), v3(i.pos))


static func _instance(parent: Node3D, i: Dictionary, d: Dictionary) -> void:
	var n: Node3D = _scene(i.lib, i.asset).instantiate()
	n.name = i.get("id", i.asset)
	n.transform = _xf(i)
	n.set_meta("asset", i.asset)
	KitMaterials.apply(n)
	for l: Light3D in n.find_children("LIGHT_*", "Light3D", true, false):
		if i.get("no_light", false):
			l.free()
			continue
		l.set_meta("raw", l.light_energy * float(i.get("gain", 1.0)))
		l.set_meta("class", light_class(l.name))
		l.light_bake_mode = Light3D.BAKE_STATIC if l.name.begins_with("LIGHT_S") else Light3D.BAKE_DYNAMIC
		if l is OmniLight3D:
			l.omni_range = i.range if i.has("range") else l.omni_range * float(d.get("light_range", 1.0)) * clampf(i.get("scale", 1.0), 0.8, 1.15)
			# Mobile and Compatibility apply 8 lights per mesh: small lamps leave the big pieces high above alone
			if d.has("high_y") and l.omni_range < 9.0 and float(i.pos[1]) < float(d.high_y):
				l.light_cull_mask &= ~2
	if d.has("terrain") and FAR_RINGS.has(i.asset):
		for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
			m.visibility_range_end = FAR_RINGS[i.asset] * reach
			m.visibility_range_end_margin = 6.0
	if i.asset == "chandelier":          # its own light sits inside the ring and would burn it white
		for m in n.find_children("*", "GeometryInstance3D", true, false):
			m.layers = 4
		for l in n.find_children("LIGHT_*", "Light3D", true, false):
			l.light_cull_mask &= ~4
	if i.asset == "cauldron":            # the light of the brew is for the room, it burned the surface of the brew white
		for m in n.find_children("*", "GeometryInstance3D", true, false):
			m.layers = 4
		for l in n.find_children("LIGHT_D_cauldron_brew*", "Light3D", true, false):
			l.light_cull_mask &= ~4
	if d.has("high_y") and i.group == "structure" and float(i.pos[1]) >= float(d.high_y):
		for m in n.find_children("*", "GeometryInstance3D", true, false):
			m.layers = 2
	if i.has("light") and i.light != "always":
		n.set_meta("light_group", i.light)
		n.add_to_group("level_light")
	parent.add_child(n, true)


static func light_class(n: String) -> String:
	for k in ["moon"]:
		if k in n:
			return "moon"
	for k in ["rune", "crystal", "violet", "brew", "seal", "fireflower", "burstpod", "mushroom", "shard", "orb", "ritual"]:
		if k in n:
			return "magic"
	for k in ["fire", "torch", "brazier"]:
		if k in n:
			return "fire"
	return "candle"


static func _marker(parent: Node3D, m: Dictionary) -> void:
	var n := Marker3D.new()
	n.name = m.name
	n.position = v3(m.pos)
	n.rotation.y = deg_to_rad(m.yaw)
	n.set_meta("data", m)
	parent.add_child(n)


static func _box(body: Node3D, a: Vector3, b: Vector3) -> void:
	var s := CollisionShape3D.new()
	var x := BoxShape3D.new()
	x.size = b - a
	s.shape = x
	s.position = (a + b) / 2.0
	body.add_child(s)


## One MultiMesh per mesh and cell, one concave collision shape per cell.
static func _multimesh(parent: Node3D, asset: String, list: Array, key: String, far: Dictionary) -> void:
	var proto: Node3D = _scene(list[0].lib, asset).instantiate()
	KitMaterials.apply(proto)
	var tag := key.replace("|", "_")
	var faces := PackedVector3Array()
	for n in proto.find_children("*", "Node3D", true, false):
		var local := _to_root(n, proto)
		if n is MeshInstance3D:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = n.mesh
			mm.instance_count = list.size()
			for k in list.size():
				mm.set_instance_transform(k, _xf(list[k]) * local)
			var mi := MultiMeshInstance3D.new()
			mi.name = "MM_" + tag
			mi.multimesh = mm
			if asset in NO_SHADOW or far == FAR_RINGS and asset.begins_with("wall_"):      # the ruined castle stands before the moon
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if far.has(asset):
				mi.visibility_range_end = far[asset] * (1.0 if asset.begins_with("wall_") else reach)
				mi.visibility_range_end_margin = 6.0
			parent.add_child(mi, true)
		elif n is CollisionShape3D and n.shape is ConcavePolygonShape3D:
			for i in list:
				faces.append_array(_xf(i) * local * (n.shape as ConcavePolygonShape3D).get_faces())
		elif n is CollisionShape3D and n.shape is ConvexPolygonShape3D:
			for i in list:
				faces.append_array(_xf(i) * local * (n.shape.get_debug_mesh() as ArrayMesh).get_faces())
		elif n is CollisionShape3D and n.shape is BoxShape3D:
			var bm := BoxMesh.new()
			bm.size = n.shape.size
			for i in list:
				faces.append_array(_xf(i) * local * bm.get_faces())
	proto.free()
	if faces.size() > 0:
		var b := StaticBody3D.new()
		b.name = "COL_" + tag
		var s := CollisionShape3D.new()
		var c := ConcavePolygonShape3D.new()
		c.set_faces(faces)
		s.shape = c
		b.add_child(s)
		parent.add_child(b, true)


static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = n
	while p and p != root:
		if p is Node3D:
			t = p.transform * t
		p = p.get_parent()
	return (root as Node3D).transform * t if root is Node3D else t


static func _mist(parent: Node3D, f: Dictionary) -> void:
	var g := Node3D.new()
	g.name = f.name
	g.position = v3(f.pos)
	g.rotation.y = deg_to_rad(f.get("yaw", 0.0))
	for k in int(f.layers):
		var q := QuadMesh.new()
		q.size = Vector2(f.size[0], f.size[1])
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/materials/mist_wall.gdshader")
		m.set_shader_parameter("color", Vector3(f.color[0], f.color[1], f.color[2]))
		m.set_shader_parameter("layer", float(k))
		m.set_shader_parameter("aspect", float(f.size[0]) / float(f.size[1]))
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, f.size[1] / 2.0, (k - (f.layers - 1) / 2.0) * f.depth / maxf(1.0, f.layers))
		g.add_child(mi)
	g.set_meta("data", f)
	parent.add_child(g)


# ------------------------------------------------------------------ light
static func apply_preset(level: Node3D, preset: String) -> void:
	var d: Dictionary = level.get_meta("layout")
	var p: Dictionary = d.lighting.presets[preset]
	level.set_meta("preset", preset)
	var e: Environment = (level.get_node("Environment") as WorldEnvironment).environment
	if p.background is String:
		var s: Dictionary = p.sky
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/materials/night_sky.gdshader")
		for k in [["top_color", "top"], ["horizon_color", "horizon"], ["haze_color", "haze"], ["moon_color", "moon_color"]]:
			if s.has(k[1]):       # the JSON holds linear values, source_color uniforms expect sRGB
				m.set_shader_parameter(k[0], col(s[k[1]]).linear_to_srgb())
		m.set_shader_parameter("moon_dir", v3(s.moon_dir))
		m.set_shader_parameter("moon_face", MOON)
		for k in ["moon_size", "clouds", "stars"]:
			m.set_shader_parameter(k, s[k])
		var sky := Sky.new()
		sky.sky_material = m
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		e.sky = sky
		e.background_mode = Environment.BG_SKY
	else:
		e.background_mode = Environment.BG_COLOR
		e.background_color = col(p.background).linear_to_srgb()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = col(p.ambient)
	e.ambient_light_energy = p.ambient_energy
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = p.exposure
	e.glow_enabled = true
	e.glow_intensity = p.glow
	e.adjustment_enabled = true
	e.adjustment_saturation = p.saturation
	e.adjustment_contrast = p.contrast
	e.fog_enabled = p.has("fog")
	if p.has("fog"):
		e.fog_light_color = col(p.fog.color).linear_to_srgb()
		e.fog_density = p.fog.density
		e.fog_sky_affect = p.fog.sky
		e.fog_height = p.fog.height
		e.fog_height_density = p.fog.height_density
	for n in [["Sun", "sun"], ["Fill", "fill"]]:
		var l: DirectionalLight3D = level.get_node(n[0])
		l.visible = p.has(n[1])
		if l.visible:
			var q: Dictionary = p[n[1]]
			var dir := v3(q.dir).normalized()          # direction TO the light
			l.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3.ZERO)
			l.light_color = col(q.color)
			l.light_energy = q.energy
			l.shadow_enabled = q.shadow
			l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
			l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			l.directional_shadow_max_distance = 60.0
			l.shadow_blur = 1.5
	(KitMaterials.SWAP.M_moonbeam as ShaderMaterial).set_shader_parameter("energy", p.beams)
	(KitMaterials.SWAP.M_moonbeam as ShaderMaterial).set_shader_parameter("tint", Color(p.day[0], p.day[1], p.day[2]) if p.has("day") else Color(0.45, 0.62, 1.0))
	if p.has("moat"):
		var w := KitMaterials.SWAP.M_moat as ShaderMaterial
		w.shader = load("res://assets/materials/%s.gdshader" % ("moat_day" if p.moat.get("day", false) else "moat_water"))
		w.set_shader_parameter("moon_strength", p.moat.moon_strength)
		w.set_shader_parameter("glow_strength", p.moat.glow_strength)
		w.set_shader_parameter("moon_dir", v3(p.sky.moon_dir))
		w.set_shader_parameter("sky", col(p.moat.sky) if p.moat.has("sky") else Color(0.13, 0.17, 0.38))
		var swamp: bool = p.moat.has("deep")             # the same water without the castle behind it
		w.set_shader_parameter("bog", 1.0 if swamp else 0.0)
		w.set_shader_parameter("ripple", 0.085 if swamp else 0.055)
		for k in ["sky_low", "trees"]:
			if p.moat.has(k):
				w.set_shader_parameter(k, col(p.moat[k]).linear_to_srgb())
		w.set_shader_parameter("facade_z", 1000.0 if swamp else -3.0)
		w.set_shader_parameter("deep", Color(p.moat.deep[0], p.moat.deep[1], p.moat.deep[2], 0.98) if swamp else Color(0.012, 0.024, 0.055, 0.98))
		w.set_shader_parameter("shallow", Color(p.moat.shallow[0], p.moat.shallow[1], p.moat.shallow[2], 0.93) if swamp else Color(0.09, 0.14, 0.15, 0.80))
	for l: Light3D in level.find_children("LIGHT_*", "Light3D", true, false):
		var cls: String = l.get_meta("class", "candle")
		l.light_energy = float(l.get_meta("raw", l.light_energy)) * float(p.gain[cls])
		l.set_meta("energy", l.light_energy)      # Population flickers around it, Effects.light_sweep fades up to it
		if cls == "moon":                          # the same windows let the morning in
			if not l.has_meta("raw_color"):
				l.set_meta("raw_color", l.light_color)
			l.light_color = col(p.day) if p.has("day") else l.get_meta("raw_color")
		if cls == "fire" or cls == "candle":      # the concept art burns deeper amber than the props' own lamps
			if not l.has_meta("raw_color"):
				l.set_meta("raw_color", l.light_color)
			l.light_color = (l.get_meta("raw_color") as Color) * col(p.get("warm", [1, 1, 1]))
	for g in level.get_node("FX").get_children():
		var amount: float = g.get_meta("data").get("amount", {}).get(preset, 1.0)
		g.visible = amount > 0.0
		for m in g.get_children():
			(m.material_override as ShaderMaterial).set_shader_parameter("amount", amount)
	# lit: "none" | "base" | "all" | list of groups
	for n in light_nodes(level):
		var g: String = n.get_meta("light_group")
		var on: bool = (p.lit is Array and g in p.lit) or (p.lit is String and (p.lit == "all" or p.lit == g))
		set_node_lit(n, on)


static func light_nodes(level: Node3D) -> Array:
	return level.find_children("*", "Node3D", true, false).filter(func(n): return n.has_meta("light_group"))


## Lights or puts out one group (INT_light_* or "base") without changing the preset.
static func set_lit(level: Node3D, group: String, on: bool) -> void:
	for n in light_nodes(level):
		if n.get_meta("light_group") == group:
			set_node_lit(n, on)


static func set_node_lit(n: Node3D, on: bool) -> void:
	n.set_meta("lit", on)
	for c in n.find_children("*", "Node3D", true, false):
		if c is Light3D or String(c.name).begins_with("FLAME_") or String(c.name).begins_with("FXL_"):
			c.visible = on
		elif c is MeshInstance3D and c.mesh and not String(n.get_meta("asset")).begins_with("wall_"):
			# the glass of a lantern stops glowing
			for s in c.mesh.get_surface_count():
				var m: Material = c.mesh.surface_get_material(s)
				if m is BaseMaterial3D and m.emission_enabled:
					if on:
						c.set_surface_override_material(s, null)
					else:
						if not m.has_meta("unlit"):
							var u: BaseMaterial3D = m.duplicate()
							u.emission_enabled = false
							m.set_meta("unlit", u)
						c.set_surface_override_material(s, m.get_meta("unlit"))
