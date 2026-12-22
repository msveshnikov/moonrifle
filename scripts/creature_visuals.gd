class_name CreatureVisuals
extends Node
## Look of a beast or of Felix: the curse, the glowing eyes, the weak spot, looping clips.
##
##   var wolf := CreatureVisuals.spawn("wolf")          # Node3D of assets/characters/wolf.gltf, front = +Z
##   var look := CreatureVisuals.of(wolf)
##   look.curse = 0.8                                   # 0 living animal .. 1 fully cursed
##   look.fade_curse(0.0, 4.0)                          # dawn
##   look.weak_glow = 0.0                               # hide the weak spot only
##   look.hit_flash()
##   look.weak_position()                               # global position for the hit test, radius: look.info.weak_spot.radius
##
## Every creature gets its own copy of the material, so creatures of one kind can carry different amounts of curse.

const SHADER := preload("res://assets/materials/creature.gdshader")
const STAR := preload("res://assets/materials/weak_spot.gdshader")
const DB := "res://assets/characters/creatures.json"
const DIR := "res://assets/characters/"

static var _db := {}
static var _base := {}

var info := {}
var material: ShaderMaterial
var player: AnimationPlayer
var socket: Node3D
var star: MeshInstance3D
var curse := 0.0: set = set_curse
var weak_glow := 1.0: set = set_weak_glow
var _tween: Tween


## Data of a creature from creatures.json, or felix.json / selena.json.
static func data(kind: String) -> Dictionary:
	if _db.is_empty():
		_db = JSON.parse_string(FileAccess.get_file_as_string(DB))
	if not _db.has(kind):
		_db[kind] = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
	return _db[kind]


static func spawn(kind: String, curse_amount := 1.0) -> Node3D:
	var root: Node3D = (load(DIR + kind + ".gltf") as PackedScene).instantiate()
	attach(root, kind, curse_amount)
	return root


static func attach(root: Node3D, kind: String, curse_amount := 1.0) -> CreatureVisuals:
	var v := CreatureVisuals.new()
	v.name = "CreatureVisuals"
	v.info = data(kind)
	v._setup(root, kind)
	root.add_child(v)
	v.curse = curse_amount if v.info.has("weak_spot") else 0.0
	return v


static func of(root: Node) -> CreatureVisuals:
	return root.get_node_or_null("CreatureVisuals")


## glTF carries no loop flags: sets them from the clips table of the json files. Works for Selena too.
static func set_loops(p: AnimationPlayer, clips: Dictionary) -> void:
	for c in clips:
		if p.has_animation(c):
			p.get_animation(c).loop_mode = Animation.LOOP_LINEAR if clips[c].loop else Animation.LOOP_NONE


func set_curse(v: float) -> void:
	curse = clampf(v, 0.0, 1.0)
	if material:
		material.set_shader_parameter("curse", curse)
	_update_star()


func set_weak_glow(v: float) -> void:
	weak_glow = clampf(v, 0.0, 1.0)
	if material:
		material.set_shader_parameter("weak_glow", weak_glow)
	_update_star()


func fade_curse(to: float, seconds: float) -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "curse", to, seconds)
	return _tween


func hit_flash(seconds := 0.18, power := 0.7) -> void:
	material.set_shader_parameter("flash", power)
	create_tween().tween_method(func(f: float): material.set_shader_parameter("flash", f), power, 0.0, seconds)


func weak_position() -> Vector3:
	return socket.global_position if socket else Vector3.ZERO


func _update_star() -> void:
	if star:
		var g := smoothstep(0.1, 0.7, curse) * weak_glow
		star.visible = g > 0.01
		(star.material_override as ShaderMaterial).set_shader_parameter("glow", g)


func _setup(root: Node3D, kind: String) -> void:
	player = root.find_child("AnimationPlayer", true, false)
	if player:
		set_loops(player, info.clips)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not _base.has(kind):
			_base[kind] = _make(mi.mesh.surface_get_material(0) as BaseMaterial3D, kind)
		material = (_base[kind] as ShaderMaterial).duplicate()
		mi.set_surface_override_material(0, material)
	socket = root.find_child("WEAK_spot", true, false)
	if socket:
		var r: float = info.weak_spot.radius
		star = MeshInstance3D.new()
		star.name = "FX_weak_star"
		var q := QuadMesh.new()
		q.size = Vector2.ONE * r * 3.8
		star.mesh = q
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.extra_cull_margin = r * 4.0
		var m := ShaderMaterial.new()
		m.shader = STAR
		m.set_shader_parameter("pull", r * 0.9)
		star.material_override = m
		socket.add_child(star)


func _make(src: BaseMaterial3D, kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("fx_mask", load(DIR + "textures/%s_fx.png" % kind))
	if src.normal_texture:
		m.set_shader_parameter("normal_tex", src.normal_texture)
	if src.roughness_texture:
		m.set_shader_parameter("rm_tex", src.roughness_texture)
		m.set_shader_parameter("roughness", 1.0)
		m.set_shader_parameter("metallic", 1.0)
	# the same light gives a darker picture on Compatibility
	m.set_shader_parameter("darken", 0.78 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.89)
	if kind == "hedgehog": # burning quills, as in the concept art
		m.set_shader_parameter("rim_energy", 0.9)
		m.set_shader_parameter("rim_power", 1.9)
	if info.has("eye_color"):
		m.set_shader_parameter("eye_always", 1.0)
		m.set_shader_parameter("eye_color", Color(info.eye_color[0], info.eye_color[1], info.eye_color[2]))
		m.set_shader_parameter("eye_energy", 2.6)
	return m
