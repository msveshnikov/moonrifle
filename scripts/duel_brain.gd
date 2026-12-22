extends RefCounted
## A simple swordsman for the tests: walks up, strikes, parries what comes. Drives HeroInput like a player does.

var hero: HeroLeo
var bot: HeroInput
var parry := true
var heavy := false                         ## opens with the heavy blow
var _block := 0.0


func step(b: Beast, dt: float) -> void:
	var d := b.global_position - hero.global_position
	d.y = 0.0
	var dist := d.length() - b.reach()
	hero.cam_yaw = lerp_angle(hero.cam_yaw, atan2(-d.x, -d.z), 0.3)
	_block -= dt
	var bite := false
	if parry and b.state == Beast.ATTACK and not b._hit_done:
		var left := float(b.info.clips.attack.hit_window[0]) - b._t
		bite = left < 0.13 and left > -0.1
	elif parry and b.state == Beast.CHARGE and not b._hit_done:
		bite = d.length() < 0.75 + b.reach() + float(b._vel.length()) * 0.12
	if bite and _block <= 0.0:
		_block = 0.24
	bot.aim = _block > 0.0
	bot.move = Vector2.ZERO
	bot.sprint = false
	if _block > 0.0:
		return
	if dist > 2.3:
		bot.move = Vector2(0, 1)
		bot.sprint = dist > 3.0
		if dist < 4.6 and hero._speed > 5.0:
			bot.press("fire")
	elif hero.act == "" or hero.attacking() or hero.act == "parry":
		if b.kind == "hedgehog" or (heavy and b.open_t <= 0.0):
			bot.press("heavy")
		else:
			bot.press("fire")
