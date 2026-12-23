class_name HeroInputLocal
extends HeroInput
## Keyboard and mouse, gamepad, touch (ui/touch_controls.gd writes into `touch_*`) and the gyroscope.

const MOUSE := 0.0022
const PAD := Vector2(3.0, 2.0)      ## rad/s at full tilt
const ACTIONS := ["jump", "fire", "shove", "interact", "ammo_next", "ammo_prev", "ammo_1", "ammo_2", "ammo_3", "ammo_4", "heavy", "dodge", "drink", "throw", "potion_next", "potion_prev", "mark"]

var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO      ## pixels since the last frame
var touch_aim := false
var _mouse := Vector2.ZERO
var _sprint_latch := false


func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += e.relative
	elif e is InputEventMouseButton and (Game.touch or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return                              # the click that catches the pointer, or an emulated one
	for a in ACTIONS:
		if e.is_action_pressed(a):
			press(a)


func poll(dt: float) -> void:
	device = Game.last_device
	if not enabled:
		clear()
		_mouse = Vector2.ZERO
		touch_look = Vector2.ZERO
		return
	var pad := device == "pad"
	move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if touch_move != Vector2.ZERO:
		move = touch_move
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	aim = touch_aim or (Input.is_action_pressed("aim") and (captured or pad))
	if Input.is_action_just_pressed("sprint") and pad:
		_sprint_latch = not _sprint_latch
	if move.length() < 0.3:
		_sprint_latch = false
	sprint = (Input.is_action_pressed("sprint") and not pad) or _sprint_latch or touch_move.length() > 0.98
	var k: float = Game.settings.sens
	var y := -1.0 if Game.settings.invert_y else 1.0
	look = Vector2(_mouse.x, -_mouse.y * y) * MOUSE * k
	_mouse = Vector2.ZERO
	var r := Input.get_vector("look_left", "look_right", "look_down", "look_up")
	r = r * r.length()                      # fine near the middle
	look += Vector2(r.x * PAD.x, r.y * PAD.y * y) * k * dt
	look += Vector2(touch_look.x, -touch_look.y * y) * 0.0052 * k
	touch_look = Vector2.ZERO
	if aim and Game.settings.gyro and Game.touch:
		var g := Input.get_gyroscope()      # rad/s in screen axes
		if g.length() < 12.0:
			look += Vector2(-g.y, g.x) * dt * float(Game.settings.gyro_sens)
