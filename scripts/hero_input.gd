class_name HeroInput
extends Node
## What a hero wants to do. The body (hero.gd) reads only this, so a second hero gets another source: a second gamepad, a network
## peer, or the autotest. Holds are plain fields; presses are queued with press() and read once with take().

var move := Vector2.ZERO            ## x right, y forward, length up to 1
var look := Vector2.ZERO            ## radians since the last frame, x right, y up; the hero clears it
var aim := false
var sprint := false
var device := "mouse"               ## mouse | pad | touch: the aim assist is for the last two
var enabled := true
var _pressed := {}


func press(a: String) -> void:
	_pressed[a] = true


func take(a: String) -> bool:
	return _pressed.erase(a)


func clear() -> void:
	move = Vector2.ZERO
	look = Vector2.ZERO
	aim = false
	sprint = false
	_pressed.clear()


## Called by the hero once per frame with the real (not slowed) time.
func poll(_dt: float) -> void:
	pass
