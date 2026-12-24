class_name HeroLeo
extends Hero
## Leo: the sword. Three light slashes in a row, a heavy blow that knocks down, a lunge out of the run, a rune shield that parries when it
## is raised at the last moment, a roll with invulnerability, and stamina that pays for all of it.
##
## One action at a time: `act` is its name (also the name of its clip) and `act_t` its time, on the hero's own clock, so a hit stop holds
## only him and his prey, never the world. The way of the blade through each clip is baked in leo.json (build_leo.py), so what a swing
## touches does not depend on the frame rate or on the animation player.

signal landed(at: Vector3, act: String)    ## a heavy blow on the ground, the point of a lunge: roots and rotten walls give way

const STAMINA := 100.0
const REGEN := 32.0                        ## per second, after REGEN_WAIT without spending
const REGEN_WAIT := 0.6
const COST := {"slash_1": 11.0, "slash_2": 11.0, "slash_3": 14.0, "heavy": 28.0, "lunge": 20.0, "dodge": 22.0}
const LIGHT := ["slash_1", "slash_2", "slash_3"]
const ATTACKS := ["slash_1", "slash_2", "slash_3", "heavy", "lunge"]
const COMBO_WAIT := 0.45                   ## the next slash still goes on with the combo
const BUFFER := 0.42                       ## a button pressed too early waits so long
const BLOCK_WALK := 1.5
const BLOCK_MAX := 1.6                     ## the shield burns out
const BLOCK_REST := 0.35
const BLOCK_ARC := 0.2                     ## cosine of the half-angle he covers, about 78 degrees
const PARRY := 0.22                        ## a bite this soon after the shield went up is parried
const DODGE_WAY := 3.6
const DODGE_TIME := 0.52
const DODGE_SAFE := [0.03, 0.42]
const REACH := {"slash_1": 3.2, "slash_2": 3.2, "slash_3": 3.2, "heavy": 3.4, "lunge": 5.6}      ## where he looks for prey
const STRIDE := {"slash_1": 1.1, "slash_2": 1.1, "slash_3": 1.2, "heavy": 1.0, "lunge": 1.4}     ## how far he steps after it, on top of the clip
const REACH_UP := 0.9                      ## the edge of moonlight above the blade: the stars of a boss may hang this much higher than the cut
const WEAK_HELP := [0.0, 0.10]             ## metres the blade may miss the weak spot by: of a beast on guard, of one that lies open

var stamina := STAMINA
var act := ""
var act_t := 0.0
var combo := 0                             ## the slash that comes next, 0..2
var parries := 0                           ## statistics for the autotest
var blocks := 0
var shield: ShotFx.Shield
var trail: ShotFx.Trail

var _fight := {}
var _dir := Vector3.BACK                   ## where the action goes
var _was_t := 0.0
var _freeze := 0.0                         ## hit stop
var _bend_goal := 0.0
var _extra := 0.0                          ## metres to add before the hit
var _near := Vector2.ZERO                  ## clamp of the step when the prey is close: [distance left, unused]
var _prey: Beast                           ## the one this swing is meant for
var _touched := {}                         ## beast -> [time of the first touch, point] or true when it is done
var _slammed := false
var _spent_t := 9.0
var _combo_t := 0.0
var _want := ""                            ## a button that waits
var _want_t := 0.0
var _rest_t := 0.0                         ## until the shield may go up again
var _let_go := true                        ## the block button was released since the last shield
var _palm: Node3D
var _blade_mesh := []
var _blade_glow: StandardMaterial3D
var _blade_lamp: OmniLight3D
var _fallen := 0.0                         ## seconds since he fell, for the camera


func _init() -> void:
	who = "leo"
	_weapon_node = "WEAPON_sword"
	_suffix = "_sword"
	_pace = [1.28, 4.66]
	eye = 1.68
	_moves = MOVES.merged({"drink": ["drink", 0.15, 1.75, 1.6], "throw": ["throw", 0.3, 1.25, 1.7], "wave": ["wave", 0.1, 2.0, 1.3]}, true)
	_cam = {"dist": 2.9, "aim_dist": 2.9, "side": 0.72, "aim_side": 0.72, "fov": 68.0, "aim_fov": 68.0}


func _made() -> void:
	_fight = CreatureVisuals.data("leo").fight
	_palm = model.find_child("SOCKET_shield", true, false)
	_blade_glow = Potions.blade_glow()
	for m: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false) + ([weapon] if weapon is MeshInstance3D else []):
		_blade_mesh.append(m)
	shield = ShotFx.Shield.new()
	add_child(shield)
	trail = ShotFx.Trail.new()
	add_child(trail)


func energy() -> float:
	return stamina / STAMINA


## The sword is charged with moonlight, by a potion or by a shot of Selena into the raised blade.
func glowing() -> bool:
	return buffed("potion_moon")


## Where a moon charge can catch the raised sword.
func sword_spot() -> Vector3:
	return _palm.global_position.lerp(global_position + Vector3.UP * 1.25, 0.4)


func charge(seconds: float) -> void:
	buffs["potion_moon"] = maxf(float(buffs.get("potion_moon", 0.0)), seconds)
	Sfx.play_at("sword_charged", global_position, 2.0)
	Potions.splash(self, "potion_moon")
	_tell("enchant", {"item": "potion_moon"})


func _show_buffs(dt: float) -> void:
	super(dt)
	var on := glowing()
	if on != (_blade_lamp != null):
		for m: MeshInstance3D in _blade_mesh:
			m.material_overlay = _blade_glow if on else null
		if on:
			_blade_lamp = OmniLight3D.new()
			_blade_lamp.light_color = Color(0.5, 0.72, 1.0)
			_blade_lamp.omni_range = 4.5
			weapon.add_child(_blade_lamp)
			var tip := model.find_child("MARK_blade_tip", true, false) as Node3D
			if tip:
				_blade_lamp.global_position = tip.global_position.lerp(weapon.global_position, 0.45)
		else:
			_blade_lamp.queue_free()
			_blade_lamp = null
	if on:
		var last := clampf(float(buffs.potion_moon) / 1.5, 0.25, 1.0)
		_blade_lamp.light_energy = (1.7 + 0.3 * sin(Time.get_ticks_msec() * 0.012)) * last
		trail.power = 2.4
	else:
		trail.power = 1.0


func blocking() -> bool:
	return act in ["block", "block_hit"]


func attacking() -> bool:
	return act in ATTACKS


# ------------------------------------------------------------------ the clock of an action
func _timers(dt: float) -> void:
	_spent_t += dt
	_rest_t = maxf(0.0, _rest_t - dt)
	_want_t -= dt
	if _want_t <= 0.0:
		_want = ""
	if _spent_t > REGEN_WAIT and not blocking():
		stamina = minf(STAMINA, stamina + REGEN * dt)
	if act == "":
		_combo_t -= dt
		if _combo_t <= 0.0:
			combo = 0
	elif not alive or (frozen and not puppet):
		_end()
	var own := dt
	if _freeze > 0.0:
		_freeze -= dt
		own = dt * 0.04
	_was_t = act_t
	if act != "":
		act_t += own
		_go_on()
	shield.step(dt, act == "block" or act == "block_hit" or (act == "parry" and act_t < 0.12), _palm.global_position, model.global_basis.z)
	trail.step(own)


func _go_on() -> void:
	if attacking():
		_aim_swing()
		var w: Array = _fight[act].hit
		if act_t > float(w[0]) - 0.04 and _was_t < float(w[1]) + 0.05:
			_draw_trail(maxf(_was_t, float(w[0]) - 0.04), minf(act_t, float(w[1]) + 0.05))
		if not puppet:
			_sweep_blade(maxf(_was_t, float(w[0])), minf(act_t, float(w[1])))
		if act == "heavy" and act_t > 0.665 and not _slammed:
			_slammed = true
			var tip: Vector3 = _blade(act_t)[1]
			ShotFx.slam(get_parent(), Vector3(tip.x, global_position.y + 0.06, tip.z), _dir)
			Sfx.play_at("slam", global_position, -1.0)
			shake(0.5)
			landed.emit(Vector3(tip.x, global_position.y + 0.5, tip.z), "heavy")
		if act == "lunge" and act_t > float(w[0]) + 0.08 and not _slammed:
			_slammed = true
			landed.emit(_blade(act_t)[1], "lunge")
	if act != "block" and act_t >= float(CreatureVisuals.data("leo").clips[act].length):
		_end()


func _start(a: String, dir: Vector3, prey: Beast = null) -> void:
	act = a
	act_t = 0.0
	_was_t = 0.0
	_freeze = 0.0
	_slammed = false
	_touched.clear()
	_prey = prey
	if dir != Vector3.ZERO:
		_dir = dir
	_bend_goal = 0.0
	_extra = 0.0
	var clip := a
	if a == "block" and _speed > 0.25:
		clip = "block_walk"
	_play(clip, {"parry": 0.03, "block": 0.07, "block_hit": 0.04, "stagger": 0.08, "dodge": 0.06}.get(a, 0.07), 1.0, a != "block")
	match a:
		"slash_1", "slash_2", "slash_3", "lunge":
			trail.clear()
			Sfx.play_at("swing", global_position, -3.0 if a != "lunge" else -1.0, {"slash_2": 1.08, "slash_3": 0.92, "lunge": 0.86}.get(a, 1.0))
		"heavy":
			trail.clear()
			Sfx.play_at("swing_heavy", global_position, -1.0)
		"dodge":
			Sfx.play_at("dodge", global_position, -4.0)
		"block":
			Sfx.play_at("shield_up", global_position, -7.0)
		"block_hit":
			Sfx.play_at("block", global_position, 0.0)
			shield.flash(0.6)
		"parry":
			Sfx.play_at("parry", global_position, 2.0)
			shield.flash(0.75)
			ShotFx.parry(get_parent(), _palm.global_position + _dir * 0.35)
		"stagger":
			Sfx.play_at("guard_break", global_position, 0.0)
			shield.shatter()
	_tell("act", {"act": a, "dir": _dir})


func _end() -> void:
	if act == "":
		return
	if act == "block":
		_rest_t = BLOCK_REST
	if act in LIGHT:
		_combo_t = COMBO_WAIT
	act = ""
	act_t = 0.0
	_freeze = 0.0
	_bend_goal = 0.0
	_tell("act", {"act": "", "dir": _dir})


func perform(action: String, data := {}) -> void:
	if action == "act":
		if data.act == "":
			_end()
		else:
			model.rotation.y = atan2(data.dir.x, data.dir.z)
			_start(data.act, data.dir)
	elif action == "hit":                      # the blade of the owner met something: the same short stop
		_freeze = data.stop
	else:
		super(action, data)


# ------------------------------------------------------------------ the buttons
func _actions(_dt: float) -> void:
	for a in ["fire", "heavy", "dodge"]:
		if input.take(a):
			_want = a
			_want_t = BUFFER
	if not input.aim:
		_let_go = true
	if act == "block" and (not input.aim or act_t > BLOCK_MAX):
		_end()
	if _hold > 0.0:
		return
	var moving := input.move.length() > 0.2
	if act != "" and act != "block" and moving and act_t >= _free_at():
		_end()
	if not on_ground:
		return
	match _want:
		"dodge":
			if _may_dodge() and _pay("dodge"):
				_want = ""
				_start("dodge", _stick() if moving else _away())
		"heavy":
			if armed and _may_attack() and _pay("heavy"):
				_want = ""
				_attack("heavy")
		"fire":
			if not armed:
				_want = ""
			elif _may_attack():
				var a: String = LIGHT[combo]
				if act == "" and input.sprint and _speed > RUN + 0.4:
					a = "lunge"
				if _pay(a):
					_want = ""
					_attack(a)
	if armed and input.aim and _let_go and _rest_t <= 0.0 and _may_block():
		_let_go = false
		_start("block", _face_way())


func _free_at() -> float:
	return float(_fight[act].free) if attacking() else {"dodge": 0.5, "parry": 0.3, "block_hit": 0.3, "stagger": 0.95}.get(act, 0.0)


func _may_attack() -> bool:
	if act == "" or act == "block":
		return true
	if attacking():
		return act_t >= float(_fight[act].chain)
	return act_t >= {"dodge": 0.44, "parry": 0.14, "block_hit": 0.2}.get(act, 9.0)


func _may_dodge() -> bool:
	if act in ["", "block"]:
		return true
	if attacking():                            # out of the wind-up and out of the recovery, not out of the cut itself
		return act_t < float(_fight[act].hit[0]) - 0.04 or act_t > float(_fight[act].hit[1]) + 0.04
	return act_t >= {"dodge": 0.5, "parry": 0.14, "block_hit": 0.12}.get(act, 9.0)


func _may_block() -> bool:
	if act == "":
		return true
	if attacking():
		return act_t < float(_fight[act].hit[0]) - 0.1 or act_t > float(_fight[act].hit[1]) + 0.05
	return act_t >= {"dodge": 0.46, "parry": 0.3, "block_hit": 0.3}.get(act, 9.0)


## Some stamina is enough, but the bar must come back above nothing first.
func _pay(a: String) -> bool:
	if stamina < 4.0:
		return false
	stamina = maxf(0.0, stamina - float(COST[a]) * float(Game.effect("stamina_cost", 1.0)))
	_spent_t = 0.0
	return true


func _attack(a: String) -> void:
	combo = (LIGHT.find(a) + 1) % 3 if a in LIGHT else 0
	var want := _stick() if input.move.length() > 0.2 else forward()
	_start(a, want, seek(float(REACH[a]), want))
	if _prey:
		_aim_at_prey()
		var gap := _gap()
		var own := _way(float(_fight[a].hit[0]) + 0.06)
		_extra = clampf(gap - own, 0.0, float(STRIDE[a]))
	if a != "heavy":
		_plan_bend()


func _stick() -> Vector3:
	var b := Basis(Vector3.UP, cam_yaw)
	return (b.x * input.move.x - b.z * input.move.y).normalized()


## Without the stick he rolls away from the one he fights, or straight ahead.
func _away() -> Vector3:
	if target:
		var d := global_position - target.global_position
		d.y = 0.0
		if d.length() > 0.1:
			return d.normalized()
	return Vector3(model.global_basis.z.x, 0, model.global_basis.z.z).normalized()


func _face_way() -> Vector3:
	if target:
		var d := target.global_position - global_position
		d.y = 0.0
		if d.length() > 0.1:
			return d.normalized()
	return forward()


# ------------------------------------------------------------------ the prey
## The beast he means: near, and in the direction of the stick or of the view.
func seek(reach: float, dir: Vector3) -> Beast:
	var best: Beast = null
	var score := INF
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		var d := b.global_position - global_position
		if absf(d.y) > 1.8 + b.above():
			continue
		d.y = 0.0
		var n := maxf(0.0, d.length() - b.reach())
		if n > reach:
			continue
		var c := d.normalized().dot(dir) if d.length() > 0.05 else 1.0
		if c < (0.1 if n > 1.0 else -0.5):
			continue
		var s := n + (1.0 - c) * 2.2 - (0.5 if b == target else 0.0) - (0.8 if b.open_t > 0.0 else 0.0)
		if s < score:
			score = s
			best = b
	return best


func _find_target() -> Beast:
	if not armed or not alive or frozen:
		return null
	if attacking() and _prey and is_instance_valid(_prey) and _prey.can_be_hit():
		return _prey
	return seek(3.6, _stick() if input.move.length() > 0.2 else forward())


func _aim_at_prey() -> void:
	var d := _prey.global_position - global_position
	if _prey.open_t > 0.0:
		d = _prey.look.weak_position() - global_position
	d.y = 0.0
	if d.length() > 0.15:
		_dir = d.normalized()


## How far his feet still are from the best place to strike from.
func _gap() -> float:
	var d := _prey.global_position - global_position
	d.y = 0.0
	return d.length() - _prey.reach() - 0.95


## He follows the prey with the body until the blade falls.
func _aim_swing() -> void:
	if puppet or _prey == null or not is_instance_valid(_prey) or not _prey.can_be_hit():
		return
	if act_t < float(_fight[act].hit[0]) + 0.03:
		_aim_at_prey()


## Bends the spine so that the cut goes through the body of the prey, or through the weak spot of one that lies open.
func _plan_bend() -> void:
	if _prey == null:
		return
	var p := _prey.global_position + Vector3.UP * float(_prey.info.size_m[1]) * 0.5
	if _prey.open_t > 0.0:
		p = _prey.look.weak_position()
	var gap := maxf(0.0, _gap() - _way(float(_fight[act].hit[0]) + 0.06) - _extra)
	var flat := p - global_position
	var at := Vector3(0.0, flat.y, maxf(0.7, Vector2(flat.x, flat.z).length() - _way(float(_fight[act].hit[0]) + 0.06) - _extra - gap))
	var best := INF
	var w: Array = _fight[act].hit
	for i in 20:
		var a := deg_to_rad(18.0 - i * 4.0)
		var miss := INF
		for k in 13:
			var s := _bent(lerpf(w[0], w[1], k / 12.0), a)
			miss = minf(miss, Geometry3D.get_closest_point_to_segment(at, s[0].lerp(s[1], 0.35), s[1]).distance_to(at))
		miss += absf(a) * 0.12
		if miss < best:
			best = miss
			_bend_goal = a


# ------------------------------------------------------------------ the blade
func _sample(list: Array, i: float) -> Vector3:
	var a := clampi(int(i), 0, list.size() - 1)
	var b := mini(a + 1, list.size() - 1)
	var p: Array = list[a]
	var q: Array = list[b]
	return Vector3(p[0], p[1], p[2]).lerp(Vector3(q[0], q[1], q[2]), clampf(i - a, 0.0, 1.0))


## [base, tip] at a time of the action, in the space of the body, with the spine bent by `angle`.
func _bent(t: float, angle: float) -> Array:
	var f: Dictionary = _fight[act]
	var i := t * float(f.rate)
	var w := _sample(f.waist, i) + Vector3.UP * 0.12
	var b := Basis(Vector3.RIGHT, -angle)
	return [w + b * (_sample(f.base, i) - w), w + b * (_sample(f.tip, i) - w)]


## The same in the world.
func _blade(t: float) -> Array:
	var s := _bent(t, _bend.angle)
	var x := Transform3D(Basis(Vector3.UP, model.rotation.y), global_position)
	return [x * (s[0] as Vector3), x * (s[1] as Vector3)]


func _draw_trail(a: float, b: float) -> void:
	var n := maxi(1, ceili((b - a) * 160.0))
	for i in n:
		var s := _blade(lerpf(a, b, (i + 1.0) / n))
		trail.add(s[0], s[1])


## Everything the edge met between two moments. The weak spot counts first: a touch of the body waits a moment for it.
func _sweep_blade(a: float, b: float) -> void:
	var over := act_t >= float(_fight[act].hit[1])
	if b > a:
		var n := maxi(1, ceili((b - a) * 120.0))
		for i in n:
			var t := lerpf(a, b, (i + 1.0) / n)
			var s := _blade(t)
			for o: Beast in get_tree().get_nodes_in_group("beasts"):
				if o.can_be_hit() and not (_touched.has(o) and _touched[o] is bool) and o.global_position.distance_squared_to(global_position) < 30.0 + o.reach() * 12.0:
					_touch(o, s[0], s[1], t)
	for o in _touched.keys():
		if not is_instance_valid(o):
			_touched.erase(o)
		elif _touched[o] is Array and (over or act_t > float(_touched[o][0]) + 0.045):
			_cut(o, false, _touched[o][1])


func _touch(o: Beast, base: Vector3, tip: Vector3, t: float) -> void:
	for i in o.look.open_spots:
		var p := o.look.sockets[i].global_position
		var c := Geometry3D.get_closest_point_to_segment(p, base, tip)
		if o is Boss:
			c.y = minf(p.y, c.y + REACH_UP) if p.y > c.y else c.y
		if c.distance_to(p) < o.spot_radius(i) + float(WEAK_HELP[int(o.open_t > 0.0)]) and o.spot_visible(i, global_position + Vector3.UP * 1.2) and _clear_to(p):
			_cut(o, true, p, i)
			return
	if _touched.has(o):
		return
	var x := o.global_transform.affine_inverse()
	var size := Vector3(float(o.info.size_m[0]), float(o.info.size_m[1]), float(o.info.size_m[2])) * 0.9
	var box := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size).grow(0.09)
	var at: Variant = box.intersects_segment(x * base, x * tip)
	if at == null and box.has_point(x * tip):
		at = x * tip
	if at != null and _clear_to(o.global_position + Vector3.UP * 0.4):
		_touched[o] = [t, o.global_transform * (at as Vector3)]


## No cutting through walls and trunks.
func _clear_to(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.1, p + Vector3.UP * 0.05, LAYER_WORLD, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _cut(o: Beast, weak: bool, at: Vector3, spot := 0) -> void:
	_touched[o] = true
	combat_t = 0.0
	var stop: float = 0.15 if weak else {"heavy": 0.13, "slash_3": 0.09, "lunge": 0.09}.get(act, 0.06)
	_freeze = maxf(_freeze, stop)
	shake(0.55 if weak or act == "heavy" else 0.28)
	_tell("hit", {"stop": stop})
	struck.emit(o, {"act": act, "weak": weak, "spot": spot, "at": at, "dir": _dir, "stop": stop, "heavy": act == "heavy", "strong": act in ["slash_3", "lunge", "heavy"],
		"glow": glowing(), "damage": damage_of(act, glowing())})


static func damage_of(a: String, glow: bool) -> float:
	return float(Game.loot.sword.damage["light" if a in LIGHT else a]) * Game.effect("sword_damage", 1.0) * (float(Net.coop_data().glow.damage) if glow else 1.0)


# ------------------------------------------------------------------ bites
func hurt(amount: float, from: Vector3, by: Beast = null) -> bool:
	if puppet or not alive or frozen:
		return super(amount, from, by)
	if act == "dodge" and act_t > DODGE_SAFE[0] and act_t < DODGE_SAFE[1]:
		return true
	if act == "parry" and act_t < 0.35:        # the rest of the pack does not spoil the moment
		return true
	if blocking() and invulnerable <= 0.0:
		var d := from - global_position
		d.y = 0.0
		if d.normalized().dot(model.global_basis.z) > BLOCK_ARC:
			combat_t = 0.0
			if act == "block" and act_t < PARRY:
				parries += 1
				stamina = minf(STAMINA, stamina + 20.0)
				_start("parry", d.normalized(), by)
				shake(0.4)
				_freeze = 0.09
				if by:
					by.parried(global_position)
				return true
			_spent_t = 0.0
			amount *= Game.mine("damage")
			stamina -= amount * 1.1
			_push = -d.normalized() * (1.2 + amount * 0.05)
			invulnerable = 0.25
			if stamina <= 0.0:                     # the guard is broken: he feels a part of it
				stamina = 0.0
				_start("stagger", d.normalized())
				shake(0.6)
				health = maxf(1.0, health - amount * 0.35)
				hurt_by.emit(amount * 0.35)
				return true
			blocks += 1
			_start("block_hit", d.normalized())
			shake(0.25)
			return true
	var was := health
	var got := super(amount, from, by)
	if health < was and act != "" and _flinches():
		_end()
	return got


## The heavy blow is not stopped by a bite once the sword is up.
func _flinches() -> bool:
	return not (act == "heavy" and act_t > 0.3)


func die() -> void:
	_end()
	super()


func gesture(clip: String) -> float:
	_end()
	return super(clip)


func revive() -> void:
	super()
	stamina = STAMINA


# ------------------------------------------------------------------ movement and clips
func _can_walk() -> bool:
	return _hold <= 0.0 and stun_t <= 0.0 and (act == "" or act == "block")


func _top(m: Vector2) -> float:
	return BLOCK_WALK if act == "block" else super(m)


func _turn(want: Vector3) -> Array:
	if act == "":
		return super(want)
	if act == "block":
		_dir = _face_way()
	return [_dir, 24.0 if attacking() or act == "dodge" else 18.0]


## Metres of the clip up to a time.
func _way(t: float) -> float:
	var m: Array = _fight[act].move
	var i := clampf(t * float(_fight[act].move_rate), 0.0, m.size() - 1.0)
	return lerpf(m[int(i)], m[mini(int(i) + 1, m.size() - 1)], i - int(i))


func _drive(dt: float) -> Variant:
	if act == "" or act == "block" or not on_ground:
		return null
	if act == "dodge":
		var a := clampf(_was_t / DODGE_TIME, 0.0, 1.0)
		var b := clampf(act_t / DODGE_TIME, 0.0, 1.0)
		return _dir * DODGE_WAY * (_roll(b) - _roll(a)) / dt
	if act == "stagger":
		return Vector3.ZERO
	var step := _way(act_t) - _way(_was_t)
	if attacking():
		var t0 := float(_fight[act].hit[0]) + 0.04
		step += _extra * (smoothstep(0.0, t0, act_t) - smoothstep(0.0, t0, _was_t))
		if _prey and is_instance_valid(_prey) and step > 0.0:
			step = minf(step, maxf(0.0, _gap()))
	return _dir * step / dt


static func _roll(x: float) -> float:
	return 1.0 - pow(1.0 - x, 1.7)


func _bend_to() -> float:
	return _bend_goal


func _own_clip(k: float, _moving: bool) -> bool:
	if act == "" or act == "block":
		return false
	player.speed_scale = k * (0.04 if _freeze > 0.0 else 1.0)
	return true


func _stance(k: float, moving: bool) -> bool:
	if act != "block":
		return false
	_play("block_walk" if moving else "block", 0.12, k * (clampf(_speed / 1.28, 0.6, 1.6) if moving else 1.0))
	return true


## The view follows the fight a little, unless the player turns it.
func _look_by(l: Vector2, dt: float) -> Vector2:
	if Game.settings.assist and attacking() and _prey and is_instance_valid(_prey) and l.length() < 0.004:
		var d := _prey.global_position - global_position
		var off := angle_difference(cam_yaw, atan2(-d.x, -d.z))
		if absf(off) > 0.12:
			l.x -= clampf(off, -1.0, 1.0) * dt * (1.3 if input.device == "mouse" else 2.4)
	return l


## He falls backwards, under the camera: it rises, moves off and looks at him.
func _camera(dt: float) -> void:
	super(dt)
	_fallen = 0.0 if alive else _fallen + dt
	if puppet or alive:
		return
	var k := smoothstep(0.0, 1.1, _fallen)
	var b := Basis(Vector3.UP, cam_yaw + k * 0.5) * Basis(Vector3.RIGHT, lerpf(cam_pitch, -0.62, k))
	var at := _back.global_position + Vector3.UP * 0.35
	var p := at + b.z * 3.4 * float(_sweep(at, b.z * 3.4, true))
	camera.global_transform = camera.global_transform.interpolate_with(Transform3D(b, p), k)
	model.visible = true


func net_state() -> Dictionary:
	var d := super()
	d["stamina"] = stamina
	return d


func net_apply(d: Dictionary) -> void:
	super(d)
	stamina = d.stamina
