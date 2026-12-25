class_name Population
extends Node3D
## Fills a level with Felix, the beasts and the effects from assets/levels/<id>_population.json.
##   var level := LevelBuilder.build("outside")
##   add_child(level)
##   LevelBuilder.apply_preset(level, "night")
##   var pop := Population.add_to(level)                 # effects of the props and of the level
##   pop.apply_preset("night")                           # after every LevelBuilder.apply_preset
##   pop.spawn_all()                                     # a still picture: Felix at his post, every beast at its place
## A game calls spawn_beast(zone, i) and place_felix(post) itself and lets its AI read pop.data and Population.behaviour(name).
## Beasts and Felix are only placed here, nobody thinks or walks.

const FILE := "res://assets/levels/%s_population.json"
const BEHAVIOURS := "res://assets/data/behaviours.json"

static var _behaviours := {}

var data := {}
var level: Node3D
var preset := "night"
var felix: Node3D
var beasts: Array[Node3D] = []
var _flicker: Array[Light3D] = []
var _t := 0.0


static func load_data(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FILE % id))


static func behaviour(n: String) -> Dictionary:
	if _behaviours.is_empty():
		_behaviours = JSON.parse_string(FileAccess.get_file_as_string(BEHAVIOURS)).behaviours
	return _behaviours[n]


static func add_to(lv: Node3D) -> Population:
	var p := Population.new()
	p.name = "Population"
	p.level = lv
	p.data = load_data(lv.get_meta("layout").id)
	lv.add_child(p)
	p._attach_to_props()
	p._level_fx()
	for l: Light3D in lv.find_children("LIGHT_D_*", "Light3D", true, false):
		if l.get_meta("class", "") == "fire":
			p._flicker.append(l)
	p.apply_preset(lv.get_meta("preset", "night"))
	return p


# ------------------------------------------------------------------ effects
## Effects that come with a prop: they hang on its instance. FXL_* goes out with the lamp (LevelBuilder.set_node_lit).
func _attach_to_props() -> void:
	var by := {}
	for a in Effects.data().attach:
		by.get_or_add(a.asset, []).append(a)
	for g in ["Structure", "Props"]:
		for n: Node3D in level.get_node(g).get_children():
			for a in by.get(n.get_meta("asset", ""), []):
				if a.get("lamp", false) and n.find_children("LIGHT_*", "Light3D", true, false).is_empty():
					continue
				var o: Dictionary = a.duplicate()
				var f := Effects.make(a.kind, o)
				f.name = ("FXL_" if a.get("lit", false) else "FX_") + a.kind
				f.position = Vector3(a.at[0], a.at[1], a.at[2])
				n.add_child(f, true)
				if a.get("lit", false):
					f.visible = n.get_meta("lit", true)


func _level_fx() -> void:
	for f in data.fx:
		var o: Dictionary = f.duplicate()
		o["amount"] = _peak(f)
		var n := Effects.make(f.kind, o)
		n.name = f.name
		n.set_meta("data", f)
		if f.has("points"):                       # the points are world coordinates
			n.position = Vector3.ZERO
		else:
			n.position = LevelBuilder.v3(f.pos)
		n.rotation.y = deg_to_rad(f.get("yaw", 0.0))
		add_child(n)


static func _peak(f: Dictionary) -> float:
	var a: Variant = f.get("amount", 1.0)
	return a.values().max() if a is Dictionary else a


func apply_preset(p: String) -> void:
	preset = p
	for n in get_children():
		if n.has_meta("data") and n.has_meta("fx"):
			var f: Dictionary = n.get_meta("data")
			var a: Variant = f.get("amount", 1.0)
			Effects.set_amount(n, (a.get(p, 1.0) if a is Dictionary else a) / maxf(_peak(f), 0.001))
	if not beasts.is_empty():
		spawn_all()


## Effects of an event ("station:INT_station_anvil", "beast_killed", ...). `at` replaces the place from the file.
func trigger(event: String, at := Vector3.INF, o := {}) -> void:
	for t in data.triggers:
		if t.on != event:
			continue
		if t.kind == "room_lights_up":
			Effects.light_sweep(level, [t.group])
			continue
		if not Effects.data().kinds[t.kind].get("one_shot", false):
			push_error("%s glows until it is picked up, call drop()" % event)
			continue
		var k: Dictionary = t.duplicate()
		k.merge(o, true)
		for i in int(t.get("times", 1)):
			if i > 0:
				await get_tree().create_timer(t.get("every", 0.5)).timeout
			Effects.burst(self, t.kind, LevelBuilder.v3(t.pos) if at == Vector3.INF else at, k)


## The glow of a trophy from loot.json on the ground ("cache" = everything lost at death). Free the node when it is picked up.
func drop(item: String, at: Vector3) -> Node3D:
	var loot := Effects.loot()
	var c: Array = loot.death.cache_color if item == "cache" else loot.trophies[item].color
	return Effects.burst(self, "trophy_glow", at, {"color": c, "scale": 2.0 if item == "cache" else 1.0})


func _process(dt: float) -> void:
	_t += dt
	var f: Dictionary = Effects.data().flicker
	for i in _flicker.size():
		var l := _flicker[i]
		if is_instance_valid(l) and l.is_visible_in_tree():
			var x := _t * float(f.speed) + i * 17.3
			l.light_energy = float(l.get_meta("energy", l.light_energy)) * (1.0 + float(f.depth) * (sin(x) * 0.45 + sin(x * 2.3 + 1.0) * 0.35 + sin(x * 4.1) * 0.2))


# ------------------------------------------------------------------ actors
func post(n: String) -> Dictionary:
	for a in data.actors:
		if a.name == n:
			return a
	return {}


## Felix at a post; there is one Felix, so he leaves the old one.
func place_felix(n: String) -> Node3D:
	if not felix:
		felix = CreatureVisuals.spawn("felix")
		felix.name = "Felix"
		add_child(felix)
	var a := post(n)
	_stand(felix, LevelBuilder.v3(a.pos), a.yaw)
	_play(felix, a.clip, 0.35)
	return felix


## Who lives at this place of a zone now: by night the cursed one, by day the animal.
func who_at(zone: Dictionary, i: int) -> String:
	return CreatureVisuals.by_day(zone.who, i + int(str(zone.name).get_slice("_", str(zone.name).get_slice_count("_") - 1))) if preset == "dawn" else str(zone.who)


func spawn_beast(zone: Dictionary, i: int) -> Node3D:
	var dawn := preset == "dawn"
	var c: float = zone.dawn.curse if dawn else zone.curse
	var b := CreatureVisuals.spawn(who_at(zone, i), c)
	b.name = "%s_%d" % [zone.name, i + 1]
	b.set_meta("zone", zone)
	add_child(b)
	_stand(b, LevelBuilder.v3(zone.members[i].pos), zone.members[i].yaw)
	if c > 0.0:
		var s: Dictionary = CreatureVisuals.data(zone.who)
		for k in zone.fx:
			var h: float = s.shoulder_m
			var f := Effects.make(k, {"amount": c, "scale": clampf(h / 0.9, 0.35, 1.5)})
			f.position = Vector3(0, h * 0.95, 0)
			b.add_child(f)
	beasts.append(b)
	return b


## A still picture for screenshots: the clips are paused.
func spawn_all() -> void:
	for b in beasts:
		remove_child(b)
		b.queue_free()
	beasts.clear()
	for a in data.actors:
		if preset in a.get("preview", []):
			place_felix(a.name)
			_play(felix, a.clip, 0.35, true)
			break
	for z in data.get("zones", []):
		var clips: Array = ["eat", "idle", "walk"] if preset == "dawn" else {"bear": ["roar"], "wolf": ["walk", "idle", "walk"], "fox": ["walk", "idle"], "boar": ["idle"]}.get(z.who, ["idle"])
		for i in int(z.count):
			_play(spawn_beast(z, i), clips[i % clips.size()], 0.45 if z.who == "bear" and preset != "dawn" else 0.2 + 0.27 * i, true)


func _stand(n: Node3D, p: Vector3, yaw: float) -> void:
	n.position = p
	n.rotation.y = deg_to_rad(yaw)


func _play(n: Node3D, clip: String, at: float, still := false) -> void:
	var p := CreatureVisuals.of(n).player
	if p.has_animation(clip):
		p.play(clip)
		p.seek(at * p.get_animation(clip).length, true)
		if still:
			p.pause()
