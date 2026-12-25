class_name Beast
extends CharacterBody3D
## One beast: senses, wanders, flees, circles, charges or swipes as its `behaviour` in behaviours.json says.
## The numbers come from creatures.json, behaviours.json and the zone in <level>_population.json.
## The beasts of rings 2 to 4 have moves of their own (wild.gd), bosses are played from bosses.json (boss.gd). Attacks that are drawn on
## the ground or fly are strikes (strike.gd): cast() starts one here and on the partner's screen.

signal killed(beast: Beast, weak: bool)
signal casted(beast: Beast, what: Dictionary)     ## a drawn attack begins, for the partner to see
signal asked(beast: Beast, what: Dictionary)      ## remote: a blow of the hero of this screen, for the owner of the level to count

enum { WANDER, ALERT, FLEE, CIRCLE, LUNGE, ATTACK, RETREAT, WINDUP, CHARGE, STUN, CHASE, ROAR, REST, RETURN, CURL, STAGGER, DEAD }

const SLEEP_AT := 62.0                     ## farther from every hero nothing thinks or moves
const FIGHT := [CIRCLE, LUNGE, ATTACK, RETREAT, WINDUP, CHARGE, CHASE, ROAR, REST]

var zone := {}
var kind := ""
var id := ""
var info := {}
var b := {}                                ## the behaviour
var place := 0                             ## which one of its zone
var b_name := ""
var style := ""                            ## the behaviour of ring 1 that this one is made of
var look: CreatureVisuals
var model: Node3D
var state := WANDER
var hp := 1.0
var home := Vector3.ZERO
var hero: Hero                             ## whom it watches
var min_z := 25.0                          ## beasts turn back at the bridge
var burn_t := 0.0
var open_t := 0.0                          ## parried or knocked down: the weak spot lies open to everybody
var bites := 0                             ## statistics for the autotest
# two players, see coop.gd
var nid := 0                               ## number in the messages: zone * 100 + index
var remote := false                        ## the partner owns the level and thinks for it: this body only follows
var track := NetTrack.new()
var paired := false                        ## tougher: more health, packs share their prey, attack in twos
var hp_max := 1.0
var armor := false: set = set_armor        ## a crust over the weak spot
var focused := false                       ## a rifle is aimed at it: with two players only this beast is slow, not the world
var pace := 1.0

var _stop_t := 0.0                         ## hit stop: it hangs in the cut for a moment
var _t := 0.0                              ## time in the state
var _for := 0.0                            ## planned length of the state
var _goal := Vector3.ZERO
var _yaw := 0.0
var _vel := Vector3.ZERO
var _vy := 0.0
var _side := 1.0
var _blocked := 0.0
var _dodge := 0.0
var _dodge_dir := 1.0
var _hit_done := false
var _missed := false                       ## the last swipe went into the air
var _swipes := 0
var _roar_t := 0.0
var _calm := 0.0
var _bites_left := 1
var _hop_t := -1.0                         ## above 0 it is in the air, a little below 0 it lands
var _hop_in := 1.0                         ## until the next hop aside
var _next := WANDER
var _asleep := false
var _voice_t := 0.0
var _dir := Vector3.FORWARD
var _normals := []                         ## [skeleton, bone, normal of the weak spot in bone space]
var _rng := RandomNumberGenerator.new()
var _fire_fx: Node3D
var _rate := 1.0                           ## speed of the clip before `pace`
var _clip_n := 0                           ## counts the starts of clips, so that the partner restarts them too
var _shown_n := -1
var _rolled := false
var _crust: Node3D
var _cracks := 0                           ## plain charges that have met the crust
var _atk_clip := "attack"


static func make(pop: Population, z: Dictionary, i: int) -> Beast:
	var who := pop.who_at(z, i)
	var data := CreatureVisuals.data(who)
	var x: Beast = Boss.new() if data.has("phases") else (Wild.new() if who in Wild.KINDS else Beast.new())
	x.zone = z
	x.place = i
	x.kind = who
	x.id = "%s_%d" % [z.name, i + 1]
	x.nid = int(z.nid) + i if z.has("nid") else pop.data.zones.find_custom(func(q): return q.name == z.name) * 100 + i
	x.name = "Beast_" + x.id
	x.info = data
	x.model = pop.spawn_beast(z, i)
	x.look = CreatureVisuals.of(x.model)
	pop.beasts.clear()                     # Population.apply_preset() would replace them with a still picture
	x.home = LevelBuilder.v3(z.members[i].pos)
	pop.add_child(x)
	x.global_position = x.home + Vector3.UP * 0.05
	x._yaw = x.model.rotation.y
	x.model.reparent(x, false)
	x.model.transform = Transform3D.IDENTITY
	x.rotation.y = x._yaw
	x.set_mood(pop.preset == "dawn")
	return x


func _ready() -> void:
	add_to_group("beasts")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	if Game.flags.has("autotest"):
		_rng.seed = hash(id)
	collision_layer = 0
	collision_mask = Hero.LAYER_WORLD
	floor_max_angle = deg_to_rad(55)
	floor_snap_length = 0.4
	var s: Array = info.size_m
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = clampf(float(s[0]) * 0.5, 0.12, 0.5)
	cap.height = maxf(cap.radius * 2.0, float(s[1]) * 0.9)
	cs.shape = cap
	cs.position.y = cap.height / 2.0
	add_child(cs)
	var hit := Area3D.new()
	hit.collision_layer = Hero.LAYER_BEAST
	hit.collision_mask = 0
	hit.monitoring = false
	hit.set_meta("beast", self)
	var hs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(s[0]) * 0.85, float(s[1]) * 0.85, float(s[2]) * 0.9)
	hs.shape = box
	hs.position.y = float(s[1]) * 0.5
	hit.add_child(hs)
	add_child(hit)
	_voice_t = _rng.randf_range(3, 12)
	_weak_normal()
	_pause()


## The direction the weak spot faces, kept in the space of its bone, so that a shot from behind does not count.
func _weak_normal() -> void:
	var sk := model.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty():
		return
	var bone := (sk[0] as Skeleton3D).find_bone(info.weak_spot.bone)
	if bone < 0:
		return
	var to_model := LevelBuilder._to_root(sk[0], model)
	to_model = model.transform.affine_inverse() * to_model
	var rest := (to_model * (sk[0] as Skeleton3D).get_bone_global_rest(bone)).basis.orthonormalized()
	_normals = [sk[0], bone, rest.inverse() * LevelBuilder.v3(info.weak_spot.normal)]


func weak_facing() -> Vector3:
	if _normals.is_empty():
		return global_basis.z
	var sk: Skeleton3D = _normals[0]
	return ((sk.global_transform * sk.get_bone_global_pose(_normals[1])).basis.orthonormalized() * (_normals[2] as Vector3)).normalized()


func weak_visible(from: Vector3) -> bool:
	if look.curse < 0.15 or armor:
		return false
	if open_t > 0.0:
		return true
	if look.weak_glow < 0.35:
		return false
	return weak_facing().dot((from - look.weak_position()).normalized()) > -0.25


func weak_radius() -> float:
	return maxf(0.085, info.weak_spot.radius) + (0.05 if open_t > 0.0 else 0.0)


## Several weak spots: bosses. `i` = index in look.sockets.
func spot_radius(_i: int) -> float:
	return weak_radius()


func spot_visible(_i: int, from: Vector3) -> bool:
	return weak_visible(from)


## How far over the hero the body may stand or fly and still be within a jump of the sword.
func above() -> float:
	return 0.0


## A drawn attack of this beast by its number; the partner looks it up in his own tables.
func spec(_group: int, _i: int) -> Dictionary:
	return {}


func cast(group: int, i: int, at: Vector3) -> Strike:
	var s := _rng.randi() % 100000
	casted.emit(self, {"g": group, "a": i, "p": global_position, "y": _yaw, "q": at, "s": s})
	return Strike.make(self, spec(group, i), global_position, _yaw, at, s)


## A swipe starts from farther away than it reaches, so one can step back out of it. Whoever missed comes nearer first, or it would claw
## the air for ever before a hero who stands still; after four seconds without getting there it strikes from where it is.
func _swipe_range(from: float) -> float:
	return minf(from, 0.8 + reach() + float(info.clips.attack.get("lunge_m", 0.1))) if _missed and _t < 4.0 else from


func reach() -> float:
	return float(info.size_m[2]) * 0.4


func can_be_hit() -> bool:
	return state != DEAD and not peaceful()


func peaceful() -> bool:
	return b_name in ["peaceful", "still"]


func fighting() -> bool:
	return state in FIGHT and hero != null


func set_mood(dawn: bool) -> void:
	b_name = zone.behaviour if not dawn else ("peaceful" if kind != zone.who else str(zone.dawn.behaviour))      # whoever has moved in is alive
	b = Population.behaviour(b_name)
	style = {"stag_charge": "charge", "pounce": "circle_lunge"}.get(b_name, b_name)
	if dawn:
		armor = false
		look.weak_glow = 0.0
		hero = null
		if state != DEAD:
			_pause()
	elif b.get("weak_only_open", false):
		look.weak_glow = 0.0


# ------------------------------------------------------------------ hits
## One shot. A weak-spot hit kills at once (the bear: the third one), the body takes little.
func hit(ammo: Dictionary, weak: bool, from: Vector3, spot := 0) -> void:
	if state == DEAD:
		return
	look.hit_flash()
	if remote:
		asked.emit(self, {"k": "shot", "weak": weak, "ammo": Game.loot.ammo.find_key(ammo), "s": spot})
		return
	var crust := armor
	if crust:
		weak = false
		_cracks += 1
		if ammo.has("burn") or ammo.has("area") or ammo.has("pierce") or _cracks >= 4:      # plain charges need patience
			break_armor()
	hp -= (float(ammo.damage_weak) if weak else float(ammo.damage_body) * Game.effect("body_damage", 1.0) / Game.shared("tough")) * (_crust_factor() if crust else 1.0)
	if weak and _star_holds():
		return
	if weak or hp <= 0.0:
		die(weak)
		return
	if ammo.has("burn"):
		ignite(float(ammo.burn.seconds))
	_voice("hurt")
	if state != STAGGER:                       # a crust that has just burst makes it reel
		_provoke(from)


## The star of a strong one (creatures.json: stars) cracks and shuts, only the last hit lifts the curse.
func _star_holds() -> bool:
	var n := int(info.get("stars", 1))
	if n < 2 or hp <= 0.0:
		return false
	var left := ceili(hp / hp_max * n - 0.01) - 1
	if left < 1:
		return false
	hp = hp_max * left / n
	Sfx.play_at("crust", look.weak_position(), 0.0)
	Effects.burst(get_parent(), "curse_lift", look.weak_position(), {})
	open_t = 0.0
	look.weak_glow = 0.0
	_voice("hurt")
	_clip("hurt", 0.05, 0.7, true)
	_go(STAGGER, 1.1)
	_roar_t = 0.0
	return true


## Everything near a burst charge.
func damage(amount: float, from: Vector3) -> void:
	if state == DEAD or peaceful():
		return
	look.hit_flash()
	if remote:
		asked.emit(self, {"k": "blast"})
		return
	if armor:
		break_armor()
		amount *= _crust_factor()
	hp -= amount / Game.shared("tough")
	if hp <= 0.0:
		die(false)
	elif state != STAGGER:
		_provoke(from)


func _crust_factor() -> float:
	return float(Net.coop_data().armor.body)


func set_armor(v: bool) -> void:
	if v == armor:
		return
	armor = v
	if v and look and info.has("shell"):
		look.armor()
	elif look and look.shells:
		var loud := is_inside_tree() and not peaceful() and state != DEAD
		if loud:
			Sfx.play_at("crust", look.weak_position(), 1.0)
		look.break_armor(-1, not loud)
	elif v and look and look.socket:
		_crust = Crust.make(float(info.weak_spot.radius))
		look.socket.add_child(_crust)
	elif _crust:
		if is_inside_tree() and not peaceful() and state != DEAD:
			Crust.shatter(get_parent(), _crust.global_position, float(info.weak_spot.radius))
			Sfx.play_at("crust", _crust.global_position, 1.0)
		_crust.queue_free()
		_crust = null
	look.star.scale = Vector3.ONE * (0.01 if v else 1.0)


## The crust bursts: it reels and the weak spot lies open.
func break_armor() -> void:
	if not armor:
		return
	armor = false
	_reel(float(Net.coop_data().armor.open), false)


func ignite(seconds: float) -> void:
	burn_t = seconds
	if not _fire_fx:
		_fire_fx = Effects.make("fire_sparks", {"amount": 1.5, "scale": clampf(float(info.shoulder_m), 0.4, 1.4)})
		_fire_fx.position.y = float(info.shoulder_m) * 0.7
		add_child(_fire_fx)


## A shot nearby or a wound wakes it up.
func _provoke(from: Vector3) -> void:
	hero = Hero.nearest(get_tree(), from)
	if state in [WANDER, RETURN, CURL, ALERT]:
		match style:
			"skittish", "curl_up":
				_flee()
			"circle_lunge", "hit_and_run":
				_go(CIRCLE, _r(b.circle_time))
			"charge":
				_go(WINDUP, b.windup)
			"heavy":
				_start_roar()


func hear(at: Vector3, radius: float) -> void:
	if remote:
		return
	if state in [WANDER, RETURN] and not peaceful() and not _asleep and global_position.distance_to(at) < radius:
		_provoke(at)


func shoved(dir: Vector3) -> void:
	if remote:
		asked.emit(self, {"k": "shove", "yaw": roundi(rad_to_deg(atan2(dir.x, dir.z)))})
		return
	var heavy: float = clampf(float(info.shoulder_m) / 0.9, 0.35, 2.0)
	_vel = dir * (9.0 / maxf(0.7, heavy))
	_vy = 2.2 / maxf(0.8, heavy)
	_voice("hurt")
	if kind == "hedgehog":                 # it rolls over: the belly is open
		_roll_over()
		_go(STAGGER, 2.2)
	else:
		_clip("hurt", 0.05, 0.6, true)
		_go(STAGGER, 1.3 if kind != "bear" else 0.8)


## A cut of the sword, see HeroLeo._cut(). A weak spot kills like a precise shot; a heavy blow breaks the shell and knocks down.
func slash(h: Dictionary, from: Vector3) -> String:
	if state == DEAD or peaceful():
		return ""
	look.hit_flash(0.16, 0.5 if h.weak else 0.22)
	if remote:
		_hang(h.stop)
		asked.emit(self, {"k": "cut", "act": h.act, "weak": h.weak, "glow": h.get("glow", false), "yaw": roundi(rad_to_deg(atan2(h.dir.x, h.dir.z)))})
		return "weak" if h.weak else ("shell" if armor or (kind == "hedgehog" and state in [CURL, ALERT] and not h.heavy) else "body")
	if armor:
		hp -= float(h.damage) * float(Game.loot.sword.body.get(kind, 1.0)) * _crust_factor() / Game.shared("tough")
		_vel = h.dir * 2.0
		if hp <= 0.0:
			die(false)
			_hang(h.stop)
			return "body"
		_voice("hurt")
		if h.heavy or h.get("glow", false):
			break_armor()
		else:
			_provoke(from)
		_hang(h.stop)
		return "shell"
	if h.weak and _star_holds():
		_hang(h.stop)
		return "weak"
	if h.weak:
		hp = 0.0
		die(true)
		_hang(h.stop)
		return "weak"
	var sw: Dictionary = Game.loot.sword
	var shell: bool = kind == "hedgehog" and state in [CURL, ALERT] and not h.heavy
	hp -= float(h.damage) * float(sw.body.get(kind, 1.0)) * (float(sw.shell) if shell else 1.0) / Game.shared("tough")
	if hp <= 0.0:
		_vel = h.dir * 3.0
		die(false)
		_hang(h.stop)
		return "body"
	_voice("hurt")
	var charging := state == CHARGE
	_provoke(from)
	if h.heavy:
		knocked(h.dir)
		if h.get("toss", false):                  # up it goes, into the sights of the other one
			_vy = float(Net.coop_data().toss.up)
			open_t = maxf(open_t, float(Net.coop_data().toss.open))
	elif not shell and kind != "bear" and (h.strong or (kind != "boar" and not charging)):
		_vel = h.dir * (3.2 if h.strong else 1.4)
		if state != STAGGER or open_t <= 0.0:
			_clip("hurt", 0.05, 1.0, true)
			_go(STAGGER, 0.55 if h.strong else 0.42)
	_hang(h.stop)
	return "shell" if shell else "body"


func _hang(seconds: float) -> void:
	_stop_t = seconds
	look.player.speed_scale = 0.03


## The heavy blow: it lies for a moment. The bear only reels.
func knocked(dir: Vector3) -> void:
	_vel = dir * (4.5 / maxf(0.8, float(info.shoulder_m)))
	_reel(1.7 if kind != "bear" else 0.9, kind != "bear")


## Its bite met the shield at the last moment: it reels and the weak spot is open.
func parried(from: Vector3) -> void:
	if state == DEAD or peaceful():
		return
	if remote:
		asked.emit(self, {"k": "parry"})
		return
	_vel = _flat(global_position - from).normalized() * 3.0
	_voice("hurt")
	_reel(2.3 if kind != "bear" else 1.9, false)


func _reel(seconds: float, down: bool) -> void:
	open_t = seconds
	if kind == "hedgehog":                     # rolled over, like after the shove
		_roll_over()
	elif down:
		_clip("death", 0.06, 1.5, true)
	else:
		_clip("hurt", 0.05, 0.45, true)
	_go(STAGGER, seconds)


func _roll_over() -> void:
	_clip("attack", 0.1, 1.0, true)
	look.player.seek(0.5, true)
	look.player.pause()
	_rolled = true


func die(weak: bool) -> void:
	if state == DEAD and not remote:
		return
	if remote:                                 # it falls where the owner of the level saw it fall
		_vel = Vector3.ZERO
	pace = 1.0
	armor = false
	state = DEAD
	remove_from_group("beasts")
	hero = null
	_clip("death", 0.08, 1.0, true)
	look.weak_glow = 0.0
	look.fade_curse(0.0, 1.6)
	if _fire_fx:
		_fire_fx.queue_free()
	for f in model.get_children():
		if f is GPUParticles3D:
			f.emitting = false
	_voice("die")
	killed.emit(self, weak)
	await get_tree().create_timer(7.0, false).timeout
	var tw := create_tween()
	tw.tween_property(model, "position:y", -1.2 * float(info.shoulder_m) - 0.4, 2.5)
	tw.tween_callback(queue_free)


# ------------------------------------------------------------------ states
func _go(st: int, seconds := 0.0) -> void:
	state = st
	_t = 0.0
	_for = seconds * (Game.shared("calm") if st == CIRCLE or st == REST else 1.0)
	_blocked = 0.0
	_hit_done = false
	_hop_t = -1.0


func _pause() -> void:
	_go(WANDER, _r(b.get("wander_pause", [2, 6])))
	_goal = Vector3.INF
	var c := "idle"
	if peaceful():
		c = ["idle", "eat", "eat"][_rng.randi() % 3]
	elif _rng.randf() < 0.3:
		c = "eat"
	if look:
		_clip(c, 0.3)


func _r(a: Array) -> float:
	return _rng.randf_range(a[0], a[1])


func _process(dt: float) -> void:
	if _stop_t > 0.0:
		_stop_t -= dt
		if _stop_t > 0.0:
			return
		_set_rate(_pace_after())
	if remote and state != DEAD:
		_follow(dt)
		return
	if state == DEAD:
		_gravity(dt)
		return
	var near := Hero.nearest(get_tree(), global_position)
	var d := near.global_position.distance_to(global_position) if near else 999.0
	if (d > SLEEP_AT) != _asleep:
		_asleep = not _asleep
		model.visible = not _asleep
		look.player.active = not _asleep
	if _asleep:
		if state != WANDER:
			_pause()
		return
	dt = minf(dt, 0.1)
	pace = move_toward(pace, float(Net.coop_data().focus.pace) if focused else 1.0, dt * 5.0)
	dt *= pace
	look.player.speed_scale = _rate * pace
	_t += dt
	_roar_t += dt
	_voice_t -= dt
	open_t = maxf(0.0, open_t - dt)
	if burn_t > 0.0:
		burn_t -= dt
		hp -= 0.12 * dt
		if hp <= 0.0:
			die(false)
			return
		if burn_t <= 0.0 and _fire_fx:
			_fire_fx.queue_free()
			_fire_fx = null
	if not hero or not hero.alive or not is_instance_valid(hero):
		hero = null
		if state in FIGHT or state in [FLEE, CURL, ALERT]:
			_go(RETURN)
	_think(dt, near, d)
	_weak_window(dt)
	_gravity(dt)
	rotation.y = _yaw


## The speed of the clip that hung in a hit stop.
func _pace_after() -> float:
	if state == STAGGER and open_t > 0.0:
		return 1.5 if look.player.assigned_animation == "death" else 0.45
	return 1.0


func _think(dt: float, near: Hero, d: float) -> void:
	match state:
		WANDER:
			_wander(dt)
			_sense(near, d)
		ALERT:
			_stop(dt)
			_face(hero.global_position, dt, 260)
			if _t > float(b.get("alert", 0.6)):
				match style:
					"circle_lunge", "hit_and_run":
						_go(CIRCLE, _r(b.circle_time))
						_side = 1.0 if _rng.randf() < 0.5 else -1.0
					"charge":
						_go(WINDUP, b.windup)
					"heavy":
						_start_roar()
					_:
						_flee()
		FLEE:
			_run_away(dt)
		CURL:
			_stop(dt)
			_face(hero.global_position, dt, 120)
			var hd := _hero_dist()
			if hd < float(b.cornered.distance) + 0.3 and _t > 0.5:
				_attack()
				_next = CURL
			elif hd > float(b.curl_at) + 3.0:
				_go(RETURN)
			elif _t > 6.0:
				_flee()
		CIRCLE:
			_circle(dt)
		LUNGE:
			_face(hero.global_position, dt, 400)
			_run(hero.global_position, float(info.run_speed) * float(b.lunge_speed), dt)
			if _hero_dist() < 1.15 + reach():
				_attack()
				_next = RETREAT
			elif _t > 3.5 or _lost():
				_go(RETREAT, 1.2)
		ATTACK:
			_attacking(dt)
		RETREAT:                                    # hops backwards, its face to the hero
			if _hopping(dt):
				return
			var out := _flat(global_position - hero.global_position).normalized().rotated(Vector3.UP, _side * 0.3)
			if _hero_dist() > float(b.get("retreat", 4.0)) + 1.0 or _t > maxf(_for, 1.8) or not (_hop(out, 2.1) or _hop(out.rotated(Vector3.UP, -_side * 1.1), 2.1)):
				_go(CIRCLE, _r(b.circle_time))
				_side = -_side
		WINDUP:
			_stop(dt)
			_face(hero.global_position, dt, 200)
			_clip(b.windup_clip, 0.1, 2.4 if b.windup_clip == "idle" else 1.3)
			if _hero_dist() < _swipe_range(float(b.charge_from[0]) * 0.5) and _t > 0.4:
				_attack()
				_next = REST
			elif _t > _for:
				if _hero_dist() > float(b.charge_from[1]) + 3.0:
					_run(hero.global_position, float(info.run_speed) * 0.7, dt)
					if _t > _for + 4.0 or _lost():
						_go(RETURN)
				else:
					_go(CHARGE, 5.0)
					_dir = _flat(hero.global_position - global_position).normalized()
					_voice("attack")
		CHARGE:
			_charge(dt)
		STUN, STAGGER:
			_slide(dt)
			if state == STUN and hero and _t > 0.5:     # reels away from the trunk, back to the hero
				_face(hero.global_position, dt, 130)
			if _t > _for:
				open_t = 0.0
				if look.player.assigned_animation in ["attack", "death"]:
					_set_rate(1.0)
					_rolled = false
					_clip_n += 1
					look.player.play("idle", 0.3)
				_after_stagger()
		REST:
			_stop(dt)
			_clip("idle", 0.25)
			_face(hero.global_position, dt, 90 if style == "heavy" else 280)
			if _t > _for:
				if _lost():
					_go(RETURN)
				else:
					_go(WINDUP, b.windup) if style == "charge" else _go(CHASE)
		ROAR:
			_stop(dt)
			_face(hero.global_position, dt, 160)
			if _t > _clip_len("roar"):
				_go(CHASE)
		CHASE:
			_run(hero.global_position, float(info.run_speed) * float(b.get("chase_speed", 1.0)), dt)
			if _lost():
				_go(RETURN)
			elif _hero_dist() < _swipe_range(float(b.get("swipe_from", 2.0))):
				_swipes = _rng.randi_range(int(b.swipes[0]), int(b.swipes[1]))
				_attack()
				_next = REST
			elif _roar_t > float(b.roar.every):
				_start_roar()
		RETURN:
			_run(home, float(info.run_speed) * 0.5, dt)
			if _flat(home - global_position).length() < 1.5 or _t > 20.0:
				hp = hp_max
				_bites_left = 1
				_pause()
			elif _t > 1.5:
				_sense(near, d)


func _hero_dist() -> float:
	return _flat(hero.global_position - global_position).length() if hero else 999.0


## She got away: too far, too far from home, or on the bridge.
func _lost() -> bool:
	return hero == null or not hero.alive or _hero_dist() > float(b.get("give_up", 24)) or hero.global_position.z < min_z - 0.5 \
		or _flat(home - global_position).length() > float(zone.leash) * 1.25


func _sense(near: Hero, d: float) -> void:
	if near == null or peaceful() or near.global_position.z < min_z:
		return
	var sight := float(info.sight_m) * float(b.notice)
	if near.sneaking():
		sight *= 0.65                       # standing or sneaking
	var ahead := global_basis.z.dot(_flat(near.global_position - global_position).normalized())
	if ahead < -0.2:
		sight *= 0.75
	if d > sight:
		return
	hero = near
	match style:
		"skittish":
			if d < float(info.sight_m) * float(b.flee_at):
				_flee()
			else:
				_stop(0.016)
				_clip("idle", 0.2)
				_go(ALERT)
		"curl_up":
			_clip("idle", 0.2)
			_go(CURL)
		_:
			_go(ALERT)
			_clip("idle", 0.2)
			_voice("alert")
			if b.has("howl") and _rng.randf() < float(b.howl.chance):
				Sfx.play_at("wolf_howl", global_position, 0.0)
			if zone.get("pack"):
				for o: Beast in get_tree().get_nodes_in_group("beasts"):
					if o != self and o.zone.get("pack") == zone.pack and o.state in [WANDER, RETURN]:
						o.hero = o._share(near)
						o._go(ALERT)


## A pack divides itself between two heroes who stand together.
func _share(first: Hero) -> Hero:
	if not paired or nid % 2 == 0:
		return first
	for h: Hero in get_tree().get_nodes_in_group("heroes"):
		if h != first and h.alive and h.global_position.distance_to(first.global_position) < float(Net.coop_data().pair.split) and h.global_position.z > min_z:
			return h
	return first


## With two players a pack stands around its prey instead of in one bunch: every beast has its own part of the circle.
func _slot(a: float) -> float:
	var all := []
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if o.hero == hero and o.b_name == b_name and o.state in [CIRCLE, LUNGE, ATTACK, RETREAT]:
			all.append(o)
	if all.size() < 2 or all[0] == self:
		return a
	all.sort_custom(func(x, y): return x.nid < y.nid)
	var i := all.find(self)
	if i == 0:
		return a
	var lead := _flat(all[0].global_position - hero.global_position)
	return atan2(lead.x, lead.z) + TAU * i / all.size()


func _wander(dt: float) -> void:
	if _goal == Vector3.INF:
		_stop(dt)
		if b_name == "still":                  # stone does not go for a walk
			return
		if peaceful():
			var near := Hero.nearest(get_tree(), global_position)
			if near and near.global_position.distance_to(global_position) < float(b.step_aside):
				_for = 0.0
		if _t > _for:
			var w: Array = zone.wander
			_goal = LevelBuilder.v3(w[_rng.randi() % w.size()])
			_t = 0.0
		return
	_run(_goal, float(info.walk_speed) * (1.6 if kind == "hedgehog" else 1.0), dt)
	if _flat(_goal - global_position).length() < 0.6 or _t > 16.0 or _blocked > 1.5:
		_pause()


func _flee() -> void:
	if not zone.has("flee_to"):
		_go(CIRCLE, 1.0)
		return
	_go(FLEE)
	_calm = 0.0
	_voice("alert")
	var from := hero.global_position if hero else global_position
	var best := -1.0
	for q in zone.flee_to:
		var p := LevelBuilder.v3(q)
		var to := _flat(p - global_position)
		# far from her, and not through her
		var score := _flat(p - from).length() - 6.0 * maxf(0.0, to.normalized().dot(_flat(from - global_position).normalized()))
		if score > best:
			best = score
			_goal = p
	var al: Dictionary = b.get("alarm", {})
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if al and o != self and o.kind in al.kinds and o.state == WANDER and o.global_position.distance_to(global_position) < float(al.radius):
			o.hero = hero
			o._go(ALERT)


func _run_away(dt: float) -> void:
	var hd := _hero_dist()
	if _flat(_goal - global_position).length() < 1.0:
		_stop(dt)
		_clip("idle", 0.2)
		if hd < 6.0 and _t > 0.6:
			_flee()
	else:
		_run(_goal, float(info.run_speed) * float(b.flee_speed), dt)
	if hd > float(b.get("calm_distance", 12)):
		_calm += dt
		if _calm > float(b.get("calm_after", 6)):
			_go(RETURN)
	else:
		_calm = 0.0
	if hd < float(b.cornered.distance) and _blocked > float(b.cornered.blocked_for) and _bites_left > 0:
		_bites_left -= 1
		_attack()
		_next = FLEE


func _circle(dt: float) -> void:
	if _lost():
		_go(RETURN)
		return
	if _hopping(dt):
		return
	var to := _flat(global_position - hero.global_position)
	var r: float = (float(b.circle_radius[0]) + float(b.circle_radius[1])) * 0.5
	var now := atan2(to.x, to.z)
	var a := now + _side * 0.55
	if paired:
		a = _slot(a)
	var turn := wrapf(a - now, -PI, PI)
	if to.length() > r + 2.5 or absf(turn) > 1.2:
		var goal := hero.global_position + Vector3(sin(a), 0, cos(a)) * r
		_run(goal, float(info.run_speed) * (0.95 if to.length() > r + 5.0 else float(b.circle_speed)), dt)
	elif _prowl(to, r, turn, dt):
		return
	if _blocked > 0.5:
		_side = -_side
		_blocked = 0.0
	if _t > _for and to.length() < float(b.lunge_from) + 3.0:
		var busy := 0
		for o: Beast in get_tree().get_nodes_in_group("beasts"):
			if o != self and o.hero == hero and o.state in [LUNGE, ATTACK] and o.b_name == b_name:
				busy += 1
		if busy < maxi(int(b.max_attackers), int(Net.coop_data().pair.attackers) if paired else 0):
			_go(LUNGE)
			_voice("attack")
		else:
			_go(CIRCLE, _r(b.circle_time) * 0.6)


## Close enough: it creeps sideways with its face to the hero, so that the star can be aimed at, and now and then hops aside. True: it hops.
func _prowl(to: Vector3, r: float, turn: float, dt: float) -> bool:
	var d := maxf(to.length(), 0.01)
	var out := to / d
	var along := Vector3(out.z, 0, -out.x) * (signf(turn) if absf(turn) > 0.12 else 0.0)
	_hop_in -= dt
	if _aimed_at():                              # whoever has it in the sights gets a moment to shoot
		_hop_in = maxf(_hop_in, 0.45)
	if _hop_in <= 0.0:
		_hop_in = _rng.randf_range(1.5, 3.0) * Game.shared("calm")
		if _hop((along if along != Vector3.ZERO else Vector3(out.z, 0, -out.x) * _side) + out * clampf((r - d) * 0.5, -0.5, 0.9), 1.9):
			return true
		_side = -_side
	var walk := float(info.walk_speed) * 1.45
	var v := along * walk + out * clampf(r - d, -1.0, 1.0) * walk + _apart() * 1.5
	if global_position.z < min_z + 1.0 and v.z < 0.0:
		v.z = 0.3
	_stuck(v.length(), dt)
	_vel = _vel.move_toward(v, dt * 9.0)
	_face(hero.global_position + along * d * 0.3, dt, 320)
	if _vel.length() > 0.3:
		_clip("walk", 0.2, clampf(_vel.length() / float(info.walk_speed), 0.6, 2.0))
	else:
		_clip("idle", 0.25)
	return false


## Easy and normal: somebody looks through the sights right at it.
func _aimed_at() -> bool:
	if focused:
		return true
	var h := hero as HeroSelena
	if h == null or not h.aiming or h.camera == null or Game.shared("calm") < 1.0:
		return false
	return (global_position + Vector3.UP * 0.5 - h.camera.global_position).normalized().dot(-h.camera.global_basis.z) > 0.985


## A jump back or aside with the face to the hero. False: there is a trunk or no ground.
func _hop(dir: Vector3, metres: float) -> bool:
	dir = dir.normalized()
	var to := global_position + dir * metres
	if to.z < min_z + 1.0 or not is_on_floor() or test_move(global_transform.translated(Vector3.UP * 0.35), dir * metres):
		return false
	var g := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 1.2, to + Vector3.DOWN * 0.9, Hero.LAYER_WORLD))
	if g.is_empty() or g.normal.y < 0.6:
		return false
	_vy = 2.7
	_hop_t = 2.0 * _vy / 16.0
	_vel = dir * metres / _hop_t
	if look.player.has_animation("jump"):
		_clip("jump", 0.06, _clip_len("jump") / (_hop_t + 0.12), true)
	else:
		_clip("run", 0.08, 0.8)
	return true


func _hopping(dt: float) -> bool:
	if _hop_t < -0.12:
		return false
	_hop_t -= dt
	_face(hero.global_position, dt, 560)
	if _hop_t <= 0.0:
		_slide(dt * 3.0)
	return true


func _attack(clip := "attack") -> void:
	_atk_clip = clip
	_go(ATTACK, _clip_len(clip))
	_clip(clip, 0.08, 1.0, true)
	if kind == "bear":
		_voice("attack")


func _attacking(dt: float) -> void:
	var w: Array = info.clips[_atk_clip].hit_window
	if _t < float(w[0]) and hero:
		_face(hero.global_position, dt, 220 if kind != "bear" else 110)
	_stop(dt)
	if not _hit_done and _t >= float(w[0]) and hero:
		var to := hero.global_position - global_position
		var front := _flat(to).normalized().dot(global_basis.z)
		if _flat(to).length() < 0.95 + reach() + float(info.clips[_atk_clip].get("lunge_m", 0.1)) and front > (0.25 if _atk_clip != "sweep" else -0.35) and absf(to.y) < 1.4 + above():
			_hit_done = true
			_missed = false
			bites += 1
			if not hero.hurt(float(info.damage), global_position, self):
				Sfx.play_at("bite", global_position, 0.0 if kind in ["wolf", "bear", "boar"] else -6.0)
			if state != ATTACK:                  # parried
				return
		elif _t > float(w[1]):
			_hit_done = true
			_missed = true
	if _t > _for:
		_swipes -= 1
		if kind == "bear" and _swipes > 0 and hero and _hero_dist() < 3.2:
			_attack()
		elif hero:
			_go(_next, float(b.get("rest", 1.2)))
		else:
			_go(RETURN)


func _charge(dt: float) -> void:
	var speed := float(info.run_speed) * float(b.charge_speed)
	var want := _flat(hero.global_position - global_position)
	if want.dot(_dir) > 0.0:                 # it hardly turns, and never back
		var a := clampf(_dir.signed_angle_to(want.normalized(), Vector3.UP), -deg_to_rad(b.turn_deg_s) * dt, deg_to_rad(b.turn_deg_s) * dt)
		_dir = _dir.rotated(Vector3.UP, a)
		_goal = Vector3.INF
	elif _goal == Vector3.INF:               # past her: runs on for a while
		_goal = global_position
	_yaw = lerp_angle(_yaw, atan2(_dir.x, _dir.z), 1.0 - exp(-dt * 14.0))
	_vel = _vel.move_toward(_dir * speed, dt * 16.0)
	_clip(b.charge_clip, 0.12, _vel.length() / float(info.clips[b.charge_clip].speed))
	if not _hit_done and want.length() < 0.75 + reach() and want.normalized().dot(_dir) > 0.3:
		_hit_done = true
		bites += 1
		if not hero.hurt(float(info.damage), global_position, self):
			Sfx.play_at("bite", global_position)
		if state != CHARGE:
			return
	if _t > 0.4 and is_on_wall() and get_wall_normal().dot(_dir) < -0.6:
		_vel = -_dir * 1.5
		_clip(b.stun_clip, 0.05, 0.5, true)
		Sfx.play_at("thud", global_position)
		_voice("hurt")
		_next = REST
		_go(STUN, b.stun_on_tree)
	elif _t > _for or (_goal != Vector3.INF and _goal.distance_to(global_position) > float(b.overrun)) or global_position.z < min_z + 1.0:
		_go(REST, b.rest)


func _start_roar() -> void:
	_roar_t = 0.0
	_go(ROAR)
	_clip("roar", 0.15, 1.0, true)
	Sfx.play_at("bear_roar", global_position, 3.0)
	Game.shake = maxf(Game.shake, 0.4)


func _after_stagger() -> void:
	if hero == null:
		hero = Hero.nearest(get_tree(), global_position)
	if hero == null or _lost():
		_go(RETURN)
		return
	match style:
		"skittish", "curl_up":
			_flee()
		"circle_lunge", "hit_and_run":
			_go(CIRCLE, _r(b.circle_time))
		_:
			_go(REST, 0.5)


## The bear opens its chest only in `weak_open` of a clip, everyone else always shows the star.
func _weak_window(dt: float) -> void:
	if peaceful() or not b.get("weak_only_open", false):
		return
	var open := false
	var c := look.player.current_animation
	if c != "" and info.clips[c].has("weak_open"):
		var at := look.player.current_animation_position
		var w: Array = info.clips[c].weak_open
		open = at > float(w[0]) - 0.1 and at < float(w[1]) + 0.15
	open = open or state in [STAGGER, STUN]
	look.weak_glow = move_toward(look.weak_glow, 1.0 if open else 0.0, dt * 7.0)


# ------------------------------------------------------------------ body
static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _clip_len(c: String) -> float:
	return float(info.clips[c].length)


func _clip(c: String, blend := 0.2, speed := 1.0, restart := false) -> void:
	var p := look.player
	if not p.has_animation(c):
		return
	if restart:
		p.stop(true)
	if p.current_animation != c:
		p.play(c, blend)
		_clip_n += 1
		_rolled = false
	_set_rate(speed)


func _set_rate(v: float) -> void:
	_rate = v
	look.player.speed_scale = v * pace


func _face(at: Vector3, dt: float, deg_s: float) -> void:
	var d := _flat(at - global_position)
	if d.length() > 0.1:
		_yaw = rotate_toward(_yaw, atan2(d.x, d.z), deg_to_rad(deg_s) * dt)


func _stop(dt: float) -> void:
	_vel = _vel.move_toward(Vector3.ZERO, dt * 14.0)


func _slide(dt: float) -> void:
	_vel = _vel.move_toward(Vector3.ZERO, dt * 11.0)


## Runs towards a point; blocked by something, it goes sideways around it for a moment.
func _run(to: Vector3, speed: float, dt: float) -> void:
	var d := _flat(to - global_position)
	if d.length() < 0.15:
		_stop(dt)
		return
	d = d.normalized()
	if _dodge > 0.0:
		_dodge -= dt
		d = d.rotated(Vector3.UP, _dodge_dir * 1.25)
	elif is_on_wall():
		var n := _flat(get_wall_normal()).normalized()
		if n.dot(d) < -0.35:
			_dodge = 0.55
			_dodge_dir = signf(n.cross(d).y) if absf(n.cross(d).y) > 0.05 else (1.0 if _rng.randf() < 0.5 else -1.0)
			_dodge_dir = -_dodge_dir if _blocked > 1.0 else _dodge_dir
	_stuck(speed, dt)
	d += _apart()
	if global_position.z < min_z + 1.0 and d.z < 0.0:
		d.z = 0.3
	d = d.normalized()
	_vel = _vel.move_toward(d * speed, dt * maxf(9.0, speed * 4.0))
	if _vel.length() > 0.1:
		_yaw = rotate_toward(_yaw, atan2(_vel.x, _vel.z), deg_to_rad(420) * dt)
	var v := _vel.length()
	var walk := float(info.walk_speed)
	var run := float(info.run_speed)
	if v > (walk + run) * 0.32:
		_clip("run", 0.15, clampf(v / run, 0.55, 2.2))
	else:
		_clip("walk", 0.2, clampf(v / walk, 0.5, 2.6))


## How long something has been in its way.
func _stuck(speed: float, dt: float) -> void:
	if _flat(get_real_velocity()).length() < speed * 0.3 * pace:
		_blocked += dt
	else:
		_blocked = maxf(0.0, _blocked - dt * 2.0)


## Nobody stands inside another.
func _apart() -> Vector3:
	var d := Vector3.ZERO
	for o: Beast in get_tree().get_nodes_in_group("beasts"):
		if o != self:
			var a := _flat(global_position - o.global_position)
			if a.length() < 1.2 and a.length() > 0.01:
				d += a.normalized() * (1.2 - a.length())
	return d


func _gravity(dt: float) -> void:
	if is_on_floor():
		_vy = maxf(_vy, -0.5) if _vy > 0.0 else -0.5
	else:
		_vy -= 16.0 * dt
	if state == DEAD:
		_slide(dt)
		if is_on_floor() and _vel.length() < 0.05:
			return
	velocity = (_vel + Vector3.UP * _vy) * pace
	move_and_slide()
	if global_position.y < -12.0:
		global_position = home + Vector3.UP * 0.3
		_vy = 0.0


# ------------------------------------------------------------------ two players
## [number, life, x, y, z (cm), yaw (deg), state, clip, starts of clips, speed of the clip (%), health (%), flags]
func row(life: int) -> Array:
	var c := look.player.assigned_animation
	var f := int(armor) | int(open_t > 0.0) << 1 | int(burn_t > 0.0) << 2 | int(_rolled) << 3 | int(look.weak_glow > 0.5) << 4 | int(hero is HeroLeo) << 5 \
		| int(hero != null) << 6 | int(_asleep) << 7 | _more() << 8
	return [nid, life, roundi(global_position.x * 100), roundi(global_position.y * 100), roundi(global_position.z * 100), roundi(rad_to_deg(wrapf(_yaw, -PI, PI))),
		state, info.clips.keys().find(c), _clip_n % 1000, roundi(_rate * pace * 100), roundi(hp / hp_max * 100), f]


## Eight more flags for kinds with more to show: hidden, stone, the phase and the plates of a boss.
func _more() -> int:
	return 0


func _show_more(_v: int, _dt: float) -> void:
	pass


func net_row(ms: int, r: Array) -> void:
	var d := {"p": Vector3(r[2], r[3], r[4]) * 0.01, "yaw": deg_to_rad(r[5]), "state": int(r[6]), "clip": int(r[7]), "n": int(r[8]), "rate": r[9] * 0.01, "hp": r[10] * 0.01, "f": int(r[11])}
	if not track.empty() and ms - track.last_ms() > 260:       # it stood still and nothing was sent: it did not glide all that time
		var hold := track.last().duplicate()
		track.add(ms - 100, hold)
	track.add(ms, d)


func set_remote(v: bool) -> void:
	if v == remote:
		return
	remote = v
	focused = false
	if v:
		track.clear()
		_shown_n = -1
		return
	# the partner has left the level: this side thinks on from what was seen last
	if state == DEAD:
		return
	hp *= hp_max
	_vel = Vector3.ZERO
	_vy = 0.0
	_yaw = rotation.y
	_rolled = false
	_goal = Vector3.INF
	if state in FIGHT or state in [STAGGER, STUN, ALERT] and not peaceful():
		open_t = 0.0
		hero = Hero.nearest(get_tree(), global_position)
		_after_stagger()
	else:
		_pause()


## The picture of a beast that the partner's computer moves.
func _follow(dt: float) -> void:
	var d := track.at(Net.play_ms())
	if d.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var far := cam != null and cam.global_position.distance_to(d.p) > SLEEP_AT + 12.0
	if far != _asleep:
		_asleep = far
		model.visible = not far
		look.player.active = not far
	var was := global_position
	global_position = d.p
	_vel = _vel.lerp((global_position - was) / maxf(dt, 0.001), 0.2)
	_yaw = d.yaw
	rotation.y = _yaw
	state = clampi(d.state, WANDER, STAGGER)
	hp = d.hp
	var f: int = d.f
	armor = bool(f & 1) and not peaceful()
	open_t = 1.0 if f & 2 else 0.0
	if f & 4 and burn_t <= 0.0:
		ignite(1.0)
	elif not f & 4 and _fire_fx:
		burn_t = 0.0
		_fire_fx.queue_free()
		_fire_fx = null
	if not peaceful():
		look.weak_glow = move_toward(look.weak_glow, 1.0 if f & 16 else 0.0, dt * 7.0)
	_show_more(f >> 8, dt)
	hero = null
	if f & 64:
		for h: Hero in get_tree().get_nodes_in_group("heroes"):
			if (h is HeroLeo) == bool(f & 32):
				hero = h
	var names: Array = info.clips.keys()
	if d.n != _shown_n and d.clip >= 0 and d.clip < names.size():
		_shown_n = d.n
		_clip(names[d.clip], 0.12, d.rate, true)
		_on_clip(names[d.clip])
		if f & 8:
			_roll_over()
	if not _rolled:
		_set_rate(d.rate)


## Sounds that go with what is seen.
func _on_clip(c: String) -> void:
	match c:
		"roar":
			Sfx.play_at("bear_roar", global_position, 3.0)
			Game.shake = maxf(Game.shake, 0.4)
		"attack":
			_voice("attack")
		"hurt":
			_voice("hurt")


# ------------------------------------------------------------------ voice
func _voice(what: String) -> void:
	if _voice_t > 0.0 and what == "alert":
		return
	_voice_t = 4.0
	var pitch := {"hare": 1.0, "squirrel": 1.35, "hedgehog": 0.75}.get(kind, 1.0) as float
	var n := "%s_%s" % [kind, "attack" if what == "alert" else what]
	if what == "alert" and kind in ["wolf", "bear"] or not Sfx.streams.has(n):      # one sound for everything
		n = {"wolf": "wolf_growl", "bear": "bear_growl", "hare": "squeak", "squirrel": "squeak", "hedgehog": "squeak"}.get(kind, kind)
		if what in ["hurt", "die"]:
			pitch *= 1.12
	Sfx.play_at(n, global_position, 0.0, pitch)
