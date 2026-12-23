class_name WispField
extends Node3D
## The will-o'-wisps of the swamp (layout.wisps: [{pos, to, warm}]). Whoever comes near is lured: the light glides away over the deep mire and
## draws the hero after it, softly but all the time. The torch potion or a shot puts it out for this visit. Every player has lights of his own:
## nothing about them goes over the line.

const NEAR := 7.5
const PULL := 1.0                          ## metres per second
const BURNT := 5.0                         ## how far the torch reaches

var world: Node3D
var list := []                             ## {wisp, from, to, k: how far it has glided, out}
var _hum := 0.0


static func make(w: Node3D, data: Array) -> WispField:
	var f := WispField.new()
	f.name = "Wisps"
	f.world = w
	for i in data.size():
		var d: Dictionary = data[i]
		var warm: bool = d.get("warm", false)
		var x := Wisp.make(Color(1.0, 0.72, 0.3) if warm else (Color(0.4, 0.75, 1.0) if i % 4 == 3 else Color(0.45, 1.0, 0.7)), i % 2 == 0)
		x.seed_t = i
		x.home = LevelBuilder.v3(d.pos)
		x.position = x.home
		f.add_child(x)
		f.list.append({"wisp": x, "from": x.home, "to": LevelBuilder.v3(d.to), "k": 0.0, "out": false})
	return f


func _process(dt: float) -> void:
	var h: Hero = world.hero
	if h == null or not is_instance_valid(h):
		return
	var lit := h.buffed("potion_torch")
	var pulled := false
	for o in list:
		if o.out:
			continue
		var p: Vector3 = o.wisp.home
		var d := Beast._flat(p - h.global_position)
		var near := d.length() < NEAR and h.alive and not h.frozen
		if near and lit and d.length() < BURNT:
			put_out(o)
			continue
		var way := (o.from as Vector3).distance_to(o.to)
		if near and d.length() < 5.0:                       # keeps its distance, always towards the deep
			o.k = minf(1.0, o.k + dt * 2.2 / maxf(way, 0.1))
		elif not near:
			o.k = maxf(0.0, o.k - dt * 0.6 / maxf(way, 0.1))
		o.wisp.home = (o.from as Vector3).lerp(o.to, o.k)
		if near and not lit and not pulled and world.wild() and not Game.cleared(world.level_id) and not world._boss_near():
			pulled = true
			var to := Beast._flat((o.to as Vector3) - h.global_position)
			if to.length() > 0.5:
				h.lured = to.normalized() * PULL * (1.0 - d.length() / NEAR * 0.6)
	_hum -= dt
	if pulled and _hum <= 0.0:
		_hum = 5.0
		Sfx.play_at("mark", h.global_position, -14.0, 0.6)
		if world.felix and not Game.s.said.has("wisp"):
			Game.s.said["wisp"] = true
			world.felix.say("wisp")


func put_out(o: Dictionary) -> void:
	o.out = true
	o.wisp.go_out()
	Sfx.play_at("melt", o.wisp.global_position, -8.0, 1.7)


## A shot from `a` to `b` puts out what it passes.
func shot(a: Vector3, b: Vector3) -> void:
	for o in list:
		if not o.out and Geometry3D.get_closest_point_to_segment(o.wisp.global_position, a, b).distance_to(o.wisp.global_position) < 0.55:
			put_out(o)
