class_name Felix
extends Node3D
## The cat: stands at the posts of *_population.json, walks his loop, follows her in the hall and talks.
## Lines are data (assets/data/felix_lines.json). One with a recording in assets/audio/voice/<lang>/<id>.mp3 is spoken,
## the others start with a meow or a purr.

signal says(text: String, seconds: float)

const TALK_RADIUS := 2.0

var pop: Population
var level := ""
var post := {}
var model: Node3D
var look: CreatureVisuals
var busy_until := 0.0                      ## he is talking
var last_line := ""

var _b := {}
var _i := 0
var _wait := 0.0
var _t := 0.0
var _queue := []                           ## clips to play one after another
var _sitting := false
var _pet := 0.0
var _y := 0.0


static func make(p: Population, lv: String, why := "enter") -> Felix:
	var f := Felix.new()
	f.name = "FelixActor"
	f.pop = p
	f.level = lv
	f.post = f._choose(why)
	if f.post.is_empty():
		return null
	p.add_child(f)
	f._stand_up()
	return f


func _choose(why: String) -> Dictionary:
	var list := []
	var sum := 0.0
	for a in pop.data.actors:
		if a.trigger.on == why:
			list.append(a)
			sum += float(a.trigger.get("weight", 1))
	if list.is_empty():
		return pop.data.actors[0] if pop.data.actors.size() > 0 else {}
	if why == "enter" and not Game.s.visited.has(level) and pop.data.felix.has("first"):
		return pop.post(pop.data.felix.first)
	var r := randf() * sum
	for a in list:
		r -= float(a.trigger.get("weight", 1))
		if r <= 0.0:
			return a
	return list[0]


func _stand_up() -> void:
	add_to_group("felix")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	model = pop.place_felix(post.name)
	model.reparent(self, false)
	model.transform = Transform3D.IDENTITY
	pop.felix = null
	look = CreatureVisuals.of(model)
	position = LevelBuilder.v3(post.pos)
	_y = position.y
	rotation.y = deg_to_rad(post.yaw)
	_b = Population.behaviour(post.behaviour)
	_wait = 1.0
	_sitting = post.behaviour in ["sit", "lie"]
	look.player.play(post.clip if _sitting else "idle")
	look.player.seek(randf() * 2.0, true)


func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_t += dt
	_pet = maxf(0.0, _pet - dt)
	var h := Hero.nearest(get_tree(), global_position)
	if not h:
		return
	var d := h.global_position.distance_to(global_position)
	match post.behaviour:
		"walk_loop":
			_loop(dt, d)
		"follow":
			_follow(dt, h, d)
		"sit", "idle":
			if d < float(_b.get("look_at_hero", 0)):
				_face(h.global_position, dt, 70)


func _loop(dt: float, d: float) -> void:
	if _wait > 0.0 or d < 1.3 or talking():
		_wait -= dt
		_play("idle")
		return
	var path: Array = post.path
	if _go(LevelBuilder.v3(path[_i]), float(_b.speed), dt):
		_i = (_i + 1) % path.size()
		if randf() < float(_b.pause_chance):
			_wait = randf_range(_b.pause[0], _b.pause[1])


func _follow(dt: float, h: Hero, d: float) -> void:
	var a: Dictionary = post.area
	var p := h.global_position
	var inside: bool = p.x > a.min[0] and p.x < a.max[0] and p.y > a.min[1] and p.y < a.max[1] and p.z > a.min[2] and p.z < a.max[2]
	if inside and d > (float(_b.start) if _sitting else float(_b.stop)):
		_sitting = false
		_go(p, float(_b.speed) * (1.7 if d > 6.0 else 1.0), dt)
	else:
		if not _sitting:
			_sitting = true
			look.player.play("sit", 0.2)
			look.player.queue("sit_idle")
		_face(p, dt, 60)


func _go(to: Vector3, speed: float, dt: float) -> bool:
	var v := to - global_position
	v.y = 0.0
	if v.length() < 0.15:
		return true
	_face(to, dt, 200)
	global_position += v.normalized() * minf(speed * dt, v.length())
	position.y = _y
	_play("walk", speed / 0.4)
	return false


func _face(to: Vector3, dt: float, deg: float) -> void:
	var v := to - global_position
	if Vector2(v.x, v.z).length() > 0.3:
		rotation.y = rotate_toward(rotation.y, atan2(v.x, v.z), deg_to_rad(deg) * dt)


func _play(c: String, speed := 1.0) -> void:
	if look.player.current_animation != c:
		look.player.play(c, 0.25)
	look.player.speed_scale = speed


func talking() -> bool:
	return Time.get_ticks_msec() / 1000.0 < busy_until


# ------------------------------------------------------------------ words
## A random line of a group; the same one never comes twice in a row. Returns its text.
func say(group: String, args := []) -> String:
	var list: Array = Tx.felix().get(group, [])
	if list.is_empty():
		return ""
	var seen: Dictionary = Game.s.said
	var fresh := list.filter(func(l): return not seen.has(l.id))
	if fresh.is_empty():
		for l in list:
			seen.erase(l.id)
		fresh = list.filter(func(l): return l.id != last_line)
		if fresh.is_empty():
			fresh = list
	var line: Dictionary = fresh[randi() % fresh.size()]
	seen[line.id] = true
	return speak(line, args)


func speak(line: Dictionary, args := []) -> String:
	last_line = line.id
	var text: String = line.get(Game.lang(), line.en)
	if args.size() > 0:
		text = text % args
	var secs := clampf(1.8 + text.length() * 0.055, 2.5, 9.0)
	var spoken := Sfx.voice(line.id)
	if spoken > 0.0:
		secs = maxf(secs, spoken + 0.6)
	else:
		Sfx.play_at(line.get("sound", "meow"), global_position, -2.0, randf_range(0.92, 1.06))
	busy_until = Time.get_ticks_msec() / 1000.0 + secs
	says.emit(text, secs)
	return text


## She talks to him: a hint what to do next, or a purr when he lies on something soft.
func talk() -> void:
	if talking():
		return
	if post.behaviour == "lie" and _pet <= 0.0:
		_pet = 25.0
		Sfx.play_at("purr", global_position, 0.0)
		if randf() < 0.5:
			say("pet")
			return
	if level == "library" and Game.lit_count("library") > 0 and randf() < 0.6:
		say("lore")
		return
	var h := hint()
	say(h[0], h[1])


## What is worth doing now, from the state of the world: [group of lines, arguments].
static func hint() -> Array:
	var g := Game
	var moon: int = g.count("essence_moon")
	var recipes: Array = g.loot.recipes
	if not g.s.cache.is_empty():
		return ["hint_cache", []]
	if not g.door_open("INT_door_greenhouse") and moon >= int(g.loot.doors.INT_door_greenhouse.essence_moon):
		return ["hint_greenhouse_open", []]
	if g.door_open("INT_door_greenhouse") and not g.door_open("INT_door_library") and g.can_pay(g.loot.doors.INT_door_library):
		return ["hint_library_open", []]
	if g.door_open("INT_door_greenhouse") and g.lit_count("greenhouse") == 0:
		return ["hint_greenhouse_light", []]
	if g.door_open("INT_door_library") and g.lit_count("library") == 0:
		return ["hint_library_light", []]
	if g.count("ammo_moon") + g.count("ammo_fire") + g.count("ammo_burst") <= 2 and moon > 0:
		return ["hint_anvil", []]
	for r in recipes:
		if r.station == "cauldron" and g.recipe_open(r) and g.can_pay(r.use):
			return ["hint_cauldron", []]
	if g.s.ring1:
		return ["hint_dawn", []]
	if int(g.s.kills) >= 9 and not g.s.zones_killed.has("ZONE_bear_1"):
		return ["hint_bear", []]
	if g.door_open("INT_door_greenhouse") and g.lit_count("greenhouse") > 0 and not g.s.stations.has("INT_station_fireflower"):
		return ["hint_flowers", []]
	return ["hint_hunt", []]
