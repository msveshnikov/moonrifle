class_name Portrait
extends Node3D
## A framed painting of the family gallery: assets/props/portrait_frame.gltf with a living picture.
##
##   var p := Portrait.make("mother")          # PEOPLE; pivot = the middle of the frame on the wall, front = +Z
##   p.life = 0.0                              # dull picture; 1.0 = alive
##   p.wake(2.5)                               # comes alive with a glow, after a ring is won

const PEOPLE := ["heirs", "mother", "leshy", "mire", "shooter", "darkness"]
const DIR := "res://assets/textures/portraits/"
const SHADER := preload("res://assets/materials/portrait.gdshader")
const SIZE := Vector2(0.90, 1.37)            # the opening of the frame
const AT := Vector3(0.0, -0.075, 0.125)

var who := ""
var life := 0.0: set = set_life
var _mat: ShaderMaterial
var _lamp: OmniLight3D


static func make(person: String, alive := 0.0) -> Portrait:
	var p := Portrait.new()
	p.who = person
	p._build()
	p.life = alive
	return p


func _build() -> void:
	name = "Portrait_" + who
	add_child((load("res://assets/props/portrait_frame.gltf") as PackedScene).instantiate())
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("figure", load(DIR + who + ".png"))
	_mat.set_shader_parameter("scene", load(DIR + who + "_bg.jpg"))
	_mat.set_shader_parameter("seed", float(PEOPLE.find(who)))
	var q := QuadMesh.new()
	q.size = SIZE
	q.material = _mat
	var mi := MeshInstance3D.new()
	mi.name = "Canvas"
	mi.mesh = q
	mi.position = AT
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.62, 0.72, 1.0)
	_lamp.omni_range = 2.6
	_lamp.position = Vector3(0, 0.1, 0.7)
	add_child(_lamp)


func set_life(v: float) -> void:
	life = clampf(v, 0.0, 1.0)
	_mat.set_shader_parameter("life", life)
	_lamp.light_energy = 0.45 * life
	_lamp.visible = life > 0.01


func wake(seconds := 2.5) -> Tween:
	var t := create_tween()
	t.tween_property(self, "life", 1.0, seconds).set_trans(Tween.TRANS_SINE)
	return t
