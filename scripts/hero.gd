class_name Hero
extends CharacterBody3D
## The common body of the two heroes: movement, camera, gestures, health and death. The verbs are in hero_selena.gd (rifle, shove) and
## hero_leo.gd (sword, block, dodge). It is driven by `input` (HeroInput) only.
## Heroes are in the group "heroes"; beasts pick the nearest living one. Everything runs on real time, so the slow motion of the
## aim (Engine.time_scale) slows the world but not the hero and the camera.
##
## Two players: every visible action goes out as `acted(action, data)` and perform(action, data) repeats it on a puppet, a body with
## `puppet = true` (set it before it enters the tree). A puppet has no camera, reads no input, deals no damage and loses no health; it
## follows net_apply(net_state()) of its owner. Beasts may bite it: then `bitten` asks the owner to call hurt().

signal died(hero: Hero)
signal hurt_by(amount: float)
signal acted(action: String, data: Dictionary)
signal bitten(amount: float, from: Vector3, by: Beast)
signal sunk                                ## swallowed by the mire: the world carries the hero to the last firm ground
signal struck(beast: Beast, hit: Dictionary)      ## a blade met a beast; the world applies it, see HeroLeo

const WALK := 1.5
const RUN := 4.2
const SPRINT := 6.0
const JUMP := 5.2
const GRAVITY := 14.0
const LAYER_WORLD := 1
const LAYER_BEAST := 8
const CLIPS_CAST := [2.05, 3.9]            ## the part of `cast` where the hands work
const CLIPS_JOY := [0.8, 3.9]
const MOVES := {"cast": ["cast", 2.05, 3.9, 1.25], "joy": ["joy", 0.8, 3.9, 1.25], "drink": ["cast", 2.05, 3.0, 1.5], "throw": ["cast", 2.7, 3.5, 1.9],
	"wave": ["cast", 2.05, 3.3, 1.3], "raise": ["cast", 2.05, 3.7, 1.35]}      ## gesture -> clip, from, to, speed

var who := ""                              ## selena | leo: the model, the clips, the buttons and the texts
var puppet := false                        ## another player's hero
var input: HeroInput
var health := 100.0
var max_health := 100.0
var alive := true
var frozen := false                        ## menus, doors, waking up: no input, the camera stays
var armed := false: set = set_armed        ## the weapon in the hands (outside) or on the back (castle)
var aiming := false
var aim_blend := 0.0
var cam_yaw := 0.0
var cam_pitch := -0.12
var combat_t := 99.0                       ## seconds since the last bite or hit on a beast
var invulnerable := 0.0
var in_moonlight := false
var target: Beast                          ## the beast under the crosshair or before the sword
var camera: Camera3D                       ## null on a puppet
var model: Node3D
var player: AnimationPlayer
var weapon: Node3D
var eye := 1.55
var on_ground := true
var buffs := {}                            ## potion -> seconds left: potion_stone, potion_speed, potion_torch, potion_moon (the glowing sword)
var down := false                          ## fallen, but the partner can still raise this hero
var away := false                          ## a puppet whose owner is on another level or lost: nobody sees or bites it
var track: NetTrack                        ## a puppet moved by time-stamped samples of the network

# what the subclasses set in _init()
var _weapon_node := ""
var _suffix := ""                          ## of the clips with the weapon in the hands
var _pace := [1.15, 4.18]                  ## metres per second of the clips walk and run
var _cam := {"dist": 3.3, "aim_dist": 1.6, "side": 0.32, "aim_side": 0.62, "fov": 68.0, "aim_fov": 46.0}

var stun_t := 0.0                          ## a screech, a grip: no verbs and no steps
var slow_t := 0.0                          ## puddles of slime
var mire := {}                             ## {slow, deep}: heights of the ground of the swamp, see World
var firm := Vector3.INF                    ## where the hero stood last on firm ground

var lured := Vector3.ZERO                    ## a will-o'-wisp draws the hero there, metres per second, for this frame

var _pull_to := Vector3.INF
var _pull_t := 0.0
var _lured := Vector3.ZERO
var _firm_t := 0.0
var _firm_next := Vector3.INF
var _sink := 0.0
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
var _net := {}                             ## the last state from the owner
var _lamp: OmniLight3D
var _aura: Node3D
var _moves := MOVES


## Bends the spine: with the pitch of the camera while Selena aims, towards the prey while Leo swings.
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


static func make(name_of_hero: String) -> Hero:
	var h: Hero = HeroLeo.new() if name_of_hero == "leo" else HeroSelena.new()
	h.name = "Leo" if name_of_hero == "leo" else "Selena"
	return h


static func nearest(tree: SceneTree, to: Vector3) -> Hero:
	var best: Hero = null
	for h: Hero in tree.get_nodes_in_group("heroes"):
		if h.alive and not h.away and (best == null or h.global_position.distance_squared_to(to) < best.global_position.distance_squared_to(to)):
			best = h
	return best


# ------------------------------------------------------------------ what the subclasses fill in
## Everything that counts down, on puppets too.
func _timers(_dt: float) -> void:
	pass

## The buttons. Only for the hero of this screen, alive and not frozen.
func _actions(_dt: float) -> void:
	pass

func _wants_aim() -> bool:
	return false

func _find_target() -> Beast:
	return null

## May the legs follow the stick?
func _can_walk() -> bool:
	return _hold <= 0.0 and stun_t <= 0.0

## Velocity on the ground while an action moves the body, or null.
func _drive(_dt: float) -> Variant:
	return null

## Where the body turns: [direction, speed]. `want` is the way it walks.
func _turn(want: Vector3) -> Array:
	return [want if want.length() > 0.1 else Vector3.ZERO, 12.0]

## A clip of an action that goes on. True when nothing else may start.
func _own_clip(_k: float, _moving: bool) -> bool:
	return false

## A stance on the ground instead of idle, walk and run (aiming, blocking).
func _stance(_k: float, _moving: bool) -> bool:
	return false

func _bend_to() -> float:
	return cam_pitch * aim_blend

## Does a bite interrupt what the hero does?
func _flinches() -> bool:
	return not aiming

## The second bar under the health, 0..1.
func energy() -> float:
	return 1.0

## The speed the world runs at for the sake of this hero.
func time_wanted() -> float:
	return 1.0


func shake(power: float) -> void:
	if not puppet:
		Game.shake = maxf(Game.shake, power)


## Standing or going slowly: beasts notice such a hero later.
func sneaking() -> bool:
	if puppet:
		return bool(_net.get("sneak", false))
	return input.move.length() < 0.45 and not input.sprint


# ------------------------------------------------------------------ set up
func _ready() -> void:
	add_to_group("heroes")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	collision_layer = 2
	collision_mask = LAYER_WORLD
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.35
	safe_margin = 0.02
	var info: Dictionary = CreatureVisuals.data(who)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = info.capsule.radius
	cap.height = info.capsule.height
	cs.shape = cap
	cs.position.y = cap.height / 2.0
	add_child(cs)
	model = (load("res://assets/characters/%s.gltf" % who) as PackedScene).instantiate()
	add_child(model)
	player = model.find_child("AnimationPlayer", true, false)
	CreatureVisuals.set_loops(player, info.clips)
	player.playback_default_blend_time = 0.18
	weapon = model.find_child(_weapon_node, true, false)
	_hand = model.find_child("SOCKET_hand", true, false)
	_back = model.find_child("SOCKET_back", true, false)
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_bend = AimBend.new()
	_bend.hero = self
	sk.add_child(_bend)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.extra_cull_margin = 1.0
	if input == null:
		input = HeroInput.new()
		add_child(input)
	if not puppet:
		camera = Camera3D.new()
		camera.top_level = true
		camera.fov = _cam.fov
		camera.near = 0.06
		camera.far = 260.0
		add_child(camera)
	_made()
	set_armed(armed)
	_play("idle")


## The model is there.
func _made() -> void:
	pass


func set_armed(v: bool) -> void:
	armed = v
	if weapon:
		var to := _hand if v else _back
		if weapon.get_parent() != to:
			weapon.reparent(to, false)
			weapon.transform = Transform3D.IDENTITY


## Puts the hero somewhere, looking along yaw (degrees, front = +Z at 0), with the camera behind.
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
	_pull_t = 0.0
	_sink = 0.0
	if mire.is_empty() or p.y > float(mire.slow):
		firm = p
		_firm_next = p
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
	if puppet:
		if away:
			return
		_count_down(rdt)
		_follow(rdt)
		_animate(rdt)
		return
	input.poll(rdt)
	_count_down(rdt)
	combat_t += rdt
	if alive and combat_t > Game.mine("regen_after") and health < max_health:
		health = minf(max_health, health + Game.mine("regen") * rdt)
	var free := alive and not frozen
	aiming = free and _wants_aim()
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, rdt * 5.5)
	if free and stun_t > 0.0:
		_look(rdt)
		aiming = false
		for a in ["fire", "shove", "heavy", "dodge", "jump"]:
			input.take(a)
	elif free:
		_look(rdt)
		_actions(rdt)
	else:
		input.look = Vector2.ZERO
	_move(rdt, free)
	_animate(rdt)
	_camera(rdt)
	target = _find_target()


func _count_down(rdt: float) -> void:
	invulnerable = maxf(0.0, invulnerable - rdt)
	_hold = maxf(0.0, _hold - rdt)
	stun_t = maxf(0.0, stun_t - rdt)
	slow_t = maxf(0.0, slow_t - rdt)
	_kick = move_toward(_kick, 0.0, rdt * 0.35)
	for k in buffs.keys():
		buffs[k] -= rdt
		if buffs[k] <= 0.0:
			buffs.erase(k)
	_show_buffs(rdt)
	_timers(rdt)


# ------------------------------------------------------------------ potions
func potion(k: String) -> Dictionary:
	return Net.coop_data().potions[k]


func buffed(k: String) -> bool:
	return buffs.has(k)


## A potion works, drunk or thrown.
func enchant(k: String) -> void:
	var d := potion(k)
	if d.has("health"):
		health = minf(max_health, health + float(d.health))
	if k == "potion_moon" and who == "selena":
		Game.give("ammo_moon", int(d.charges))
	elif d.has("seconds"):
		buffs[k] = maxf(float(buffs.get(k, 0.0)), float(d.seconds))
	Potions.splash(self, k)
	_tell("enchant", {"item": k})


func _show_buffs(dt: float) -> void:
	var torch := buffed("potion_torch")
	if torch and _lamp == null:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color(1.0, 0.66, 0.34)
		_lamp.omni_range = float(potion("potion_torch").light)
		_lamp.omni_attenuation = 0.8
		_lamp.light_energy = 0.0
		_lamp.position = Vector3(0.35, 2.1, 0.0)
		add_child(_lamp)
	if _lamp:
		var want := (2.6 + 0.25 * sin(Time.get_ticks_msec() * 0.011) + 0.2 * sin(Time.get_ticks_msec() * 0.027)) if torch else 0.0
		_lamp.light_energy = move_toward(_lamp.light_energy, want, dt * 6.0)
		if not torch and _lamp.light_energy <= 0.0:
			_lamp.queue_free()
			_lamp = null
	var any := buffed("potion_stone") or buffed("potion_speed") or torch
	if any and _aura == null:
		_aura = Potions.Aura.new()
		add_child(_aura)
	elif not any and _aura:
		_aura.queue_free()
		_aura = null
	if _aura:
		_aura.show_of(self)


# ------------------------------------------------------------------ two players
## Tells the others what this hero does.
func _tell(action: String, data := {}) -> void:
	if not puppet:
		acted.emit(action, data)


## Repeats on a puppet what its owner has done.
func perform(action: String, data := {}) -> void:
	match action:
		"gesture":
			gesture(data.clip)
		"enchant":
			Potions.splash(self, data.item)
		"hurt":
			_show_hurt()
		"die":
			die()
		"revive":
			revive()
		"rise":
			rise(0.4)


## What a puppet needs several times a second. Only plain numbers.
func net_state() -> Dictionary:
	return {"p": global_position, "yaw": model.rotation.y, "cam": cam_yaw, "pitch": cam_pitch, "vy": _vy, "ground": is_on_floor(), "aim": aiming,
		"back": input.move.y < -0.2, "sneak": sneaking(), "hp": health, "armed": armed}


func net_apply(d: Dictionary) -> void:
	if _net.is_empty() or global_position.distance_to(d.p) > 4.0:
		global_position = d.p
		model.rotation.y = d.yaw
	_net = d
	health = d.hp
	if armed != bool(d.armed):
		armed = d.armed


## A puppet glides to where its owner is.
func _follow(dt: float) -> void:
	var was := global_position
	if track:
		var d := track.at(Net.play_ms())
		if d.is_empty():
			return
		_net = d
		_from_track(d)
	if _net.is_empty():
		return
	var f := 1.0 if track else 1.0 - exp(-dt * 14.0)
	global_position = was.lerp(_net.p, f)
	model.rotation.y = lerp_angle(model.rotation.y, _net.yaw, f)
	cam_yaw = lerp_angle(cam_yaw, _net.cam, f)
	cam_pitch = lerpf(cam_pitch, _net.pitch, f)
	aiming = _net.aim and alive
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, dt * 5.5)
	_vy = _net.vy
	on_ground = _net.ground
	_air = 0.0 if on_ground else _air + dt
	var v := (global_position - was) / dt
	if v.length() > 40.0:                      # a jump to another place is no run
		v = Vector3.ZERO
	_speed = lerpf(_speed, Vector2(v.x, v.z).length(), 1.0 - exp(-dt * 12.0))
	_steps(dt)


## The rest of a sample: health, life and death, the weapon, the potions.
func _from_track(d: Dictionary) -> void:
	health = d.hp
	if armed != bool(d.armed):
		armed = d.armed
	down = d.down
	if alive and not d.alive:
		die()
	elif not alive and d.alive:
		alive = true
		_hold = 0.0
	buffs = d.buffs.duplicate()


# ------------------------------------------------------------------ look
func _look(dt: float) -> void:
	var l := _look_by(input.look, dt)
	input.look = Vector2.ZERO
	cam_yaw = wrapf(cam_yaw - l.x, -PI, PI)
	cam_pitch = clampf(cam_pitch + l.y, -1.15, 1.0)


## The aim assist changes how far the view turns.
func _look_by(l: Vector2, _dt: float) -> Vector2:
	return l


## A part of a clip where the hero stands and does nothing else (cast, joy).
func gesture(clip: String) -> float:
	var m: Array = _moves[clip] if _moves.has(clip) else [clip, 0.0, player.get_animation(clip).length, 1.25]
	player.play(m[0], 0.15 if clip in ["drink", "throw"] else 0.2, m[3])
	player.seek(m[1], true)
	_hold = (m[2] - m[1]) / m[3]
	_hold_clip = clip
	_tell("gesture", {"clip": clip})
	return _hold


# ------------------------------------------------------------------ what beasts do to a hero besides biting
func stun(seconds: float) -> void:
	if puppet or not alive or frozen or invulnerable > 0.95:
		return
	stun_t = maxf(stun_t, seconds)
	_play("hurt" + (_suffix if armed else ""), 0.06, 0.6, true)
	_hold = maxf(_hold, minf(seconds, 0.7))
	_hold_clip = "hurt"
	_tell("hurt")


## A tongue has caught the hero.
func pull(to: Vector3, seconds: float) -> void:
	if not puppet and alive and not frozen:
		_pull_to = to
		_pull_t = seconds


func slow(seconds: float) -> void:
	slow_t = maxf(slow_t, seconds)


## 1 on firm ground, less in the mire or in slime.
func footing() -> float:
	var k := 0.55 if slow_t > 0.0 else 1.0
	if not mire.is_empty() and global_position.y < float(mire.slow):
		k *= float(mire.speed) if not buffed("potion_speed") else 0.8
	return k


## Remembers the firm ground; deep mire swallows whoever stands in it for a moment.
func _mire(dt: float) -> void:
	if not alive or frozen:
		return
	if mire.is_empty():                          # a second old at least, so it is not the very edge
		_firm_t -= dt
		if on_ground and _firm_t <= 0.0:
			_firm_t = 1.0
			firm = _firm_next
			_firm_next = global_position
		return
	if global_position.y < float(mire.deep):
		_sink += dt
		if _sink > float(mire.seconds):
			_sink = 0.0
			sunk.emit()
		return
	_sink = 0.0
	_firm_t -= dt
	if on_ground and _firm_t <= 0.0 and global_position.y > float(mire.slow):
		_firm_t = 0.35
		firm = global_position


# ------------------------------------------------------------------ health
## True when the teeth got nothing: blocked, parried or dodged. `by` is the beast, if a beast did it.
func hurt(amount: float, from: Vector3, by: Beast = null) -> bool:
	if puppet:
		bitten.emit(amount, from, by)
		return false
	if not alive or invulnerable > 0.0 or frozen:
		return false
	combat_t = 0.0
	invulnerable = 0.9
	amount *= Game.mine("damage")
	if buffed("potion_stone"):
		amount *= float(potion("potion_stone").damage)
	health -= amount
	var d := global_position - from
	d.y = 0.0
	_push = d.normalized() * (2.5 + minf(amount, 60.0) * 0.08)
	shake(0.35 + amount * 0.01)
	hurt_by.emit(amount)
	if health <= 0.0:
		health = 0.0
		die()
	else:
		_show_hurt()
	return false


func _show_hurt() -> void:
	Sfx.play_at("hurt" if who == "selena" else "hurt_" + who, global_position)
	if _hold <= 0.0 and _flinches():
		_play("hurt" + (_suffix if armed else ""), 0.06, 1.0, true)
		_hold = 0.35
		_hold_clip = "hurt"
	_tell("hurt")


func die() -> void:
	if not alive:
		return
	alive = false
	aiming = false
	input.clear()
	Sfx.play_at("hero_death" if who == "selena" else "hero_death_" + who, global_position)
	buffs.clear()
	_play("death", 0.12, 1.0, true)
	_tell("die")
	died.emit(self)


## Raised by the partner: on the feet at once, with a part of the health.
func rise(part: float) -> void:
	alive = true
	down = false
	health = max_health * part
	combat_t = 0.0
	invulnerable = 2.0
	_hold = 0.0
	_play("idle" + (_suffix if armed else ""), 0.35)
	_tell("rise")


func revive() -> void:
	buffs.clear()
	alive = true
	down = false
	health = max_health
	combat_t = 99.0
	invulnerable = 1.0
	_hold = 0.0
	stun_t = 0.0
	slow_t = 0.0
	_pull_t = 0.0
	_tell("revive")


# ------------------------------------------------------------------ movement
func _move(dt: float, free: bool) -> void:
	var want := Vector3.ZERO
	var top := 0.0
	if free and _can_walk():
		var m := input.move.limit_length(1.0)
		var b := Basis(Vector3.UP, cam_yaw)
		want = (b.x * m.x - b.z * m.y)
		top = _top(m)
		if top == WALK or top == RUN:
			if m.length() > 0.05:
				want = want.normalized()
		want *= top * (float(potion("potion_speed").speed) if buffed("potion_speed") else 1.0) * footing()
	var h := Vector3(velocity.x, 0, velocity.z) - _push - _lured
	if not free:
		h = Vector3.ZERO
	h = h.move_toward(want, dt * (26.0 if is_on_floor() else 9.0))
	var driven: Variant = _drive(dt) if free else null
	if driven != null:
		h = driven * footing()
	if _pull_t > 0.0:
		_pull_t -= dt
		var w := _pull_to - global_position
		w.y = 0.0
		h = w.normalized() * 11.0 if w.length() > 0.8 else Vector3.ZERO
	_mire(dt)
	_push = _push.move_toward(Vector3.ZERO, dt * 14.0)
	if is_on_floor():
		if _vy < -1.0:
			_land()
		_vy = -0.5
		_air = 0.0
		_fall_from = global_position.y
		if free and _can_walk() and input.take("jump"):
			_vy = JUMP
			_air = 0.12
			Sfx.play_at("jump", global_position, -6.0)
	else:
		_vy -= GRAVITY * dt
		_air += dt
		input.take("jump")
		_fall_from = maxf(_fall_from, global_position.y)
	velocity = h + _push + (lured if free else Vector3.ZERO) + Vector3.UP * _vy
	_lured = lured if free else Vector3.ZERO
	lured = Vector3.ZERO
	# move_and_slide() uses the slowed frame time: give the difference back
	var k := 1.0 / maxf(Engine.time_scale, 0.01)
	velocity *= k
	move_and_slide()
	velocity /= k
	if is_on_ceiling() and _vy > 0.0:
		_vy = 0.0
	on_ground = is_on_floor()
	_speed = Vector2(get_real_velocity().x, get_real_velocity().z).length() / k
	if free:
		var to := _turn(want)
		if to[0] != Vector3.ZERO:
			model.rotation.y = lerp_angle(model.rotation.y, atan2(to[0].x, to[0].z), 1.0 - exp(-dt * float(to[1])))
	_steps(dt)


## The top speed for this tilt of the stick.
func _top(m: Vector2) -> float:
	if input.sprint:
		return SPRINT
	return WALK if m.length() < 0.45 else RUN


func _steps(dt: float) -> void:
	if on_ground and _speed > 0.6:
		_step += _speed * dt
		if _step > (0.95 if _speed > 2.5 else 0.7):
			_step = 0.0
			Sfx.step(global_position, get_parent(), _speed)


func _land() -> void:
	var drop := _fall_from - global_position.y
	if drop > 0.5:
		Sfx.play_at("land", global_position, -4.0)
	if alive and _can_walk() and not frozen and drop > 0.4 and _speed < 1.0:
		_play("jump_down" + (_suffix if armed else ""), 0.08, 2.2, true)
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
	_bend.angle = lerpf(_bend.angle, _bend_to(), 1.0 - exp(-dt * 18.0))
	if not alive:
		player.speed_scale = k
		return
	if _hold > 0.0:
		player.speed_scale = k
		return
	var r := _suffix if armed else ""
	var moving := _speed > 0.25
	if _own_clip(k, moving):
		return
	if player.current_animation.begins_with("jump_down") and not moving and on_ground and player.current_animation_position < 1.3:
		player.speed_scale = k * 2.0
		return
	if not on_ground and _air > 0.1:
		_play(("jump" if _vy > 1.0 else "fall") + r, 0.12, k)
	elif _stance(k, moving):
		return
	elif not moving:
		_play("idle" + r, 0.25, k)
	elif _speed < 2.3:
		_play("walk" + r, 0.2, k * clampf(_speed / _pace[0], 0.6, 2.0))
	else:
		_play("run" + r, 0.18, k * clampf(_speed / _pace[1], 0.6, 1.6))


# ------------------------------------------------------------------ camera
func _camera(dt: float) -> void:
	if puppet:
		return
	var b := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch + _kick)
	var e := ease(aim_blend, -1.8)
	var top := global_position + Vector3.UP * lerpf(eye + 0.05, eye + 0.08, e)
	if not alive:
		top.y -= 0.7
	var side := lerpf(_cam.side, _cam.aim_side, e)
	var want := lerpf(_cam.dist, _cam.aim_dist, e)
	# a ball travels from the head to the shoulder and then back, the camera stays where it stops
	var a: Vector3 = _sweep(top, b.x * side)
	_dist = want * float(_sweep(a, b.z * want, true))
	if dt > 0.0:
		_pull = minf(_dist / want, move_toward(_pull, _dist / want, dt * 2.2))      # in at once, out slowly
	else:
		_pull = _dist / want
	var p := a + b.z * want * _pull
	if Game.shake > 0.001 and dt > 0.0:
		var s := Game.shake * 0.05 * float(bool(Game.settings.shake))
		p += b.x * randf_range(-s, s) + b.y * randf_range(-s, s)
		Game.shake = move_toward(Game.shake, 0.0, dt * 1.4)
	camera.global_transform = Transform3D(b, p)
	camera.fov = lerpf(_cam.fov, _cam.aim_fov, e)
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
