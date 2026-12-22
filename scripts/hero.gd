class_name Hero
extends CharacterBody3D
## The body of a hero: movement, camera, aiming, shooting, the shove, health and death. It is driven by `input` (HeroInput) only.
## Heroes are in the group "heroes"; beasts pick the nearest living one. Everything runs on real time, so the slow motion of the
## aim (Engine.time_scale) slows the world but not her and her camera.

signal died(hero: Hero)
signal fired(from: Vector3, to: Vector3, ammo: String, hit: Dictionary)
signal hurt_by(amount: float)

const WALK := 1.5
const RUN := 4.2
const SPRINT := 6.0
const AIM_WALK := 1.7
const JUMP := 5.2
const GRAVITY := 14.0
const SLOW := 0.35
const SHOT_COOLDOWN := 0.75
const SHOVE_COOLDOWN := 3.5
const SHOVE_RANGE := 3.4
const RANGE := 90.0
const LAYER_WORLD := 1
const LAYER_BEAST := 8
const CLIPS_CAST := [2.05, 3.9]            ## the part of `cast` where the hands work
const CLIPS_JOY := [0.8, 3.9]
const EYE := 1.55

var input: HeroInput
var health := 100.0
var max_health := 100.0
var alive := true
var frozen := false                        ## menus, doors, waking up: no input, the camera stays
var armed := false: set = set_armed        ## rifle in the hands (outside) or on her back (castle)
var aiming := false
var aim_blend := 0.0
var cam_yaw := 0.0
var cam_pitch := -0.12
var shove_t := 0.0
var shot_t := 0.0
var combat_t := 99.0                       ## seconds since the last bite or shot at a beast
var invulnerable := 0.0
var in_moonlight := false
var target: Beast                          ## the beast under the crosshair or picked by the assist
var camera: Camera3D
var model: Node3D
var player: AnimationPlayer
var rifle: Node3D
var muzzle: Node3D

var _hand: Node3D
var _back: Node3D
var _bend: AimBend
var _hold := 0.0                           ## a full-body clip plays until then
var _hold_clip := ""
var _air := 0.0
var _vy := 0.0
var _push := Vector3.ZERO
var _kick := 0.0
var _speed := 0.0
var _step := 0.0
var _dist := 3.4
var _pull := 1.0
var _fall_from := 0.0


## Bends the spine with the pitch of the camera while she aims.
class AimBend extends SkeletonModifier3D:
	var hero: Hero
	var angle := 0.0
	func _process_modification_with_delta(_d: float) -> void:
		if absf(angle) < 0.002:
			return
		var sk := get_skeleton()
		var axis := (sk.global_basis.orthonormalized().inverse() * hero.model.global_basis.x).normalized()
		for b in ["Waist", "Spine01", "Spine02"]:
			var i := sk.find_bone(b)
			if i < 0:
				continue
			var g := sk.get_bone_global_pose(i)
			g.basis = Basis(axis, -angle / 3.0) * g.basis
			sk.set_bone_global_pose(i, g)


static func nearest(tree: SceneTree, to: Vector3) -> Hero:
	var best: Hero = null
	for h: Hero in tree.get_nodes_in_group("heroes"):
		if h.alive and (best == null or h.global_position.distance_squared_to(to) < best.global_position.distance_squared_to(to)):
			best = h
	return best


func _ready() -> void:
	add_to_group("heroes")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	collision_layer = 2
	collision_mask = LAYER_WORLD
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.35
	safe_margin = 0.02
	var info: Dictionary = CreatureVisuals.data("selena")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = info.capsule.radius
	cap.height = info.capsule.height
	cs.shape = cap
	cs.position.y = cap.height / 2.0
	add_child(cs)
	model = (load("res://assets/characters/selena.gltf") as PackedScene).instantiate()
	add_child(model)
	player = model.find_child("AnimationPlayer", true, false)
	CreatureVisuals.set_loops(player, info.clips)
	player.playback_default_blend_time = 0.18
	rifle = model.find_child("WEAPON_rifle", true, false)
	muzzle = model.find_child("MARK_muzzle", true, false)
	_hand = model.find_child("SOCKET_hand", true, false)
	_back = model.find_child("SOCKET_back", true, false)
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_bend = AimBend.new()
	_bend.hero = self
	sk.add_child(_bend)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.extra_cull_margin = 1.0
	camera = Camera3D.new()
	camera.top_level = true
	camera.fov = 68.0
	camera.near = 0.06
	camera.far = 260.0
	add_child(camera)
	set_armed(armed)
	_play("idle")


func set_armed(v: bool) -> void:
	armed = v
	if rifle:
		var to := _hand if v else _back
		if rifle.get_parent() != to:
			rifle.reparent(to, false)
			rifle.transform = Transform3D.IDENTITY


## Puts her somewhere, looking along yaw (degrees, front = +Z at 0), with the camera behind.
func teleport(p: Vector3, yaw_deg: float) -> void:
	global_position = p
	velocity = Vector3.ZERO
	_vy = 0.0
	_push = Vector3.ZERO
	_speed = 0.0
	model.rotation.y = deg_to_rad(yaw_deg)
	cam_yaw = deg_to_rad(yaw_deg) + PI
	cam_pitch = -0.12
	aiming = false
	aim_blend = 0.0
	_fall_from = p.y
	_dist = 3.4
	_pull = 1.0
	reset_physics_interpolation()
	_camera(0.0)


func forward() -> Vector3:
	return -Basis(Vector3.UP, cam_yaw).z


func _process(dt: float) -> void:
	var rdt := dt / maxf(Engine.time_scale, 0.01)
	if dt == 0.0:
		return
	rdt = minf(rdt, 0.1)
	input.poll(rdt)
	shove_t = maxf(0.0, shove_t - rdt)
	shot_t = maxf(0.0, shot_t - rdt)
	invulnerable = maxf(0.0, invulnerable - rdt)
	combat_t += rdt
	_hold = maxf(0.0, _hold - rdt)
	_kick = move_toward(_kick, 0.0, rdt * 0.35)
	if alive and combat_t > 6.0 and health < max_health:
		health = minf(max_health, health + 7.0 * rdt)
	var free := alive and not frozen
	aiming = free and armed and input.aim and _hold <= 0.0
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, rdt * 5.5)
	if free:
		_look(rdt)
		_actions()
	else:
		input.look = Vector2.ZERO
	_move(rdt, free)
	_animate(rdt)
	_camera(rdt)
	target = _beast_under_crosshair() if aiming else null


# ------------------------------------------------------------------ look and aim assist
func _look(dt: float) -> void:
	var l := input.look
	input.look = Vector2.ZERO
	if aiming:
		l *= 0.62
		if input.device != "mouse" and Game.settings.assist:
			l = _assist(l, dt)
	cam_yaw = wrapf(cam_yaw - l.x, -PI, PI)
	cam_pitch = clampf(cam_pitch + l.y, -1.15, 1.0)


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
func _actions() -> void:
	if input.take("fire"):
		if aiming:
			fire()
		elif armed:
			Game.toast.emit(Tx.t("aim_first"), UiKit.DIM)
	if input.take("shove"):
		shove()
	for i in 3:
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
	var skip := maxf(0.0, (global_position + Vector3.UP * EYE - camera.global_position).dot(dir))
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
	_play("shoot", 0.04, 1.0, true)
	_hold_clip = "shoot"
	_kick = 0.075
	Game.shake = maxf(Game.shake, 0.25)
	fired.emit(muzzle.global_position, hit.point, a, hit)


## The first thing on the ray: {point, normal, beast or null, weak}. The weak spot is a sphere around its socket.
func trace(from: Vector3, dir: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, LAYER_WORLD, [get_rid()])
	var w := space.intersect_ray(q)
	var far: float = from.distance_to(w.position) if w else RANGE
	var out := {"point": from + dir * far, "normal": w.normal if w else -dir, "beast": null, "weak": false, "world": not w.is_empty()}
	var help := 1.0
	if input and input.device != "mouse" and Game.settings.assist:
		help = 1.5
	var best := far + 0.25
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		var p := b.look.weak_position()
		var t := (p - from).dot(dir)
		if t < 0.2 or t > best:
			continue
		if (from + dir * t).distance_to(p) < b.weak_radius() * help and b.weak_visible(from):
			best = t
			out.beast = b
			out.weak = true
			out.point = from + dir * t
			out.normal = -dir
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


func _beast_under_crosshair() -> Beast:
	var r := _shot_ray()
	var h := trace(r[0], r[1])
	return h.beast if h.weak else null


func shove() -> void:
	if shove_t > 0.0 or _hold > 0.0:
		return
	shove_t = SHOVE_COOLDOWN
	Sfx.play_at("shove", global_position, 0.0)
	Game.shake = maxf(Game.shake, 0.3)
	var f := forward()
	var at := global_position + Vector3.UP * 1.0
	ShotFx.wave(get_parent(), at + f * 0.6, f, SHOVE_RANGE)
	model.rotation.y = atan2(f.x, f.z)
	_play("shoot" if armed else "hurt", 0.05, 1.2, true)
	_hold_clip = "shove"
	for b: Beast in get_tree().get_nodes_in_group("beasts"):
		if not b.can_be_hit():
			continue
		var d := b.global_position - global_position
		if absf(d.y) < 2.0 and Vector2(d.x, d.z).length() < SHOVE_RANGE + b.reach():
			d.y = 0.0
			if d.length() < 1.0 or d.normalized().dot(f) > 0.15:
				b.shoved(d.normalized() if d.length() > 0.05 else f)


## A part of a clip where she stands and does nothing else (cast, joy).
func gesture(clip: String) -> float:
	var seg: Array = {"cast": CLIPS_CAST, "joy": CLIPS_JOY}.get(clip, [0.0, player.get_animation(clip).length])
	var speed := 1.25
	player.play(clip, 0.2, speed)
	player.seek(seg[0], true)
	_hold = (seg[1] - seg[0]) / speed
	_hold_clip = clip
	return _hold


# ------------------------------------------------------------------ health
func hurt(amount: float, from: Vector3) -> void:
	if not alive or invulnerable > 0.0 or frozen:
		return
	combat_t = 0.0
	invulnerable = 0.9
	health -= amount
	var d := global_position - from
	d.y = 0.0
	_push = d.normalized() * (2.5 + amount * 0.08)
	Game.shake = maxf(Game.shake, 0.35 + amount * 0.01)
	hurt_by.emit(amount)
	if health <= 0.0:
		health = 0.0
		die()
	else:
		Sfx.play_at("hurt", global_position)
		if _hold <= 0.0 and not aiming:
			_play("hurt_rifle" if armed else "hurt", 0.06, 1.0, true)
			_hold = 0.35
			_hold_clip = "hurt"


func die() -> void:
	if not alive:
		return
	alive = false
	aiming = false
	input.clear()
	Sfx.play_at("hero_death", global_position)
	_play("death", 0.12, 1.0, true)
	died.emit(self)


func revive() -> void:
	alive = true
	health = max_health
	combat_t = 99.0
	invulnerable = 1.0
	_hold = 0.0


# ------------------------------------------------------------------ movement
func _move(dt: float, free: bool) -> void:
	var want := Vector3.ZERO
	var top := 0.0
	if free and _hold <= 0.0:
		var m := input.move.limit_length(1.0)
		var b := Basis(Vector3.UP, cam_yaw)
		want = (b.x * m.x - b.z * m.y)
		if aiming:
			top = AIM_WALK
		elif input.sprint:
			top = SPRINT
		else:
			top = WALK if m.length() < 0.45 else RUN
			if m.length() > 0.05:
				want = want.normalized()
		want *= top
	var h := Vector3(velocity.x, 0, velocity.z) - _push
	if not free:
		h = Vector3.ZERO
	h = h.move_toward(want, dt * (26.0 if is_on_floor() else 9.0))
	_push = _push.move_toward(Vector3.ZERO, dt * 14.0)
	if is_on_floor():
		if _vy < -1.0:
			_land()
		_vy = -0.5
		_air = 0.0
		_fall_from = global_position.y
		if free and _hold <= 0.0 and input.take("jump"):
			_vy = JUMP
			_air = 0.12
			Sfx.play_at("jump", global_position, -6.0)
	else:
		_vy -= GRAVITY * dt
		_air += dt
		input.take("jump")
		_fall_from = maxf(_fall_from, global_position.y)
	velocity = h + _push + Vector3.UP * _vy
	# move_and_slide() uses the slowed frame time: give the difference back
	var k := 1.0 / maxf(Engine.time_scale, 0.01)
	velocity *= k
	move_and_slide()
	velocity /= k
	if is_on_ceiling() and _vy > 0.0:
		_vy = 0.0
	_speed = Vector2(get_real_velocity().x, get_real_velocity().z).length() / k
	if free:
		var dir := Vector3.ZERO
		if aiming or shot_t > SHOT_COOLDOWN - 0.2:
			dir = forward()
		elif want.length() > 0.1:
			dir = want
		if dir != Vector3.ZERO:
			model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-dt * (22.0 if aiming else 12.0)))
	if is_on_floor() and _speed > 0.6:
		_step += _speed * dt
		if _step > (0.95 if _speed > 2.5 else 0.7):
			_step = 0.0
			Sfx.step(global_position, get_parent(), _speed)


func _land() -> void:
	var drop := _fall_from - global_position.y
	if drop > 0.5:
		Sfx.play_at("land", global_position, -4.0)
	if alive and _hold <= 0.0 and not frozen and drop > 0.4 and _speed < 1.0:
		_play("jump_down" + ("_rifle" if armed else ""), 0.08, 2.2, true)
		player.seek(0.35, true)
		_hold = 0.0


# ------------------------------------------------------------------ animation
func _play(clip: String, blend := 0.18, speed := 1.0, restart := false) -> void:
	if restart and player.current_animation == clip:
		player.stop(true)
	if player.current_animation != clip:
		player.play(clip, blend)
	player.speed_scale = speed


func _animate(dt: float) -> void:
	var k := 1.0 / maxf(Engine.time_scale, 0.01)
	_bend.angle = lerpf(_bend.angle, cam_pitch * aim_blend, 1.0 - exp(-dt * 18.0))
	if not alive:
		player.speed_scale = k
		return
	if _hold > 0.0:
		player.speed_scale = k
		return
	var r := "_rifle" if armed else ""
	var moving := _speed > 0.25
	if player.current_animation == "shoot" and _hold_clip in ["shoot", "shove"] and not moving:
		player.speed_scale = k * 1.1
		return
	if player.current_animation.begins_with("jump_down") and not moving and is_on_floor() and player.current_animation_position < 1.3:
		player.speed_scale = k * 2.0
		return
	if not is_on_floor() and _air > 0.1:
		_play(("jump" if _vy > 1.0 else "fall") + r, 0.12, k)
	elif aiming:
		var back := -1.0 if moving and input.move.y < -0.2 else 1.0
		_play("aim_walk" if moving else "aim", 0.14, k * (_speed / 1.15 * back if moving else 1.0))
	elif not moving:
		_play("idle" + r, 0.25, k)
	elif _speed < 2.3:
		_play("walk" + r, 0.2, k * clampf(_speed / 1.15, 0.6, 2.0))
	else:
		_play("run" + r, 0.18, k * clampf(_speed / 4.18, 0.6, 1.6))


# ------------------------------------------------------------------ camera
func _camera(dt: float) -> void:
	var b := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch + _kick)
	var e := ease(aim_blend, -1.8)
	var top := global_position + Vector3.UP * lerpf(EYE + 0.05, EYE + 0.08, e)
	if not alive:
		top.y -= 0.7
	var side := lerpf(0.32, 0.62, e)
	var want := lerpf(3.3, 1.6, e)
	# a ball travels from her head to the shoulder and then back, the camera stays where it stops
	var a: Vector3 = _sweep(top, b.x * side)
	_dist = want * float(_sweep(a, b.z * want, true))
	if dt > 0.0:
		_pull = minf(_dist / want, move_toward(_pull, _dist / want, dt * 2.2))      # in at once, out slowly
	else:
		_pull = _dist / want
	var p := a + b.z * want * _pull
	if Game.shake > 0.001 and dt > 0.0:
		var s := Game.shake * 0.05
		p += b.x * randf_range(-s, s) + b.y * randf_range(-s, s)
		Game.shake = move_toward(Game.shake, 0.0, dt * 1.4)
	camera.global_transform = Transform3D(b, p)
	camera.fov = lerpf(68.0, 46.0, e)
	model.visible = p.distance_to(global_position + Vector3.UP * 1.4) > 0.62


func _sweep(from: Vector3, by: Vector3, fraction := false) -> Variant:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.17
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = by
	q.collision_mask = LAYER_WORLD
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.cast_motion(q)
	var f: float = r[0] if r.size() > 0 else 1.0
	return f if fraction else from + by * f
