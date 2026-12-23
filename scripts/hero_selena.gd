class_name HeroSelena
extends Hero
## Selena: the rifle with its slow aim and the aim assist, three kinds of charges and the shove.

signal lit_sword(leo: HeroLeo)              ## a moon charge met the raised sword of the partner
signal fired(from: Vector3, to: Vector3, ammo: String, hit: Dictionary)

const AIM_WALK := 1.7
const SLOW := 0.35
const SHOT_COOLDOWN := 0.75
const SHOVE_COOLDOWN := 3.5
const SHOVE_RANGE := 3.4
const RANGE := 90.0

var shove_t := 0.0
var shot_t := 0.0
var rifle: Node3D
var muzzle: Node3D


func _init() -> void:
	who = "selena"
	_weapon_node = "WEAPON_rifle"
	_suffix = "_rifle"


func _made() -> void:
	rifle = weapon
	muzzle = model.find_child("MARK_muzzle", true, false)


func _timers(dt: float) -> void:
	shove_t = maxf(0.0, shove_t - dt)
	shot_t = maxf(0.0, shot_t - dt)


func _wants_aim() -> bool:
	return armed and input.aim and _hold <= 0.0


func _find_target() -> Beast:
	return _beast_under_crosshair() if aiming else null


func energy() -> float:
	return 1.0 - shove_t / SHOVE_COOLDOWN


func time_wanted() -> float:
	return Game.effect("aim_time_scale", SLOW) if aiming else 1.0


# ------------------------------------------------------------------ look and aim assist
func _look_by(l: Vector2, dt: float) -> Vector2:
	if aiming:
		l *= 0.62
		if input.device != "mouse" and Game.settings.assist:
			l = _assist(l, dt)
	return l


## Gamepad and touch: slower near a weak spot, and a light pull towards it. A mouse gets none.
func _assist(l: Vector2, dt: float) -> Vector2:
	var best := 0.13                         # about 7.5 degrees
	var to := Vector2.ZERO
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit() or not b.weak_visible(camera.global_position):
			continue
		var d := b.look.weak_position() - camera.global_position
		if d.length() > 45.0:
			continue
		var v := camera.global_basis.inverse() * d.normalized()
		if v.z > -0.5:
			continue
		var a := Vector2(v.x, v.y) / -v.z
		if a.length() < best:
			best = a.length()
			to = a
	if to == Vector2.ZERO:
		return l
	var near := 1.0 - best / 0.13
	l *= lerpf(1.0, 0.42, near)
	return l + to.normalized() * minf(best, (0.25 + 0.55 * near) * dt)


# ------------------------------------------------------------------ verbs
func _actions(_dt: float) -> void:
	if input.take("fire"):
		if aiming:
			fire()
		elif armed:
			Game.toast.emit(Tx.t("aim_first"), UiKit.DIM)
	if input.take("shove"):
		shove()
	for i in Game.AMMO.size():
		if input.take("ammo_%d" % (i + 1)) and Game.ammo_known(Game.AMMO[i]):
			Game.s.ammo = Game.AMMO[i]
			Game.changed.emit()
			Sfx.play("toggle", -8.0)
	if input.take("ammo_next"):
		Game.next_ammo(1)
		Sfx.play("toggle", -8.0)
	if input.take("ammo_prev"):
		Game.next_ammo(-1)
		Sfx.play("toggle", -8.0)


func _shot_ray() -> Array:
	var dir := -camera.global_basis.z
	# nothing between the camera and her shoulder counts
	var skip := maxf(0.0, (global_position + Vector3.UP * eye - camera.global_position).dot(dir))
	return [camera.global_position + dir * skip, dir]


func fire() -> void:
	if shot_t > 0.0:
		return
	var a: String = Game.s.ammo
	if Game.count(a) <= 0:
		Sfx.play("dry", -4.0)
		Game.toast.emit(Tx.t("no_charges"), UiKit.BAD)
		shot_t = 0.35
		return
	Game.take(a, 1)
	Game.s.shots = int(Game.s.shots) + 1
	shot_t = SHOT_COOLDOWN
	var ray := _shot_ray()
	var hit := trace(ray[0], ray[1])
	_show_shot()
	_kick = 0.075
	shake(0.25)
	_tell("fire", {"to": hit.point, "ammo": a, "weak": hit.weak, "world": hit.world or hit.beast != null})
	if hit.sword and a == "ammo_moon":
		lit_sword.emit(hit.sword)
	fired.emit(muzzle.global_position, hit.point, a, hit)


func _show_shot() -> void:
	_play("shoot", 0.04, 1.0, true)
	_hold_clip = "shoot"


## The first thing on the ray: {point, normal, beast or null, weak}. The weak spot is a sphere around its socket.
func trace(from: Vector3, dir: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, LAYER_WORLD, [get_rid()])
	var w := space.intersect_ray(q)
	var far: float = from.distance_to(w.position) if w else RANGE
	var out := {"point": from + dir * far, "normal": w.normal if w else -dir, "beast": null, "weak": false, "world": not w.is_empty(), "sword": null, "spot": 0}
	var help := 1.0
	if input and input.device != "mouse" and Game.settings.assist:
		help = 1.5
	if Game.loot.ammo[Game.s.ammo].has("pierce") and w:            # through trunks, stones and walls, as far as it carries
		far = minf(RANGE, far + float(Game.loot.ammo[Game.s.ammo].pierce))
	var best := far + 0.25
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		for i in b.look.open_spots:
			var p := b.look.sockets[i].global_position
			var t := (p - from).dot(dir)
			if t < 0.2 or t > best:
				continue
			if (from + dir * t).distance_to(p) < b.spot_radius(i) * help and b.spot_visible(i, from):
				best = t
				out.beast = b
				out.weak = true
				out.spot = i
				out.point = from + dir * t
				out.normal = -dir
	for h: Hero in get_tree().get_nodes_in_group("heroes"):      # the raised sword of the partner drinks the charge
		if h != self and h is HeroLeo and h.blocking() and not h.away and Game.s.ammo == "ammo_moon":
			var p: Vector3 = h.sword_spot()
			var t := (p - from).dot(dir)
			if t > 0.8 and t < best and (from + dir * t).distance_to(p) < float(Net.coop_data().glow.radius) * help:
				out.merge({"beast": null, "weak": false, "world": true, "sword": h, "point": p, "normal": -dir}, true)
				return out
	q = PhysicsRayQueryParameters3D.create(from, from + dir * far, LAYER_BEAST)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var h := space.intersect_ray(q)
	if h:
		var b: Beast = h.collider.get_meta("beast")
		var t: float = from.distance_to(h.position)
		if b.can_be_hit() and (out.beast == null or (b != out.beast and t < best)):
			out.beast = b
			out.weak = false
			out.point = h.position
			out.normal = h.normal
	return out


## The beast she aims at, not only at its weak spot: with two players it alone slows down.
func focus() -> Beast:
	if not aiming or not alive:
		return null
	if target:
		return target
	var best: Beast = null
	var near := deg_to_rad(float(Net.coop_data().focus.angle))
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		var d := b.look.weak_position() - camera.global_position
		if d.length() > 50.0:
			continue
		var a := (-camera.global_basis.z).angle_to(d)
		if a < near:
			near = a
			best = b
	return best


func _beast_under_crosshair() -> Beast:
	var r := _shot_ray()
	var h := trace(r[0], r[1])
	return h.beast if h.weak else null


func shove() -> void:
	if shove_t > 0.0 or _hold > 0.0:
		return
	shove_t = SHOVE_COOLDOWN
	shake(0.3)
	var f := forward()
	_show_shove(f)
	_tell("shove", {"dir": f})
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		var d := b.global_position - global_position
		if absf(d.y) < 2.0 and Vector2(d.x, d.z).length() < SHOVE_RANGE + b.reach():
			d.y = 0.0
			if d.length() < 1.0 or d.normalized().dot(f) > 0.15:
				b.shoved(d.normalized() if d.length() > 0.05 else f)


func _show_shove(f: Vector3) -> void:
	Sfx.play_at("shove", global_position, 0.0)
	ShotFx.wave(get_parent(), global_position + Vector3.UP * 1.0 + f * 0.6, f, SHOVE_RANGE)
	model.rotation.y = atan2(f.x, f.z)
	_play("shoot" if armed else "hurt", 0.05, 1.2, true)
	_hold_clip = "shove"


func perform(action: String, data := {}) -> void:
	match action:
		"fire":                                # only the look of a shot: the owner has already counted the hit
			_show_shot()
			fired.emit(muzzle.global_position, data.to, data.ammo, {"point": data.to, "beast": null, "weak": data.weak, "world": data.world})
		"shove":
			_show_shove(data.dir)
		_:
			super(action, data)


# ------------------------------------------------------------------ movement and clips
func _top(m: Vector2) -> float:
	return AIM_WALK if aiming else super(m)


func _turn(want: Vector3) -> Array:
	if aiming or shot_t > SHOT_COOLDOWN - 0.2:
		return [forward(), 22.0 if aiming else 12.0]
	return super(want)


func _own_clip(k: float, moving: bool) -> bool:
	if player.current_animation == "shoot" and _hold_clip in ["shoot", "shove"] and not moving:
		player.speed_scale = k * 1.1
		return true
	return false


func _stance(k: float, moving: bool) -> bool:
	if not aiming:
		return false
	var going_back: bool = _net.get("back", false) if puppet else input.move.y < -0.2
	var back := -1.0 if moving and going_back else 1.0
	_play("aim_walk" if moving else "aim", 0.14, k * (_speed / 1.15 * back if moving else 1.0))
	return true
