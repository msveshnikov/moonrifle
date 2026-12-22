class_name NetTrack
extends RefCounted
## The way of something on the partner's side: samples with his time stamps, played back a little later (Net.play_ms()) and smoothly.
## A sample is a Dictionary; `p` (Vector3) and the angles named in `turn` are blended, everything else comes from the sample that is due.

const AHEAD := 160.0                       ## ms a body still goes on when nothing new has come

var turn := ["yaw"]
var _s := []                               ## [ms, sample], oldest first


func clear() -> void:
	_s.clear()


func empty() -> bool:
	return _s.is_empty()


func add(ms: int, d: Dictionary) -> void:
	var i := _s.size()
	while i > 0 and _s[i - 1][0] > ms:
		i -= 1
	if i > 0 and _s[i - 1][0] == ms:
		return
	_s.insert(i, [ms, d])
	if _s.size() > 40:
		_s.pop_front()


func last() -> Dictionary:
	return _s[-1][1] if not _s.is_empty() else {}


func last_ms() -> int:
	return _s[-1][0] if not _s.is_empty() else 0


func at(ms: float) -> Dictionary:
	if _s.is_empty():
		return {}
	while _s.size() > 2 and _s[1][0] <= ms:
		_s.pop_front()
	var a: Array = _s[0]
	if _s.size() == 1 or ms <= a[0]:
		return a[1]
	var b: Array = _s[1]
	var k := (ms - float(a[0])) / maxf(1.0, float(b[0]) - float(a[0]))
	var gap := (a[1].p as Vector3).distance_to(b[1].p)
	if gap > 5.0:                              # a jump, not a walk
		return b[1] if k >= 1.0 else a[1]
	if k > 1.0:
		k = 1.0 + minf(AHEAD, ms - b[0]) / maxf(1.0, b[0] - a[0]) if b[0] - a[0] < 300 and gap > 0.02 else 1.0
	var d: Dictionary = (b[1] if k >= 1.0 else a[1]).duplicate()
	d.p = (a[1].p as Vector3).lerp(b[1].p, k)
	if k > 1.0:
		d.p.y = b[1].p.y
	for t in turn:
		d[t] = lerp_angle(a[1][t], b[1][t], minf(k, 1.0))
	return d
