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
## Bosses (bosses.json) have several weak spots; a phase opens some of them:
##   look.set_phase(1)                                  # weak spots of info.phases[1]
##   look.weak_at(point, 0.1)                           # index of the open spot that was hit, or -1
## Shell (info.shell), smoke and dawn:
##   look.armor([0, 1])  look.break_armor()             # plates on the SHELL_n sockets, see crust.gd
##   look.vanish(1.0, 0.6)                              # shades and the darkness: 0 = there, 1 = gone
##   look.dawn(4.0)                                     # what this kind does when the sun comes, info.dawn
##   look.asleep = true                                 # the mother: closed eyes
##
## Every creature gets its own copy of the material, so creatures of one kind can carry different amounts of curse.

const SHADER := preload("res://assets/materials/creature.gdshader")
const SMOKE := preload("res://assets/materials/creature_smoke.gdshader")
const PUFF := preload("res://assets/textures/fx_smoke.png")
const STAR := preload("res://assets/materials/weak_spot.gdshader")
const DB := ["res://assets/characters/creatures.json", "res://assets/characters/bosses.json"]
const DIR := "res://assets/characters/"

## Who stands there once the sun is up. The bodies of these are rotten themselves, so taking the curse off is not enough: the living animal has
## a body of its own. The drowned, the crawlers and the shades are gone for good, and small life moves in. Statues stay statues.
const DAY := {"stag": ["stag_day"], "lynx": ["lynx_day"], "owl": ["owl_day"], "toad": ["toad_day"],
	"drowned": ["toad_day"], "crawler": ["hedgehog", "hare"], "shade": ["stag_day", "fox"]}

static var _db := {}
static var _base := {}

var info := {}
var material: ShaderMaterial
var player: AnimationPlayer
var socket: Node3D
var star: MeshInstance3D
var sockets: Array[Node3D] = []        # all weak spots, bosses have three
var stars: Array[MeshInstance3D] = []
var open_spots: Array[int] = [0]       # indices of the spots that count now
var shells := {}                       # index in info.shell -> Node3D of the plates
var smoke: CPUParticles3D
var fade := 0.0: set = set_fade
var asleep := false: set = set_asleep
var curse := 0.0: set = set_curse
var weak_glow := 1.0: set = set_weak_glow
var _tween: Tween


## Data of a creature from creatures.json, or felix.json / selena.json.
static func data(kind: String) -> Dictionary:
	if _db.is_empty():
		for f in DB:
			_db.merge(JSON.parse_string(FileAccess.get_file_as_string(f)))
		for k in _db:                              # where the back is: known for the first animals, two thirds up for the others
			if _db[k] is Dictionary and _db[k].has("size_m") and not _db[k].has("shoulder_m"):
				_db[k]["shoulder_m"] = float(_db[k].size_m[1]) * 0.66
			if _db[k] is Dictionary and _db[k].has("walk_speed") and not _db[k].has("run_speed"):      # the darkness has one pace; going home it hurries
				_db[k]["run_speed"] = float(_db[k].walk_speed) * 1.8
	if not _db.has(kind):
		_db[kind] = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
	return _db[kind]


## The same beast by day, see DAY. `n` picks one where there are several; both players have to pass the same.
static func by_day(kind: String, n := 0) -> String:
	var l: Array = DAY.get(kind, [kind])
	return l[posmod(n, l.size())]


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
	return sockets[open_spots[0]].global_position if socket and open_spots else Vector3.ZERO


## Index of the open weak spot within its radius + margin of the point, -1 = none.
func weak_at(point: Vector3, margin := 0.0) -> int:
	var s := sockets[0].global_basis.get_scale().x if sockets else 1.0
	for i in open_spots:
		if sockets[i].global_position.distance_to(point) <= _radius(i) * s + margin:
			return i
	return -1


func set_open_spots(list: Array) -> void:
	open_spots.assign(list.map(func(i): return int(i)))
	if sockets.size() > 1:
		var m := Vector3.ZERO
		for i in open_spots:
			m[i] = 1.0
		material.set_shader_parameter("weak_mask", m)
	_update_star()


func set_phase(n: int) -> void:
	set_open_spots(info.phases[n].weak)


func _radius(i: int) -> float:
	return info.weak_spots[i].radius if info.has("weak_spots") else info.weak_spot.radius


func _update_star() -> void:
	var g := smoothstep(0.1, 0.7, curse) * weak_glow * (1.0 - fade)
	for i in stars.size():
		var on := g if i in open_spots else 0.0
		stars[i].visible = on > 0.01
		(stars[i].material_override as ShaderMaterial).set_shader_parameter("glow", on)


## Black plates on some of the SHELL sockets (all by default).
func armor(list := []) -> void:
	for i in (list if list else range(info.get("shell", []).size())):
		var s: Dictionary = info.shell[int(i)]
		var at: Node3D = get_parent().find_child(s.socket, true, false)
		if at and not shells.has(int(i)):
			shells[int(i)] = Crust.plates(s.radius)
			at.add_child(shells[int(i)])


## Bursts the plates of one socket, or all of them (-1). `quiet`: they only disappear.
func break_armor(which := -1, quiet := false) -> void:
	for i in shells.keys():
		if which < 0 or i == which:
			var n: Node3D = shells[i]
			if not quiet and n.is_inside_tree():
				Crust.burst(n)
			n.queue_free()
			shells.erase(i)


func set_fade(v: float) -> void:
	fade = clampf(v, 0.0, 1.0)
	if info.get("fades", false):
		material.set_shader_parameter("fade", fade)
		for mi: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
			if mi.name.ends_with("_body"):
				mi.visible = fade < 0.99
		if smoke:
			smoke.emitting = fade < 0.95
	_update_star()


func vanish(to: float, seconds: float) -> Tween:
	var t := create_tween()
	t.tween_property(self, "fade", to, seconds)
	return t


func set_petrify(v: float) -> void:
	material.set_shader_parameter("petrify", v)
	material.set_shader_parameter("curse", curse * (1.0 - v))


## The curse leaves. calm: a living animal again; burrow: into the ground; rest: the drowned lie down; statue: stone; vanish: gone.
func dawn(seconds := 4.0) -> void:
	break_armor()
	match str(info.get("dawn", "calm")):
		"calm":
			fade_curse(0.0, seconds)
		"burrow":
			fade_curse(0.3, seconds)
			player.play("burrow", 0.2)
		"rest":
			fade_curse(0.0, seconds)
			player.play("death", 0.4)
		"statue":
			player.play("statue", 0.8)
			create_tween().tween_method(set_petrify, 0.0, 1.0, seconds)
		"vanish":
			vanish(1.0, seconds)


func set_asleep(v: bool) -> void:
	asleep = v
	if info.has("sleep_texture"):
		material.set_shader_parameter("albedo_tex", load(info.sleep_texture) if v else (_base[info.scene.get_file().get_basename()] as ShaderMaterial).get_shader_parameter("albedo_tex"))


func _setup(root: Node3D, kind: String) -> void:
	player = root.find_child("AnimationPlayer", true, false)
	if player:
		set_loops(player, info.clips)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("WEAPON_"):             # the great sword and the moon gun keep their own metal
			continue
		if not _base.has(kind):
			_base[kind] = _make(mi.mesh.surface_get_material(0) as BaseMaterial3D, kind)
		material = (_base[kind] as ShaderMaterial).duplicate()
		mi.set_surface_override_material(0, material)
	for i in (info.get("weak_spots", [0]).size() if info.has("weak_spot") else 0):
		var at: Node3D = root.find_child("WEAK_spot" + ("" if i == 0 else str(i + 1)), true, false)
		if at:
			sockets.append(at)
			stars.append(_star(at, _radius(i)))
	if sockets:
		socket = sockets[0]
		star = stars[0]
		if sockets.size() > 1:
			set_open_spots([0])
	if info.get("fades", false):
		_smoke(root)


func _star(at: Node3D, r: float) -> MeshInstance3D:
	var s := MeshInstance3D.new()
	s.name = "FX_weak_star"
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 3.8
	s.mesh = q
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.extra_cull_margin = r * 4.0
	var m := ShaderMaterial.new()
	m.shader = STAR
	m.set_shader_parameter("pull", r * 0.9)
	s.material_override = m
	at.add_child(s)
	return s


## Black smoke that runs off the lower half of a shade.
func _smoke(root: Node3D) -> void:
	var h: float = info.size_m[1]
	smoke = CPUParticles3D.new()
	smoke.name = "FX_smoke"
	smoke.amount = 16
	smoke.lifetime = 1.7
	smoke.preprocess = 1.7
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = h * 0.13
	smoke.position.y = h * 0.14
	smoke.direction = Vector3.UP
	smoke.spread = 60.0
	smoke.gravity = Vector3(0, 0.35, 0)
	smoke.initial_velocity_min = h * 0.03
	smoke.initial_velocity_max = h * 0.10
	smoke.angle_max = 360.0
	smoke.angular_velocity_min = -40.0
	smoke.angular_velocity_max = 40.0
	smoke.scale_amount_min = h * 0.22
	smoke.scale_amount_max = h * 0.42
	var c := Gradient.new()
	c.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	c.colors = PackedColorArray([Color(0.03, 0.015, 0.035, 0.0), Color(0.03, 0.015, 0.035, 0.55), Color(0.05, 0.02, 0.05, 0.0)])
	smoke.color_ramp = c
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = PUFF
	q.material = m
	smoke.mesh = q
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.emitting = false
	root.add_child(smoke)
	smoke.set_deferred("emitting", true)    # now the beast stands in its place; before, the first puff hung at the origin


func _make(src: BaseMaterial3D, kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SMOKE if info.get("fades", false) else SHADER
	if info.get("fades", false):
		m.set_shader_parameter("smoke_height", info.size_m[1] * 0.42)
		m.set_shader_parameter("smoke_scale", 9.0 / info.size_m[1])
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
	if info.has("dawn") or info.has("boss"): # stage 2: skins full of small shapes, a strong rim would hide them
		var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		m.set_shader_parameter("darken", 0.45 if gl else 0.66)
		m.set_shader_parameter("desaturate", 0.55)
		m.set_shader_parameter("rim_energy", 0.24 if gl else 0.13)
		m.set_shader_parameter("rim_power", 4.2)
	if kind == "hedgehog": # burning quills, as in the concept art
		m.set_shader_parameter("rim_energy", 0.9)
		m.set_shader_parameter("rim_power", 1.9)
	if info.has("eye_color"):
		m.set_shader_parameter("eye_always", 1.0)
		m.set_shader_parameter("eye_color", Color(info.eye_color[0], info.eye_color[1], info.eye_color[2]))
		m.set_shader_parameter("eye_energy", 2.6)
	return m
