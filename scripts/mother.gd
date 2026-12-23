class_name Mother
extends Node3D
## The mother of the two in her room: asleep under her blanket behind the veil of night, or awake beside the bed. Layout key "mother":
## {bed, yaw, veil, stand, stand_yaw}. She is not the boss; the darkness that wears her shape is an ordinary Boss of the level.

var awake := false
var look: CreatureVisuals
var _d: Dictionary
var _blanket: Node3D
var _veil: Node3D


static func make(level: Node3D, d: Dictionary, is_awake: bool) -> Mother:
	var m := Mother.new()
	m.name = "Mother"
	m._d = d
	m._veil = level.find_child(d.veil, true, false)
	var body := CreatureVisuals.spawn("mother", 0.0)
	m.add_child(body)
	m.look = CreatureVisuals.of(body)
	level.add_child(m)
	if is_awake:
		m._stand()
	else:
		m.position = LevelBuilder.v3(d.bed)
		m.rotation_degrees.y = float(d.yaw)
		m.look.asleep = true
		m.look.player.play("sleep")
		m._blanket = (load("res://assets/props/mother_blanket.gltf") as PackedScene).instantiate()
		m.add_child(m._blanket)
	return m


## The veil goes, she opens her eyes and sits up. About six seconds.
func wake() -> void:
	if awake:
		return
	awake = true
	if is_instance_valid(_veil):
		var t := _veil.create_tween()
		t.tween_property(_veil, "scale", Vector3(1.0, 0.02, 1.0), 1.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_callback(_veil.queue_free)
	await get_tree().create_timer(1.7, false).timeout
	look.asleep = false
	look.player.play("wake", 0.4)
	if is_instance_valid(_blanket):                 # it slides down to her lap
		_blanket.create_tween().tween_property(_blanket, "position", Vector3(0, 0.03, 0.34), 1.6).set_trans(Tween.TRANS_SINE).set_delay(0.5)
	await look.player.animation_finished


func _stand() -> void:
	awake = true
	position = LevelBuilder.v3(_d.stand)
	rotation_degrees.y = float(_d.stand_yaw)
	look.player.play("idle")
	if is_instance_valid(_veil):
		_veil.queue_free()


## After the dawn: up from the bed, behind a white flash or the black of a door.
func stand_up() -> void:
	if is_instance_valid(_blanket):
		_blanket.queue_free()
	_stand()
