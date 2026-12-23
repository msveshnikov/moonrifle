extends RefCounted
## A player for the tests of the new places: reads the signs on the ground like a person does, jumps over rings, steps out of fields,
## seeks a stone when a rifle aims at it, and hits what is open. Works for both heroes, alone and in a pair, through HeroInput only.

var hero: Hero
var bot: HeroInput
var keep := 8.0                            ## metres Selena keeps from a boss
var side := 1.0
var shots := 0
var _side_t := 0.0
var _block := 0.0
var _jump := 0.0
var _roll := 0.0


func step(b: Beast, dt: float) -> void:
	bot.move = Vector2.ZERO
	bot.sprint = false
	_side_t -= dt
	_block -= dt
	_jump -= dt
	_roll -= dt
	if _side_t < 0.0:
		_side_t = randf_range(1.2, 2.8)
		side = -side
	if hero.health < 42.0 and Game.count("potion_heal") > 0 and hero.health > 0.0:
		Game.s.potion = "potion_heal"
		bot.press("drink")
	var flee := _dangers(b)
	if b == null:
		bot.aim = false
		_go(flee, 0.0)
		return
	if hero is HeroSelena:
		_rifle(b, flee)
	else:
		_sword(b, flee)


# ------------------------------------------------------------------ signs
## This one misses no sign and knows the moment. human_brain.gd does not.
func _sees(_s: Strike) -> bool:
	return true


func _lead(_s: Object) -> float:
	return 0.0


func _dangers(b: Beast) -> Vector3:
	var flee := Vector3.ZERO
	var p := hero.global_position
	for s: Strike in hero.get_tree().get_nodes_in_group("strikes"):
		if s.done or not _sees(s):
			continue
		var soon := _lead(s)
		var d := Beast._flat(p - s.from)
		match str(s.a.kind):
			"melee", "grab":
				if s.t < s.wind + 0.14 and d.length() < float(s.a.reach_m) + 0.7:
					if hero is HeroLeo and s.t + soon > s.wind - 0.13 and s.t + soon < s.wind + 0.1 and s.a.kind == "melee":
						_block = 0.3
					flee += d.normalized() * 2.0
			"ring":
				if s.t < s.wind:
					if d.length() < float(s.a.reach_m) + 0.3 and s.t > s.wind * 0.35:
						flee += (d.normalized() if d.length() > 0.2 else Vector3.RIGHT) * 2.0
				else:
					var v := float(s.a.get("ring_speed", 7.0))
					var r := float(s.a.reach_m) * 0.5 + (s.t - s.wind) * v
					if r < float(s.a.ring_m):
						var left := (d.length() - r) / v - soon
						if left < 0.17 and left > -0.05 and _jump <= 0.0:
							_jump = 0.6
							bot.press("jump")
			"wall":
				if s.a.has("speed_mps"):
					flee += _gap(s, p)
				else:
					for x in s.things:
						var q := Beast._flat(p - (x.pos as Vector3))
						if s.t < x.up + 0.05 and q.length() < 1.9:
							flee += (q.normalized() if q.length() > 0.1 else Vector3.RIGHT)
			"bolt", "rain":
				for x in s.things:
					var q := Beast._flat(p - (x.to as Vector3))
					var over: bool = x.hit if x.hit is bool else false
					if not over and q.length() < float(s.a.get("radius", 1.3)) + 0.5 and (s.a.kind == "bolt" or x.sign != null):
						flee += (q.normalized() if q.length() > 0.1 else Vector3.RIGHT)
			"beam":
				if s.a.has("sweep"):
					flee += _shelter(s, p) if s.t < s.wind + 1.2 else Vector3.ZERO
				elif s.t < s.wind + 0.05:
					flee += d.normalized().cross(Vector3.UP) * side * 1.5
					if s.t + soon > s.wind - 0.26 and _roll <= 0.0 and hero is HeroLeo:
						_roll = 0.8
						bot.press("dodge")
			"screech":
				if s.t < s.wind + 0.05:
					flee += d.normalized() * 1.5
					if s.t + soon > s.wind - 0.25:
						_block = 0.5
			"tongue":
				if s.t < s.wind:
					flee += Beast._flat(s.at - s.from).normalized().cross(Vector3.UP) * side * 1.5
	return flee


## The nearest place where the wave has no water.
func _gap(s: Strike, p: Vector3) -> Vector3:
	var w := s._dir.cross(Vector3.UP)
	var me := Beast._flat(p - s.from).dot(w)
	var go := 1.5 + maxf(0.0, s.t - s.wind) * float(s.a.speed_mps)
	if Beast._flat(p - s.from).dot(s._dir) < go - 1.0:
		return Vector3.ZERO
	var best := 99.0
	for i in 41:
		var x := (i - 20) * 0.5
		if s.things.all(func(o): return absf((o.off as Vector3).dot(w) - x) > 1.15) and absf(x - me) < absf(best - me):
			best = x
	return Vector3.ZERO if absf(best - me) < 0.15 else w * signf(best - me) * 2.0


## Behind a stone or, without one, out of the way of the ray.
func _shelter(s: Strike, p: Vector3) -> Vector3:
	var best := Vector3.INF
	for m: Node3D in hero.get_tree().get_nodes_in_group("covers"):
		var q := m.global_position + Beast._flat(m.global_position - s.from).normalized() * 1.5
		if best == Vector3.INF or q.distance_to(p) < best.distance_to(p):
			best = q
	if best != Vector3.INF and best.distance_to(p) < 9.0:
		return Beast._flat(best - p).normalized() * 2.0 if Beast._flat(best - p).length() > 0.4 else Vector3.ZERO
	return Vector3.ZERO


# ------------------------------------------------------------------ steps
func _go(w: Vector3, face: float, fast := true) -> void:
	if w.length() < 0.05:
		return
	var q := hero.global_position + w.normalized() * 1.4      # not over an edge, not into a wall
	var space := hero.get_world_3d().direct_space_state
	var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q + Vector3.DOWN * 2.5, Hero.LAYER_WORLD))
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(hero.global_position + Vector3.UP * 0.7, q + Vector3.UP * 0.7, Hero.LAYER_WORLD))
	if g.is_empty() or not wall.is_empty() or (hero.mire.has("slow") and g.position.y < float(hero.mire.slow) and hero.global_position.y > float(hero.mire.slow)):
		w = w.rotated(Vector3.UP, 1.3 * side)
		if randf() < 0.05:
			side = -side
	var yaw := hero.cam_yaw
	bot.move = Vector2(w.normalized().dot(Basis(Vector3.UP, yaw).x), -w.normalized().dot(Basis(Vector3.UP, yaw).z)).normalized()
	bot.sprint = fast and w.length() > 1.4
	if face != 0.0:
		pass


func _look(p: Vector3, k := 0.5) -> void:
	var d := (p - hero.camera.global_position).normalized()
	hero.cam_yaw = lerp_angle(hero.cam_yaw, atan2(-d.x, -d.z), k)
	hero.cam_pitch = lerpf(hero.cam_pitch, asin(clampf(d.y, -1, 1)), k)


## The open spot that is seen from here, or -1.
func _spot(b: Beast) -> int:
	for i in b.look.open_spots:
		if b.spot_visible(i, hero.camera.global_position):
			return i
	return -1


func _rifle(b: Beast, flee: Vector3) -> void:
	var boss := b as Boss
	var d := Beast._flat(b.global_position - hero.global_position)
	var crust: bool = (boss and not boss.plates.is_empty()) or b.armor
	var i := _spot(b)
	var goal := b.look.sockets[i].global_position if i >= 0 else b.global_position + Vector3.UP * float(b.info.size_m[1]) * 0.55
	var want := "ammo_moon"
	if crust:
		for a in ["ammo_pierce", "ammo_fire", "ammo_burst"]:
			if Game.count(a) > 0 and World.opens(boss.ph().needs if boss else "crust", a.trim_prefix("ammo_")):
				want = a
	if want == "ammo_moon" and Game.count(want) == 0:
		for a in ["ammo_fire", "ammo_burst", "ammo_pierce"]:
			if Game.count(a) > 0:
				want = a
	if Game.s.ammo != want:
		bot.press("ammo_%d" % (Game.AMMO.find(want) + 1))
	bot.aim = flee.length() < 0.5 or (hero.aim_blend > 0.9 and flee.length() < 1.2)
	_look(goal)
	var w := flee
	if flee.length() < 0.3:
		var far := keep if boss else 5.0
		w = d.normalized() * clampf((d.length() - far) * 0.5, -1.0, 1.0) + d.normalized().cross(Vector3.UP) * side * 0.8
	_go(w, 1.0)
	if d.length() < 2.6 and hero.shove_t <= 0.0 and not boss:
		bot.press("shove")
	var ready: bool = hero.aim_blend > 0.85 and hero.shot_t <= 0.0 and b.can_be_hit()
	if not ready or (boss and not boss.awake):
		return
	var r: Array = hero._shot_ray()
	var h: Dictionary = hero.trace(r[0], r[1])
	if h.beast == b and (h.weak or crust or (boss and i < 0 and boss.ph().open != "always" and randf() < 0.004)):
		bot.press("fire")
		shots += 1


func _sword(b: Beast, flee: Vector3) -> void:
	var boss := b as Boss
	var d := Beast._flat(b.global_position - hero.global_position)
	var gap := d.length() - b.reach()
	_look(b.global_position + Vector3.UP * 0.8, 0.35)
	if boss == null and b.state == Beast.ATTACK and not b._hit_done:
		var left := float(b.info.clips[b._atk_clip].hit_window[0]) - b._t - _lead(b)
		if left < 0.13 and left > -0.1 and _block <= 0.0:
			_block = 0.26
	elif boss == null and b.state == Beast.CHARGE and not b._hit_done and d.length() < 0.9 + b.reach() + b._vel.length() * 0.12 and _block <= 0.0:
		_block = 0.26
	bot.aim = _block > 0.0
	if _block > 0.0:
		return
	var brave: bool = hero.act == "dodge" or b.open_t > 0.0
	if flee.length() > 0.6 and not brave:
		_go(flee, 0.0)
		return
	var crust: bool = (boss and not boss.plates.is_empty()) or b.armor or b.kind == "hedgehog"
	if gap > 1.7:
		_go(d, 0.0)
		bot.sprint = gap > 2.4
		if gap > 2.0 and gap < 3.8 and hero._speed > 5.0 and b.can_be_hit() and hero.stamina > 60.0:
			bot.press("fire")
	elif hero.act in ["", "parry"] or hero.attacking():
		if hero.stamina < 24.0 and b.open_t <= 0.0:
			_go(-d, 0.0, false)
		elif crust and hero.stamina > 30.0:
			bot.press("heavy")
		elif b.can_be_hit():
			bot.press("fire")
			shots += 1
