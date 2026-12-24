class_name Boss
extends Beast
## A boss, played from bosses.json: phases with some weak spots open, plates of crust, attacks that are drawn (strike.gd), helpers.
## Nothing here knows a certain boss: the clips, moments, reaches and phases are data. Small needs of one kind are keys there too:
## in_water (dives and comes up), covers (hides behind the MARK_cover_* of its arena).
##
## Wounds are counted, not health: a phase ends after `hits` precise hits. A precise shot is one, a cut of the sword less, the body takes
## a little, so nobody can get stuck without charges. `needs` says what breaks the plates at once; anything else needs patience.

const SAFE := 0.75                         ## the part of the `enter` clip in which nothing hurts
const CUT := {"slash_1": 0.34, "slash_2": 0.34, "slash_3": 0.45, "lunge": 0.55, "heavy": 0.7}

var awake := false
var phase := 0
var wounds := 0.0                          ## in this phase
var plates := {}                           ## place in info.shell -> strength left, 1 = whole
var hidden := false

var _atk := {}
var _atk_i := -1
var _last := -1
var _used := {}                            ## attacks of the phase that come once
var _again := false
var _safe := 0.0
var _reel_t := 0.0                         ## no second stagger so soon
var _open_ms := 0
var _facing := []                          ## [skeleton, bone, normal] of every weak spot
var _calls := 0
var _deep := 0.0
var _said := 0.0


func _ready() -> void:
	super()
	for s in info.weak_spots:
		var i := info.duplicate()
		var keep := info
		i["weak_spot"] = s
		info = i
		_weak_normal()
		info = keep
		_facing.append(_normals)
	_place_phase(0)
	look.weak_glow = 0.0
	_clip("idle", 0.0)


func set_mood(dawn: bool) -> void:
	super(dawn)
	look.weak_glow = 0.0


func ph() -> Dictionary:
	return info.phases[phase]


func need() -> float:
	return float(ph().hits) * (float(Net.coop_data().pair.boss) if Game.paired else 1.0) * Game.shared("boss")


## 1..0 over all phases, for the bar.
func left() -> float:
	var n: int = info.phases.size()
	return clampf((n - phase - wounds / need()) / n, 0.0, 1.0) if state != DEAD else 0.0


func fighting() -> bool:
	return awake and state != DEAD


func can_be_hit() -> bool:
	return super() and not hidden and b_name == "boss"


func reach() -> float:
	return float(info.size_m[0]) * 0.28


func above() -> float:
	return 1.5


func spec(group: int, i: int) -> Dictionary:
	if group < 0 or group >= info.phases.size() or i < 0 or i >= info.phases[group].attacks.size():
		return {}
	return info.phases[group].attacks[i]


# ------------------------------------------------------------------ weak spots
func spot_radius(i: int) -> float:
	return float(info.weak_spots[i].radius) + (0.06 if open_t > 0.0 else 0.0)


func spot_visible(i: int, from: Vector3) -> bool:
	if not plates.is_empty() or hidden or (look.weak_glow < 0.35 and open_t <= 0.0):
		return false
	var f: Array = _facing[i]
	if f.is_empty() or open_t > 0.0:
		return true
	var sk: Skeleton3D = f[0]
	var n := ((sk.global_transform * sk.get_bone_global_pose(f[1])).basis.orthonormalized() * (f[2] as Vector3)).normalized()
	return n.dot((from - look.sockets[i].global_position).normalized()) > -0.3


func weak_visible(from: Vector3) -> bool:
	return look.open_spots.any(func(i): return spot_visible(i, from))


func _weak_window(dt: float) -> void:
	var open: bool = open_t > 0.0 or (ph().open == "always" and _safe <= 0.0 and awake)
	var c := look.player.current_animation
	if not open and awake and c != "" and info.clips.has(c) and info.clips[c].has("weak_open"):
		var at := look.player.current_animation_position
		var w: Array = info.clips[c].weak_open
		open = at > float(w[0]) - 0.1 and at < float(w[1]) + 0.2
	open = open and plates.is_empty() and not hidden
	if open:
		_open_ms = Time.get_ticks_msec()
	look.weak_glow = move_toward(look.weak_glow, 1.0 if open else 0.0, dt * 7.0)


# ------------------------------------------------------------------ wounds
func hit(ammo: Dictionary, weak: bool, from: Vector3, spot := 0) -> void:
	if state == DEAD or hidden:
		return
	look.hit_flash()
	var how := str(Game.loot.ammo.find_key(ammo)).trim_prefix("ammo_")
	if remote:
		asked.emit(self, {"k": "shot", "weak": weak, "ammo": "ammo_" + how, "s": spot})
		return
	if not _heard(from):
		return
	if not plates.is_empty():
		_chip(how, 0.5)                            # without the right charge two shots for a plate
		return
	var w := float(ammo.damage_body) * Game.effect("body_damage", 1.0) * 0.35
	if weak and _is_open(spot):
		w = 1.0 if ph().needs != "light" or how == "moon" else 0.5
	_wound(w, weak)


func damage(amount: float, from: Vector3) -> void:
	if state == DEAD or hidden:
		return
	look.hit_flash()
	if remote:
		asked.emit(self, {"k": "blast"})
		return
	if not _heard(from):
		return
	if not plates.is_empty():
		_chip("burst", 1.0)
	else:
		_wound(amount * 0.3, false)


func slash(h: Dictionary, from: Vector3) -> String:
	if state == DEAD or hidden or peaceful():
		return ""
	look.hit_flash(0.16, 0.5 if h.weak else 0.22)
	if remote:
		_hang(h.stop)
		asked.emit(self, {"k": "cut", "act": h.act, "weak": h.weak, "glow": h.get("glow", false), "s": h.get("spot", 0), "yaw": roundi(rad_to_deg(atan2(h.dir.x, h.dir.z)))})
		return "weak" if h.weak else ("shell" if not plates.is_empty() else "body")
	if not _heard(from):
		return ""
	_hang(h.stop * 0.6)
	if not plates.is_empty():
		_chip("lunge" if h.act == "lunge" else ("heavy" if h.heavy else ("glow" if h.get("glow", false) else "cut")), 0.5 if h.strong else 0.2)
		return "shell"
	var w := float(h.damage) * 0.15
	if h.weak and _is_open(int(h.get("spot", 0))):
		w = float(CUT[h.act]) * (1.3 if h.get("glow", false) else 1.0)
		if ph().needs == "light" and not h.get("glow", false):
			w *= 0.6
	_wound(w, h.weak)
	return "weak" if h.weak else "body"


## The partner may have hit it at the last moment of the window: half a second of grace.
func _is_open(spot: int) -> bool:
	return spot in look.open_spots and plates.is_empty() and (open_t > 0.0 or look.weak_glow > 0.3 or Time.get_ticks_msec() - _open_ms < 600)


## A blow wakes it. Nothing hurts while it changes, or from outside its place.
func _heard(from: Vector3) -> bool:
	if not awake:
		var h := Hero.nearest(get_tree(), from)
		if h and _inside(h):
			_wake(h)
		return false
	return _safe <= 0.0 and _flat(from - home).length() < _far() + 6.0


func _chip(how: String, else_by: float) -> void:
	if _safe > 0.0:
		return
	var i: int = plates.keys()[0]
	plates[i] -= 1.0 if World.opens(ph().needs, how) else else_by
	Sfx.play_at("crust", look.weak_position(), -4.0, 0.8)
	if plates[i] > 0.05:
		return
	plates.erase(i)
	look.break_armor(i)
	Sfx.play_at("crust", look.weak_position(), 3.0)
	if plates.is_empty():
		_reel_t = 0.0
		_stagger(float(Net.coop_data().armor.open) + 0.5)


func _wound(w: float, weak: bool) -> void:
	if _safe > 0.0:
		return
	wounds += w
	hp = left() * hp_max
	if weak:
		_voice("hurt")
	if wounds >= need() - 0.001:
		if phase + 1 >= info.phases.size():
			die(weak)
		else:
			_begin_phase(phase + 1)
		return
	if weak and state not in [ATTACK, ROAR]:
		_stagger(0.7)


## It reels, open for everybody, but not again and again.
func _stagger(seconds: float) -> void:
	if _reel_t > 0.0 or _safe > 0.0:
		return
	_reel_t = seconds + 4.0
	open_t = seconds
	_again = false
	_surface()
	_clip("stagger" if seconds > 1.0 else "hurt", 0.08, 1.0, true)
	_go(STAGGER, seconds)


func parried(_from: Vector3) -> void:
	if state == DEAD or peaceful():
		return
	if remote:
		asked.emit(self, {"k": "parry"})
		return
	_voice("hurt")
	_reel_t = 0.0
	_stagger(1.9)


func shoved(dir: Vector3) -> void:
	if remote:
		asked.emit(self, {"k": "shove", "yaw": roundi(rad_to_deg(atan2(dir.x, dir.z)))})
	elif state in [CHASE, REST]:
		_vel = dir * 2.0


func knocked(_dir2: Vector3) -> void:
	pass


func set_armor(_v: bool) -> void:
	armor = false


func ignite(_seconds: float) -> void:
	pass


func hear(at: Vector3, _radius: float) -> void:
	if remote or awake or peaceful():
		return
	var h := Hero.nearest(get_tree(), at)
	if h and _inside(h) and _flat(h.global_position - global_position).length() < _far():
		_wake(h)


# ------------------------------------------------------------------ phases
func _far() -> float:
	return float(zone.radius) + float(info.get("arena_m", 16.0))


func _inside(h: Hero) -> bool:
	return _flat(h.global_position - home).length() < float(zone.radius) + float(info.get("wake_m", 6.0))


func _wake(h: Hero) -> void:
	awake = true
	hero = h
	Sfx.play_at("boss_wakes", global_position, 4.0)
	_begin_phase(phase)


## The look of a phase without a word: which spots glow and which plates it wears.
func _place_phase(n: int) -> void:
	phase = n
	look.set_phase(n)
	plates.clear()
	look.break_armor(-1, true)
	if not ph().shell.is_empty():
		look.armor(ph().shell)
		for i in ph().shell:
			plates[int(i)] = 1.0
	look.weak_glow = 0.0


func _begin_phase(n: int) -> void:
	_place_phase(n)
	wounds = 0.0
	_used.clear()
	_last = -1
	_again = false
	open_t = 0.0
	hp = left() * hp_max
	var c: String = ph().get("enter", "roar" if info.clips.has("roar") else "rise")
	if not info.clips.has(c):
		c = "idle"
	_go(ROAR, minf(_clip_len(c), 3.4))
	_safe = _for * SAFE
	_clip(c, 0.12, 1.0, true)
	_voice("roar")
	Sfx.play_at("boss_roar", global_position, 5.0, float(info.get("voice", 1.0)))
	Game.shake = maxf(Game.shake, 0.6)


# ------------------------------------------------------------------ what it does
func _process(dt: float) -> void:
	_safe = maxf(0.0, _safe - dt)
	_reel_t = maxf(0.0, _reel_t - dt)
	super(dt)
	if state != DEAD and not remote:
		_show(dt)


func _think(dt: float, near: Hero, _d: float) -> void:
	match state:
		WANDER:
			_stop(dt)
			if near and not peaceful() and b_name == "boss" and _inside(near) and not near.frozen:
				_wake(near)
		ROAR:
			_stop(dt)
			if hero:
				_face(hero.global_position, dt, 90)
			if _t > _for:
				if ph().get("enter") == "dive" or ph().get("enter") == "vanish":
					_come_up()
				_go(CHASE)
		CHASE:
			_approach(dt)
		ATTACK:
			_strike(dt)
		REST:
			if hero and _hero_dist() > 7.0 and not info.get("covers", false):
				_run(hero.global_position, _speed() * 0.8, dt)
			else:
				_stop(dt)
				_clip("idle", 0.3)
				if hero:
					_face(hero.global_position, dt, 80)
			if _t > _for:
				_go(CHASE)
		STUN, STAGGER:
			_slide(dt)
			if _t > _for:
				open_t = 0.0
				_go(REST, 0.35)
		LUNGE:                                       # runs to its next stone
			_run(_goal, float(info.run_speed), dt)
			if _flat(_goal - global_position).length() < 0.7 or _t > 5.0 or _blocked > 1.2:
				_go(REST, 0.2)
		RETURN:
			_run(home, float(info.run_speed), dt)
			if _flat(home - global_position).length() < 1.5 or _t > 12.0:
				_sleep_again()
		_:
			_go(CHASE)


func _speed() -> float:
	return float(info.run_speed if ph().speed == "run" else info.walk_speed) * (1.35 if ph().speed != "run" else 1.0)


## Everybody has fallen or fled: it waits at its place, the phase begins anew.
func _sleep_again() -> void:
	awake = false
	hero = null
	wounds = 0.0
	hp = left() * hp_max
	_surface()
	_place_phase(phase)
	_go(WANDER)
	_clip("idle", 0.3)


## Alone she is always the prey; of two heroes now one, now the other.
func _choose_prey() -> void:
	var list := []
	for h: Hero in get_tree().get_nodes_in_group("heroes"):
		if h.alive and not h.away and _flat(h.global_position - home).length() < _far() + 5.0:
			list.append(h)
	if list.is_empty():
		hero = null
		return
	list.sort_custom(func(x, y): return x.global_position.distance_squared_to(global_position) < y.global_position.distance_squared_to(global_position))
	hero = list[0] if list.size() == 1 or _rng.randf() < 0.6 else list[1]


func _approach(dt: float) -> void:
	if _atk_i < 0 or _t < 0.02:
		_choose_prey()
		if hero == null:
			_go(RETURN)
			return
		_atk_i = _pick()
		_atk = spec(phase, _atk_i)
		_t = maxf(_t, 0.021)
	if hero == null or not hero.alive:
		_atk_i = -1
		_go(CHASE)
		return
	var d := _hero_dist()
	var close := float(_atk.reach_m) * (0.8 if _atk.kind in ["melee", "grab"] else 1.0) if _atk.kind in ["melee", "grab", "ring"] and not _atk.get("under_hero", false) else 99.0
	if _atk.kind == "ring":
		close = float(_atk.ring_m) * 0.6
	if _atk.kind == "beam" or _atk.kind == "bolt" or _atk.kind == "rain":
		close = float(_atk.reach_m)
	if d <= close:
		_start_attack()
	elif _t > 5.0:                                  # cannot get there: something that reaches farther
		_atk_i = -1
		_t = 0.0
		_last = -1
		for i in ph().attacks.size():
			if ph().attacks[i].kind in ["wall", "bolt", "beam", "rain"] or ph().attacks[i].get("under_hero", false):
				_atk_i = i
				_atk = spec(phase, i)
				_start_attack()
				return
		_atk_i = _pick()                             # nothing reaches so far: it strikes where it stands and opens itself, or the fight would never end
		_atk = spec(phase, _atk_i)
		_start_attack()
	else:
		_run(hero.global_position, _speed(), dt)


func _pick() -> int:
	var best := 0
	var score := -1.0
	for i in ph().attacks.size():
		var x: Dictionary = ph().attacks[i]
		if _used.has(i) or (x.kind == "summon" and not _may_call(x)):
			continue
		var s := _rng.randf() + (-0.7 if i == _last else 0.0)
		if x.get("once", false):
			s += 0.6
		var d := _hero_dist()
		if x.kind in ["melee", "grab"]:
			s += 0.45 if d < float(x.reach_m) + 1.0 else -0.3
		elif x.kind == "none" and (_last < 0 or ph().attacks[_last].kind == "none"):
			s -= 0.9
		elif x.kind == "none":                        # after a shot it must load
			s += 0.55
		if s > score:
			score = s
			best = i
	return best


func _start_attack() -> void:
	_last = _atk_i
	if _atk.get("once", false):
		_used[_atk_i] = true
	_go(ATTACK)
	_vel = Vector3.ZERO
	_for = _clip_len(_atk.clip)
	_face(hero.global_position, 0.1, 400)
	var kind_: String = _atk.kind
	if _atk.get("under_hero", false):              # goes under, comes up where he stands
		_for = float(_atk.sign_s) + _clip_len(_atk.clip) - float(_atk.windup) + 0.9
		_clip("dive" if info.clips.has("dive") else "idle", 0.1, 1.5, true)
		Sfx.play_at("splash", global_position, 2.0)
		return
	_clip(_atk.clip, 0.1, 1.0, true)
	match kind_:
		"none", "dodge":
			pass
		"blink":
			Sfx.play_at("melt", global_position, 2.0)
		"summon":
			_voice("roar")
		"beam":
			if _atk.has("sweep"):
				_for = float(_atk.windup) + 1.9
			else:
				_for = float(_atk.windup) + 0.9
			cast(phase, _atk_i, hero.global_position)
		_:
			_voice("attack")
			cast(phase, _atk_i, hero.global_position)


func _strike(dt: float) -> void:
	_stop(dt)
	var wind := float(_atk.get("windup", 0.0))
	if hero == null:
		_go(CHASE)
		_atk_i = -1
		return
	if _atk.get("under_hero", false):
		if not _hit_done and _t > 0.9:
			_hit_done = true
			hidden = true
			_goal = _spot_near(hero.global_position)
			cast(phase, _atk_i, _goal)
		if hidden and _t > 0.9 + float(_atk.sign_s) - wind:
			global_position = _goal
			_yaw = atan2(hero.global_position.x - _goal.x, hero.global_position.z - _goal.z)
			hidden = false
			_clip(_atk.clip, 0.02, 1.0, true)
			Sfx.play_at("splash", global_position, 5.0)
	elif _atk.kind == "beam" and not _atk.has("sweep"):
		_face(hero.global_position, dt, 240)
		if not _hit_done and _t >= wind:
			_hit_done = true
			_clip(_atk.get("then", "shoot"), 0.03, 1.0, true)
	elif _atk.kind == "dodge":
		var side := _flat(hero.global_position - global_position).normalized().cross(Vector3.UP) * (1.0 if _last % 2 else -1.0)
		if _t < 0.8:
			_vel = side * 4.4
	elif _atk.kind == "blink":
		if not _hit_done and _t > wind + 0.1:
			_hit_done = true
			hidden = true
		if hidden and _t > wind + 0.9:
			global_position = _cover_far()
			_yaw = atan2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z)
			hidden = false
			_for = _t + 0.5
			_clip("idle", 0.05)
			Sfx.play_at("melt", global_position, 3.0, 1.3)
	elif _atk.kind == "summon" and not _hit_done and _t > wind:
		_hit_done = true
		_call(_atk.who, int(_atk.count))
	elif _t < wind * 0.55 and _atk.kind != "none":
		_face(hero.global_position, dt, 60)
	if _t < _for:
		return
	hidden = false
	if _atk.get("twice", false) and not _again and _hero_dist() < float(_atk.reach_m) + 1.5:
		_again = true
		_start_attack()
		return
	_again = false
	_atk_i = -1
	if info.get("covers", false) and _atk.kind in ["none", "beam", "rain"] and _rng.randf() < 0.75:
		_goal = _cover_far(16.0)
		_go(LUNGE)
	else:
		_go(REST, _r(ph().pause))


# ------------------------------------------------------------------ water, stones, helpers
func _surface() -> void:
	hidden = false


func _come_up() -> void:
	if hero:
		global_position = _spot_near(hero.global_position + Vector3(4, 0, 4)) if ph().get("enter") == "dive" else _cover_far()
	hidden = false


## A place on the ground of its arena near a point: the mire stays in deep water.
func _spot_near(p: Vector3) -> Vector3:
	var d := _flat(p - home)
	p = home + d.limit_length(float(zone.radius) + 2.0)
	var space := get_world_3d().direct_space_state
	var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 6.0, Hero.LAYER_WORLD))
	return g.position if g else Vector3(p.x, home.y, p.z)


## A standing stone of the arena, not too near to the hero; the boss stands beside it, half behind.
func _cover_far(most := 99.0) -> Vector3:
	var list := []
	for m: Node3D in get_tree().get_nodes_in_group("covers"):
		var d := m.global_position.distance_to(hero.global_position) if hero else 10.0
		if d > 7.0 and m.global_position.distance_to(global_position) < most and m.global_position.distance_to(global_position) > 2.0:
			list.append(m.global_position)
	if list.is_empty():
		return _spot_near(home)
	return list[_rng.randi() % list.size()]


func _may_call(x: Dictionary) -> bool:
	var n := 0
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if o != self and o.zone.has("nid"):
			n += 1
	return n + int(x.count) <= 3


func _call(who: String, n: int) -> void:
	var world := get_tree().get_first_node_in_group("world")
	for i in n + int(Game.paired):
		var w := TAU * (i + _rng.randf() * 0.5) / n
		var p := _spot_near(global_position + Vector3(sin(w), 0, cos(w)) * 5.0)
		world.call_helper(self, who, p, _calls % 10)
		_calls += 1


## The helpers leave with it.
func die(weak: bool) -> void:
	if state == DEAD and not remote:
		return
	hidden = false
	plates.clear()
	look.break_armor(-1, state == DEAD)
	awake = false
	model.visible = true
	Sfx.play_at("boss_dies", global_position, 5.0, float(info.get("voice", 1.0)))
	if not remote:
		for o: Beast in get_tree().get_nodes_in_group("beasts"):
			if o != self and o.zone.has("nid") and not o.remote:
				o.die.call_deferred(false)
	super(weak)
	if info.get("fades", false):
		look.vanish(1.0, float(info.clips.death.length) - 0.4)


# ------------------------------------------------------------------ two players
func _more() -> int:
	var m := 0
	for i in plates:
		m |= 1 << int(i)
	return phase | m << 2 | int(awake) << 6 | int(hidden) << 7


func _show_more(v: int, dt: float) -> void:
	if (v & 3) != phase and (v & 3) < info.phases.size():
		phase = v & 3
		look.set_phase(phase)
	awake = bool(v & 64)
	hidden = bool(v & 128)
	for i in 4:
		var on := bool((v >> 2) & (1 << i))
		if on and not plates.has(i) and i < info.get("shell", []).size():
			plates[i] = 1.0
			look.armor([i])
		elif not on and plates.has(i):
			plates.erase(i)
			look.break_armor(i)
			Sfx.play_at("crust", look.weak_position(), 3.0)
	_show(dt)


func _show(dt: float) -> void:
	if info.get("fades", false) or info.get("covers", false):
		if info.get("fades", false):
			look.fade = move_toward(look.fade, 1.0 if hidden else 0.0, dt * 2.6)
		else:
			model.visible = not hidden and not _asleep
		return
	_deep = move_toward(_deep, 1.0 if hidden else 0.0, dt * (4.0 if hidden else 9.0))
	model.position.y = -float(info.size_m[1]) * _deep
	model.visible = _deep < 0.98 and not _asleep


func _after_stagger() -> void:
	if hero == null:
		_choose_prey()
	awake = true
	_atk_i = -1
	_go(REST, 0.5)


func set_remote(v: bool) -> void:
	super(v)
	if not v and state != DEAD:                    # the partner has left: it goes on from the wounds that were seen
		var n: int = info.phases.size()
		wounds = clampf((n - phase - hp / hp_max * n) * need(), 0.0, need() - 0.1)
		hidden = false
		if not awake:
			_go(WANDER)


func _pause() -> void:
	if info.is_empty() or not is_inside_tree() or not awake:
		_go(WANDER)
		if look:
			_clip("idle", 0.3)
	else:
		_go(CHASE)


func _provoke(_from: Vector3) -> void:
	pass


func _on_clip(c: String) -> void:
	match c:
		"roar", "wail", "stagger":
			Sfx.play_at("boss_roar", global_position, 4.0, float(info.get("voice", 1.0)))
			Game.shake = maxf(Game.shake, 0.4)
		"hurt":
			_voice("hurt")
