class_name Wisp
extends Node3D
## A will-o'-wisp of the swamp: a small cold flame with a halo and sparks. It drifts by itself around its place.
##
##   var w := Wisp.make()                      # green-blue; Wisp.make(Color(1, .2, .15)) = an angry one
##   w.home = Vector3(4, 1.2, -3)              # it floats there; move home to lead the hero away from the path
##   w.go_out()                                # shrinks and frees itself
## The way depends only on `seed_t` and the clock given in `clock`, so two games show the same wisp in the same place.

const GLOW := preload("res://assets/textures/fx_glow.png")

var home := Vector3.ZERO
var wander := 0.7                          # radius of the drift, m
var clock := -1.0                          # seconds; -1 = own time
var seed_t := 0.0
var _t := 0.0
var _light: OmniLight3D
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _k := 1.0


static func make(color := Color(0.45, 1.0, 0.75), lamp := true) -> Wisp:
	var w := Wisp.new()
	w.name = "Wisp"
	w._core = w._quad(GLOW, color.lerp(Color.WHITE, 0.55), 0.30, 2.2)
	w._halo = w._quad(GLOW, Color(color, 0.55), 1.7, 0.8)
	var p := CPUParticles3D.new()
	p.amount = 12
	p.lifetime = 1.4
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.07
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_max = 0.12
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.13
	var c := Gradient.new()
	c.colors = PackedColorArray([Color(color, 0.9), Color(color, 0.0)])
	p.color_ramp = c
	p.mesh = w._mesh(GLOW, Color.WHITE, 1.0, BaseMaterial3D.BILLBOARD_PARTICLES)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(p)
	if lamp:
		w._light = OmniLight3D.new()
		w._light.light_color = color
		w._light.omni_range = 4.5
		w._light.light_energy = 1.1
		w.add_child(w._light)
	return w


func _mesh(tex: Texture2D, color: Color, size: float, bill := BaseMaterial3D.BILLBOARD_ENABLED) -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = bill
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = color
	m.disable_fog = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = m
	return q


func _quad(tex: Texture2D, color: Color, size: float, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(tex, Color(color.r * energy, color.g * energy, color.b * energy, color.a), size)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ready() -> void:
	if home == Vector3.ZERO:
		home = position


func _process(delta: float) -> void:
	_t += delta
	var t := (clock if clock >= 0.0 else _t) + seed_t * 13.7
	position = home + Vector3(sin(t * 0.63) + 0.5 * sin(t * 1.37), 0.45 * sin(t * 0.91) + 0.18 * sin(t * 2.3), cos(t * 0.52) + 0.5 * cos(t * 1.61)) * wander * 0.6
	var f := (0.85 + 0.15 * sin(t * 9.0) * sin(t * 5.3)) * _k
	_core.scale = Vector3(0.8, 1.15 + 0.15 * sin(t * 7.0), 1.0) * f
	_halo.scale = Vector3.ONE * f
	if _light:
		_light.light_energy = 1.1 * f


func go_out(seconds := 0.6) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_k", 0.0, seconds)
	tw.tween_callback(queue_free)
