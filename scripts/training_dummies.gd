class_name TrainingDummies
extends Node3D
## The dummies of the armoury: they shake when a charge or the blade of the hero meets them. Nothing is earned here, it is a place to try a weapon.

const REACH := 2.1

var world: Node3D
var list: Array[Node3D] = []
var hits := 0
var _act_t := 0.0
var _done := {}


static func make(w: Node3D, names: Array) -> TrainingDummies:
	var d := TrainingDummies.new()
	d.name = "TrainingDummies"
	d.world = w
	for n in names:
		var x := (w.level as Node3D).find_child(n, true, false) as Node3D
		if x:
			d.list.append(x)
	return d


func _process(_dt: float) -> void:
	var leo := world.hero as HeroLeo
	if leo == null or not leo.attacking():
		_done.clear()
		_act_t = 0.0
		return
	if leo.act_t < _act_t:                          # the next swing of the row
		_done.clear()
	_act_t = leo.act_t
	if leo.act_t < float(leo._fight[leo.act].hit[0]):
		return
	for x in list:
		var v := x.global_position - leo.global_position
		v.y = 0.0
		if not _done.has(x) and v.length() < REACH and leo.model.global_basis.z.normalized().dot(v.normalized()) > 0.35:
			_done[x] = true
			var strong: bool = leo.act in ["slash_3", "lunge", "heavy"]
			_shake(x, v.normalized(), 0.30 if strong else 0.17)
			world.show_cut(x.global_position + Vector3.UP * 1.25 - v.normalized() * 0.3, leo.model.global_basis.x, false, strong, "body")


## A charge has flown from `from` to `to`.
func shot(from: Vector3, to: Vector3, area := 0.0) -> void:
	for x in list:
		var c := x.global_position + Vector3.UP * 1.2
		if c.distance_to(to) < maxf(1.0, area):
			_shake(x, (to - from).normalized(), 0.3 if area > 0.0 else 0.2)


func _shake(x: Node3D, dir: Vector3, by: float) -> void:
	hits += 1
	if not x.has_meta("rest"):
		x.set_meta("rest", x.basis)
	var rest: Basis = x.get_meta("rest")
	var axis := Vector3.UP.cross(dir)
	axis = axis.normalized() if axis.length() > 0.1 else Vector3.RIGHT
	if x.has_meta("tween"):
		(x.get_meta("tween") as Tween).kill()
	var t := x.create_tween()
	x.set_meta("tween", t)
	t.tween_method(func(k: float): x.basis = Basis(axis, by * exp(-3.2 * k) * sin(k * 17.0)) * rest, 0.0, 1.5, 1.5)
	t.tween_callback(func(): x.basis = rest)
