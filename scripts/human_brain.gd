extends "res://scripts/ring_brain.gd"
## The same player with the hands of a person: sees late, overlooks a sign now and then, misjudges the moment, and the rifle is not still.
## `skill` 0 = somebody who plays for the first time, 1 = a good player.

var real: HeroInput                        ## what the hero reads; `bot` is only the wish
var skill := 0.5
var _late := []                            ## wishes on their way to the fingers
var _t := 0.0
var _last := {}


func setup(h: Hero, input: HeroInput) -> void:
	hero = h
	real = input
	bot = HeroInput.new()
	_late.clear()


func delay() -> float:
	return lerpf(0.30, 0.18, skill)


func _sees(s: Strike) -> bool:
	if not s.has_meta("seen"):
		s.set_meta("seen", randf() < lerpf(0.72, 0.95, skill))
	return s.get_meta("seen") and s.t > 0.12


## He knows the rhythm more or less.
func _lead(s: Object) -> float:
	var k: Variant = s.get_meta("lead") if s.has_meta("lead") else null
	var turn: int = s.bites if s is Beast else 0
	if k == null or k[0] != turn:
		k = [turn, delay() + randfn(0.0, lerpf(0.16, 0.07, skill))]
		s.set_meta("lead", k)
	return k[1]


func _look(p: Vector3, _k := 0.5) -> void:
	var w := lerpf(0.022, 0.009, skill)
	var d := (p - hero.camera.global_position).normalized()
	var yaw := atan2(-d.x, -d.z) + w * (sin(_t * 2.1) + 0.6 * sin(_t * 5.3 + 1.0))
	var pitch := asin(clampf(d.y, -1, 1)) + w * 0.7 * (sin(_t * 2.7 + 2.0) + 0.6 * sin(_t * 4.4))
	var k := 1.0 - exp(-hero.get_process_delta_time() / maxf(Engine.time_scale, 0.05) * lerpf(10.0, 20.0, skill))
	hero.cam_yaw = lerp_angle(hero.cam_yaw, yaw, k)
	hero.cam_pitch = lerpf(hero.cam_pitch, pitch, k)


func step(b: Beast, dt: float) -> void:
	var r := dt / maxf(Engine.time_scale, 0.05)
	_t += r
	bot.clear()
	super.step(b, dt)
	_late.append([_t, bot.move, bot.sprint, bot.aim, bot._pressed.keys()])
	while not _late.is_empty() and _late[0][0] <= _t - delay():
		var x: Array = _late.pop_front()
		real.move = x[1]
		real.sprint = x[2]
		real.aim = x[3]
		for a in x[4]:
			if _t - float(_last.get(a, -9.0)) > {"drink": 2.0, "fire": 0.35, "heavy": 0.5, "shove": 0.8}.get(a, 0.2):
				_last[a] = _t
				real.press(a)


func rest() -> void:
	_late.clear()
	real.clear()
