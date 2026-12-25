class_name Wild
extends Beast
## The eight beasts of rings 2 to 4. The stag charges like the boar and the lynx circles like the fox, with a leap; the others hunt:
## owl       flies in circles, dives, screeches (stuns)          open: in the dive and on the ground
## drowned   lies under water, rises before the hero             toad      pulls with the tongue, falls on him (jump over the ring)
## crawler   runs under the ground, bursts out under his feet     knight    a statue until somebody comes; open after its blows
## shade     melts away and comes back behind him
## Numbers: behaviours.json (how they fight), creatures.json (clips and their moments). Drawn attacks are strikes, see CASTS.

const KINDS := ["stag", "lynx", "owl", "drowned", "toad", "crawler", "knight", "shade"]
const CASTS := ["screech", "tongue", "leap", "emerge"]      ## the place in this list goes over the wire: only append

var hidden := false                        ## under water, under the ground, melted: nobody sees or hits it
var stone := false

var _cast_t := 0.0                         ## since the last screech, tongue, leap
var _cast_n := 0
var _up_t := 0.0                           ## how long the crawler or the shade has been here
var _jump := {}                            ## a leap in the air: {from, to, t0, t1, up}
var _mound: MeshInstance3D
var _alt := 0.0
var _floor_y := 0.0
var _look_down := 0.0
var _shown := false
var _pet := 0.0


func _ready() -> void:
	super()
	_cast_t = _rng.randf_range(0.0, 4.0)
	_floor_y = global_position.y


func set_mood(dawn: bool) -> void:
	super(dawn)
	if dawn:
		_reveal(false)
		stone = kind == "knight"
	else:
		stone = kind == "knight" and state == WANDER
		_reveal(_lurks() and state == WANDER)
	_show_stone(1.0 if stone else 0.0)


## Lies hidden while it waits.
func _lurks() -> bool:
	return kind in ["drowned", "crawler"]


func can_be_hit() -> bool:
	return super() and not hidden and not stone


func above() -> float:
	return 1.2 if kind == "owl" else 0.0


func spec(_group: int, i: int) -> Dictionary:
	match CASTS[clampi(i, 0, CASTS.size() - 1)]:
		"screech":
			return {"kind": "screech", "windup": info.clips.screech.cast_time, "reach_m": b.screech.radius, "stun": b.screech.stun, "damage": 0, "color": [0.6, 0.45, 1.0]}
		"tongue":
			return {"kind": "tongue", "windup": info.clips.tongue.cast_time, "reach_m": b.tongue.reach, "width": b.tongue.width, "damage": 12}
		"leap":
			return {"kind": "ring", "windup": info.clips.leap.hit_time, "sign_s": info.clips.leap.hit_time, "under_hero": true, "reach_m": 1.5, "ring_m": b.leap.ring + 0.8, "ring_speed": 6.0, "damage": info.damage}
		"emerge":
			return {"kind": "ring", "windup": 0.7, "sign_s": 0.7, "under_hero": true, "reach_m": 1.5, "ring_m": 1.6, "ring_speed": 6.0, "damage": info.damage}
	return {}


# ------------------------------------------------------------------ hidden, stone
func _reveal(hide_it: bool) -> void:
	hidden = hide_it
	_shown = false


func _more() -> int:
	return int(hidden) | int(stone) << 1


func _show_more(v: int, dt: float) -> void:
	hidden = bool(v & 1)
	if stone != bool(v & 2):
		stone = bool(v & 2)
		if not stone:
			Sfx.play_at("stone_wakes", global_position, 2.0)
	_show(dt)


func _process(dt: float) -> void:
	super(dt)
	if state != DEAD and not remote and not _asleep:
		_show(dt)


## What hidden and stone look like, on both sides.
func _show(dt: float) -> void:
	if stone or _pet > 0.0:
		_show_stone(move_toward(_pet, 1.0 if stone else 0.0, dt * 1.4))
	if kind == "shade":
		var to := 1.0 if hidden else 0.0
		if look.fade != to:
			look.fade = move_toward(look.fade, to, dt * 2.6)
		return
	if kind == "crawler":
		if _mound == null:
			_make_mound()
		_mound.visible = hidden and _vel.length() > 0.4 and not _asleep
		if _mound.visible:
			_mound.rotation.y += dt * 3.0
			_mound.scale.y = 0.8 + 0.2 * sin(_t * 14.0)
	if _shown and model.visible != hidden:
		return
	_shown = true
	model.visible = not hidden and not _asleep


func _show_stone(v: float) -> void:
	_pet = v
	look.set_petrify(v)


func _make_mound() -> void:
	var s := SphereMesh.new()
	s.radius = 0.8
	s.height = 0.9
	s.radial_segments = 14
	s.rings = 7
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.11, 0.085, 0.065)
	m.roughness = 1.0
	s.material = m
	_mound = MeshInstance3D.new()
	_mound.mesh = s
	add_child(_mound)


# ------------------------------------------------------------------ what it thinks
func _think(dt: float, near: Hero, d: float) -> void:
	_cast_t += dt
	_up_t += dt
	if peaceful() or kind == "stag":
		super(dt, near, d)
		return
	match kind:
		"lynx":
			if state == LUNGE and _hero_dist() < float(b.leap.from[1]) and _hero_dist() > float(b.leap.from[0]):
				_spring("pounce", hero.global_position, float(b.leap.up))
			elif state == CHARGE:
				_fly_leap(dt)
			else:
				super(dt, near, d)
		"owl":
			_owl(dt, near, d)
		_:
			_hunt(dt, near, d)


func _sense(near: Hero, d: float) -> void:
	if near == null or peaceful() or near.global_position.z < min_z:
		return
	match kind:
		"drowned":
			if d < float(b.rise_at):
				hero = near
				_rise("rise", "splash")
		"knight":
			if d < float(b.wake_at):
				hero = near
				_rise("wake", "stone_wakes")
		_:
			super(near, d)


## Out of the water, out of the stone.
func _rise(clip: String, sound: String) -> void:
	stone = false
	_reveal(false)
	_go(ROAR, _clip_len(clip))
	_clip(clip, 0.1, 1.0, true)
	Sfx.play_at(sound, global_position, 3.0)
	_voice("alert")


func _provoke(from: Vector3) -> void:
	if kind in ["stag", "lynx"]:
		super(from)
		return
	hero = Hero.nearest(get_tree(), from)
	if state in [WANDER, RETURN, ALERT]:
		match kind:
			"drowned": _rise("rise", "splash")
			"knight": _rise("wake", "stone_wakes")
			"owl": _go(CIRCLE, 0.6)
			_: _go(CHASE)


func _after_stagger() -> void:
	if kind in ["stag", "lynx"]:
		super()
		return
	if hero == null:
		hero = Hero.nearest(get_tree(), global_position)
	if hero == null or _lost():
		_go(RETURN)
	else:
		_go(CIRCLE if kind == "owl" else REST, 0.5)


func _pause() -> void:
	super()
	if kind == "owl" and look:
		_clip("perch", 0.4)
	if is_inside_tree() and not peaceful() and b_name != "":
		if _lurks():
			_reveal(true)
		elif kind == "knight" and hero == null:
			stone = true
			_clip("statue", 0.5)
	elif kind == "knight" and look and peaceful():
		_clip("statue", 0.5)


# ------------------------------------------------------------------ the hunters on foot
func _hunt(dt: float, near: Hero, d: float) -> void:
	match state:
		WANDER:
			if kind in ["drowned", "knight"]:
				_stop(dt)
			else:
				_wander(dt)
			_sense(near, d)
		ALERT:
			_stop(dt)
			_face(hero.global_position, dt, 260)
			if _t > float(b.get("alert", 0.6)):
				_go(CHASE)
		ROAR:                                       # rises, wakes, comes out, casts
			_stop(dt)
			_face(hero.global_position, dt, 80)
			if _t > _for:
				_go(CHASE)
		WINDUP:                                     # the tongue
			_stop(dt)
			if _t < 0.3:
				_face(hero.global_position, dt, 200)
			if _t > _for:
				_go(REST, float(b.rest))
		CHARGE:
			if _jump.is_empty():
				_dig(dt)
			else:
				_fly_leap(dt)
		CHASE:
			_chase(dt)
		ATTACK:
			_attacking(dt)
		RETREAT:                                    # the shade is away
			_vel = Vector3.ZERO
			if _t > _for:
				_come_back()
		REST:
			_stop(dt)
			_clip("idle", 0.25)
			_face(hero.global_position, dt, 110)
			if _t > float(b.get("rest", 1.0)):
				_go(RETURN) if _lost() else _go(CHASE)
		STUN, STAGGER:
			_slide(dt)
			if _t > _for:
				open_t = 0.0
				_set_rate(1.0)
				_rolled = false
				_clip("idle", 0.3)
				_after_stagger()
		RETURN:
			_run(home, float(info.run_speed) * 0.5, dt)
			if _flat(home - global_position).length() < 1.5 or _t > 20.0:
				hp = hp_max
				hero = null
				_pause()
			elif _t > 1.5 and d < 5.0:
				_sense(near, d)
		_:
			_go(CHASE)


func _chase(dt: float) -> void:
	if _lost():
		_go(RETURN)
		return
	var hd := _hero_dist()
	var speed := float(info.run_speed) * float(b.get("chase_speed", 1.0))
	match kind:
		"toad":
			if hd < 1.9:
				_attack()
				_next = REST
				return
			var ready := _cast_t > float(b.tongue.every) * 0.6
			if ready and hd < float(b.tongue.reach) - 0.3 and _cast_n % 2 == 0:
				_cast_n += 1
				_cast_t = 0.0
				_face(hero.global_position, 1.0, 400)
				_go(WINDUP, _clip_len("tongue"))
				_clip("tongue", 0.1, 1.0, true)
				cast(0, 1, hero.global_position)
				return
			if ready and hd > float(b.leap.from[0]) and hd < float(b.leap.from[1]) and _cast_n % 2 == 1:
				_cast_n += 1
				_cast_t = 0.0
				cast(0, 2, hero.global_position)
				_spring("leap", hero.global_position, float(b.leap.up))
				return
			if hd < float(b.tongue.reach) - 0.6:                  # inside the reach of the tongue, or it would sit there for ever
				_stop(dt)
				_clip("idle", 0.2)
				_face(hero.global_position, dt, 160)
			else:
				_run(hero.global_position, speed, dt)
			return
		"crawler":
			if hidden or _up_t > float(b.stay) and hd > 2.0 or hd > 9.0:      # nobody is bitten from under the ground: first it bursts out
				_go(CHARGE, _r(b.dig_time))
				_clip("burrow", 0.1, 1.3, true)
				_voice("alert")
				return
		"shade":
			if _up_t > float(b.stay) or (hd > 7.0 and _up_t > 1.2):
				_melt()
				return
		"knight":                                    # whoever walks backwards before him would never see his visor open
			speed = lerpf(speed, float(info.run_speed) * float(b.get("rush", 1.25)), clampf((_t - 2.5) / 1.5, 0.0, 1.0))
	_run(hero.global_position, speed, dt)
	if hd < _swipe_range(float(b.get("swipe_from", 2.0))):
		_attack("sweep" if kind == "knight" and _rng.randf() < float(b.sweep) else "attack")
		_next = REST


# ------------------------------------------------------------------ leaps
func _spring(clip: String, to: Vector3, up: float) -> void:
	var c: Dictionary = info.clips[clip]
	var flat := _flat(to - global_position)
	var land := to - flat.normalized() * (0.5 if clip == "pounce" else 0.0)
	var air := float(c.leap[1]) - float(c.leap[0])
	var slow := 1.0
	if clip == "pounce":                          # a long leap takes longer
		slow = clampf(air * 13.0 / maxf(flat.length(), 1.0), 0.45, 1.0)
	_jump = {"from": global_position, "to": land, "t0": float(c.leap[0]), "t1": float(c.leap[0]) + air / slow, "up": up, "clip": clip, "slow": slow}
	_go(CHARGE)
	_clip(clip, 0.08, 1.0, true)
	_voice("attack")


func _fly_leap(dt: float) -> void:
	if _jump.is_empty():
		_go(RETREAT, 1.0)
		return
	var j := _jump
	if _t < float(j.t0):                            # crouches: the moment to step aside
		_stop(dt)
		_face(hero.global_position, dt, 300)
		if j.clip == "pounce":
			j.from = global_position
			j.to = hero.global_position - _flat(hero.global_position - global_position).normalized() * 0.5
		return
	if _t < float(j.t1):
		_set_rate(float(j.slow))
		var k := (_t - float(j.t0)) / (float(j.t1) - float(j.t0))
		var p: Vector3 = (j.from as Vector3).lerp(j.to, k) + Vector3.UP * (sin(k * PI) * float(j.up) + 0.1)
		_vel = _flat(p - global_position) / maxf(dt, 0.001)
		_vel = _vel.limit_length(18.0)
		_vy = clampf((p.y - global_position.y) / maxf(dt, 0.001), -14.0, 14.0)
		if j.clip == "pounce" and not _hit_done and k > 0.45 and hero and global_position.distance_to(hero.global_position + Vector3.UP * 0.6) < float(b.leap.reach):
			_hit_done = true
			bites += 1
			if not hero.hurt(float(info.damage), global_position, self):
				Sfx.play_at("bite", global_position)
			if state != CHARGE:
				_jump = {}
		return
	_set_rate(1.0)
	_slide(dt)
	if _t > float(j.t1) + 0.45:
		_jump = {}
		_go(RETREAT if kind == "lynx" else REST, 1.2)


# ------------------------------------------------------------------ the crawler under the ground
func _dig(dt: float) -> void:
	if _t < 0.62:
		_stop(dt)
		return
	if not hidden:
		_reveal(true)
		Sfx.play_at("dig", global_position, 2.0)
	if _lost():
		_go(RETURN)
		return
	_run(hero.global_position, float(info.run_speed) * float(b.dig_speed), dt)
	if (_hero_dist() < 1.3 and _t > 1.2) or _t > _for + 1.6:
		_vel = Vector3.ZERO
		var p := global_position
		cast(0, 3, p)
		_go(ROAR, 0.7 + _clip_len("emerge") - 0.27)
		_burst_out(p)


func _burst_out(p: Vector3) -> void:
	await get_tree().create_timer(0.43, false).timeout
	if not is_inside_tree() or state == DEAD or remote:
		return
	global_position = p
	_up_t = 0.0
	_reveal(false)
	_clip("emerge", 0.02, 1.0, true)
	_voice("attack")


# ------------------------------------------------------------------ the shade
func _melt() -> void:
	_reveal(true)
	_clip("fade", 0.1, 1.0, true)
	_go(RETREAT, 0.5 + _r(b.gone))
	Sfx.play_at("melt", global_position, 0.0)


func _come_back() -> void:
	if hero == null or _lost():
		_reveal(false)
		_go(RETURN)
		return
	var back := -Vector3(hero.model.global_basis.z.x, 0, hero.model.global_basis.z.z).normalized()
	for turn in [0.0, 0.7, -0.7, 1.6, -1.6, PI]:
		var p := hero.global_position + back.rotated(Vector3.UP, turn) * float(b.behind)
		var q := PhysicsRayQueryParameters3D.create(hero.global_position + Vector3.UP * 0.9, p + Vector3.UP * 0.9, Hero.LAYER_WORLD)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			var g := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.5, Hero.LAYER_WORLD))
			if g:
				global_position = g.position + Vector3.UP * 0.05
				break
	_yaw = atan2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z)
	_up_t = 0.0
	_reveal(false)
	_go(ROAR, _clip_len("appear"))
	_clip("appear", 0.02, 1.0, true)
	Sfx.play_at("melt", global_position, 2.0, 1.3)


# ------------------------------------------------------------------ the owl
func _owl(dt: float, near: Hero, d: float) -> void:
	_alt = move_toward(_alt, {WANDER: 0.0, ALERT: 2.0, CIRCLE: float(b.height), LUNGE: float(b.height), ATTACK: 0.35, RETREAT: float(b.height), ROAR: 2.4, RETURN: 2.6}.get(state, 0.0),
		dt * (7.0 if state == ATTACK else 3.2))
	match state:
		WANDER:
			_stop(dt)
			_clip("perch", 0.4)
			_sense(near, d)
		ALERT:
			_stop(dt)
			_clip("fly", 0.2)
			_face(hero.global_position, dt, 260)
			if _t > float(b.alert):
				_go(CIRCLE, _r(b.circle_time))
				_side = 1.0 if _rng.randf() < 0.5 else -1.0
		CIRCLE:
			if _lost():
				_go(RETURN)
				return
			var to := _flat(global_position - hero.global_position)
			var r: float = (float(b.circle_radius[0]) + float(b.circle_radius[1])) * 0.5
			var w := atan2(to.x, to.z) + _side * 0.7
			_glide(hero.global_position + Vector3(sin(w), 0, cos(w)) * r, float(info.run_speed) * 0.62, dt)
			if _blocked > 0.6:
				_side = -_side
				_blocked = 0.0
			if _t > _for:
				if _cast_t > float(b.screech.every) and to.length() < float(b.screech.radius) + 1.0:
					_cast_t = 0.0
					_go(ROAR, _clip_len("screech"))
					_clip("screech", 0.1, 1.0, true)
					cast(0, 0, global_position - Vector3.UP * _alt)
				elif _busy() < (int(Net.coop_data().pair.attackers) if paired else 1):
					_go(LUNGE)
					_voice("attack")
				else:
					_go(CIRCLE, 0.8)
		LUNGE:                                      # turns towards the prey: a warning
			_stop(dt)
			_clip("fly", 0.1, 1.6)
			_face(hero.global_position, dt, 420)
			if _t > 0.45:
				_dir = _flat(hero.global_position - global_position)
				_goal = hero.global_position
				_attack()
		ATTACK:
			var w: Array = info.clips.attack.hit_window
			if _t < float(w[0]) - 0.1 and hero:
				_goal = hero.global_position
			var left := _flat(_goal - global_position)
			var time := maxf(0.08, float(w[0]) - _t)
			if _t < float(w[0]):
				_vel = _vel.move_toward((left / time).limit_length(float(info.run_speed) * float(b.dive) * 1.5), dt * 60.0)
				_face(_goal, dt, 420)
			else:
				_slide(dt * 0.5)
			if not _hit_done and _t >= float(w[0]) - 0.08 and _t < float(w[1]) + 0.05 and hero and global_position.distance_to(hero.global_position + Vector3.UP * 0.5) < float(b.reach):
				_hit_done = true
				bites += 1
				if not hero.hurt(float(info.damage), global_position, self):
					Sfx.play_at("bite", global_position, -2.0)
				if state != ATTACK:
					return
			if _t > _for:                            # for a moment it stands on the ground
				_go(REST, float(b.down))
		REST:
			_stop(dt)
			_clip("idle", 0.2)
			if hero:
				_face(hero.global_position, dt, 420)
			if _t > float(b.down):
				_go(RETREAT, 1.4)
				_dir = _flat(global_position - hero.global_position).normalized() if hero else global_basis.z
		RETREAT:
			_glide(global_position + _dir * 5.0, float(info.run_speed) * 0.8, dt, hero)      # flaps away backwards, its breast to the hero
			if _t > _for:
				_go(CIRCLE, _r(b.circle_time))
				_side = -_side
		ROAR:
			_stop(dt)
			_face(hero.global_position, dt, 160)
			if _t > _for:
				_go(CIRCLE, _r(b.circle_time))
		STUN, STAGGER:
			_slide(dt)
			if _t > _for:
				open_t = 0.0
				_rolled = false
				_clip("idle", 0.3)
				_after_stagger()
		RETURN:
			_glide(home, float(info.run_speed) * 0.7, dt)
			if _flat(home - global_position).length() < 1.5 or _t > 20.0:
				hp = hp_max
				hero = null
				_pause()
		_:
			_go(CIRCLE, 1.0)


func _busy() -> int:
	var n := 0
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if o != self and o.kind == kind and o.hero == hero and o.state in [LUNGE, ATTACK]:
			n += 1
	return n


func _glide(to: Vector3, speed: float, dt: float, at: Node3D = null) -> void:
	var d := _flat(to - global_position)
	if d.length() < 0.2:
		_stop(dt)
		return
	if is_on_wall():
		_blocked += dt
		d = (d.normalized() + _flat(get_wall_normal()) * 1.4)
	_vel = _vel.move_toward(d.normalized() * speed, dt * 14.0)
	if at:
		_face(at.global_position, dt, 300)
	else:
		_yaw = rotate_toward(_yaw, atan2(_vel.x, _vel.z), deg_to_rad(300) * dt)
	_clip("fly", 0.2, clampf(_vel.length() / float(info.run_speed) + 0.35, 0.6, 1.5))


func _gravity(dt: float) -> void:
	if kind == "owl" and state not in [DEAD, STAGGER, STUN] and not peaceful():
		_look_down -= dt
		if _look_down <= 0.0:
			_look_down = 0.12
			var g := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, global_position + Vector3.DOWN * 14.0, Hero.LAYER_WORLD))
			if g:
				_floor_y = g.position.y
		_vy = clampf((_floor_y + _alt - global_position.y) * 6.0, -9.0, 6.0)
		velocity = (_vel + Vector3.UP * _vy) * pace
		move_and_slide()
		return
	if state == CHARGE and not _jump.is_empty() and _t >= float(_jump.t0) and _t < float(_jump.t1):
		velocity = (_vel + Vector3.UP * _vy) * pace
		move_and_slide()
		return
	super(dt)


func _on_clip(c: String) -> void:
	super(c)
	match c:
		"wake": Sfx.play_at("stone_wakes", global_position, 3.0)
		"rise": Sfx.play_at("splash", global_position, 3.0)
		"burrow": Sfx.play_at("dig", global_position, 2.0)
		"fade", "appear": Sfx.play_at("melt", global_position, 0.0)
