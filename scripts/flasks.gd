class_name Flasks
extends Node
## Potions out of the bag: drinking, the flight of a thrown one, and those that lie on the ground.
## In a pair the one who should catch it decides whether it hit, and Selena's side decides who picks a lying one up. See docs/protocol.md.

var world: Node3D
var coop: Coop
var list := {}                             ## id -> {item, level, pos, node, sure}: lies on the ground
var _n := 0
var _air := []                             ## {id, item, from, to, t, time, node, mine}
var _pending := {}                         ## my throws the partner has not judged yet
var _full_t := 0.0


func _init(w: Node3D, c: Coop) -> void:
	world = w
	coop = c


func clear() -> void:
	for f in _air:
		if is_instance_valid(f.node):
			f.node.queue_free()
	for id in list:
		_unshow(list[id])
	_air.clear()
	_pending.clear()
	list.clear()


static func cfg() -> Dictionary:
	return Net.coop_data().throw


# ------------------------------------------------------------------ the hero of this screen
func drink() -> void:
	var h: Hero = world.hero
	var k := Game.potion()
	if k == "":
		Sfx.play("error", -8.0)
		world.ui.toast(Tx.t("no_potions"), UiKit.DIM)
		return
	if h._hold > 0.0 or (h is HeroLeo and h.act != "" and h.act != "block"):
		return
	if k == "potion_heal" and h.health >= h.max_health - 1.0:
		world.ui.toast(Tx.t("healthy"), UiKit.DIM)
		return
	Game.take(k, 1)
	h.gesture("drink")
	Sfx.play_at("potion_drink", h.global_position)
	await get_tree().create_timer(0.35, false).timeout
	if is_instance_valid(h) and h.alive and h == world.hero:
		h.enchant(k)
		world.ui.toast(Tx.t("drunk_" + k), Game.item_color(k).lerp(Color.WHITE, 0.4))


func throw() -> void:
	var h: Hero = world.hero
	var k := Game.potion()
	if k == "":
		Sfx.play("error", -8.0)
		world.ui.toast(Tx.t("no_potions"), UiKit.DIM)
		return
	if h._hold > 0.0 or (h is HeroLeo and h.act != "" and h.act != "block"):
		return
	Game.take(k, 1)
	var from := h.global_position + Vector3.UP * 1.55 + h.forward() * 0.35
	var to := _aim(h, from)
	var d := to - h.global_position
	h.gesture("throw")
	if Vector2(d.x, d.z).length() > 0.3:
		h.model.rotation.y = atan2(d.x, d.z)
	_n += 1
	var id := "%s%d" % ["g" if Net.guest else "h", _n]
	Net.send("flask", {"i": id, "o": k, "a": Net.cm(from), "b": Net.cm(to)})
	_fly(id, k, from, to, true)


## To the partner when he is before the hero and near enough, else to the ground ahead.
func _aim(h: Hero, from: Vector3) -> Vector3:
	var c := cfg()
	var p := coop.mate
	if coop.together():
		var d := p.global_position - h.global_position
		var flat := Vector3(d.x, 0, d.z)
		if flat.length() < float(c.reach) and (flat.length() < 1.5 or h.forward().angle_to(flat) < deg_to_rad(c.angle)):
			var ahead := p.global_position + coop.mate_speed() * (_time(flat.length()) + Net.delay_ms() * 0.001 + Net.rtt * 0.0005)
			return ahead + Vector3.UP * (0.3 if p.down else 1.0)
	var to := h.global_position + h.forward() * 6.0
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to + Vector3.UP * 1.0, Hero.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit:
		to = hit.position + hit.normal * 0.4
	return _ground(to)


func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.3, p + Vector3.DOWN * 5.0, Hero.LAYER_WORLD)
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position + Vector3.UP * 0.02 if hit else p


static func _time(metres: float) -> float:
	return float(cfg().base) + metres * float(cfg().per_metre)


# ------------------------------------------------------------------ in the air
func _fly(id: String, k: String, from: Vector3, to: Vector3, mine: bool) -> void:
	var n := Potions.flask(k, 1.25)
	world.level.add_child(n)
	n.global_position = from
	Sfx.play_at("throw", from, -3.0)
	_air.append({"id": id, "item": k, "from": from, "to": to, "t": 0.0, "time": _time(from.distance_to(to)), "node": n, "mine": mine, "level": world.level_id})


func _process(dt: float) -> void:
	if not world.playing or get_tree().paused:
		return
	for f in _air.duplicate():
		f.t += dt
		var k := clampf(f.t / f.time, 0.0, 1.0)
		if is_instance_valid(f.node):
			f.node.global_position = (f.from as Vector3).lerp(f.to, k) + Vector3.UP * sin(k * PI) * float(cfg().arc) * clampf(f.time, 0.3, 1.0)
			f.node.rotation = Vector3(f.t * 9.0, 0, f.t * 4.0)
		if k >= 1.0:
			_air.erase(f)
			if is_instance_valid(f.node):
				f.node.queue_free()
			_landed(f)
	_full_t -= dt
	if world.hero and world.hero.alive and not world.busy:
		_look_down()


func _landed(f: Dictionary) -> void:
	if f.level != world.level_id:
		return
	if f.mine and Net.paired_up() and coop.mate and not coop.mate.away:
		_pending[f.id] = f
		return                                    # he says whether it hit: "caught" or "lies"
	var h: Hero = world.hero
	if not f.mine and h and h.global_position.distance_to(_feet(f.to)) < float(cfg().catch) and (h.alive or h.down):
		Net.send("caught", {"i": f.id, "o": f.item})
		catch(f.item)
		return
	var p := _ground(f.to)
	if Net.paired_up():
		Net.send("lies", {"i": f.id, "o": f.item, "p": Net.cm(p), "l": Game.LEVELS.find(world.level_id)})
	lie(f.id, f.item, p, world.level_id)


static func _feet(p: Vector3) -> Vector3:
	return p + Vector3.DOWN * 0.9


## The potion of the partner works at once. A healing one also raises the fallen.
func catch(k: String) -> void:
	var h: Hero = world.hero
	if h.down and k == "potion_heal":
		coop.raised()
	elif not h.alive:
		return
	Sfx.play_at("potion_break", h.global_position, -2.0)
	h.enchant(k)
	world.ui.toast(Tx.t("caught", [Game.item_name(k)]), Game.item_color(k).lerp(Color.WHITE, 0.4))


# ------------------------------------------------------------------ on the ground
func lie(id: String, k: String, p: Vector3, lv: String) -> void:
	if list.has(id) or list.size() > 60:
		return
	list[id] = {"item": k, "pos": p, "level": lv, "node": null, "asked": false}
	Sfx.play_at("potion_lands", p, -4.0)
	if lv == world.level_id:
		_show(list[id])


func _show(f: Dictionary) -> void:
	if not world.level or is_instance_valid(f.node):
		return
	f.node = Potions.flask(f.item, 1.3)
	world.level.add_child(f.node)
	f.node.global_position = f.pos
	f.node.rotation.z = 0.5


func _unshow(f: Dictionary) -> void:
	if is_instance_valid(f.node):
		f.node.queue_free()
	f.node = null


func level_built() -> void:
	for f in _air:                                # the hero went through a door under a flying one
		if f.mine and Net.paired_up():
			_pending[f.id] = f
		else:
			if Net.paired_up():
				Net.send("lies", {"i": f.id, "o": f.item, "p": Net.cm(_feet(f.to)), "l": Game.LEVELS.find(f.level)})
			lie(f.id, f.item, _feet(f.to), f.level)
	_air.clear()
	for id in list:
		list[id].node = null
		if list[id].level == world.level_id:
			_show(list[id])


func _look_down() -> void:
	for id in list.keys():
		var f: Dictionary = list[id]
		if f.level != world.level_id or f.asked or world.hero.global_position.distance_to(f.pos) > float(cfg().pick):
			continue
		if Game.count(f.item) >= Game.potion_max(f.item):
			if _full_t <= 0.0:
				_full_t = 4.0
				world.ui.toast(Tx.t("full"), UiKit.DIM)
			continue
		if Net.guest and Net.paired_up():
			f.asked = true                        # Selena's side says whose it is
			Net.send("take", {"i": id})
			continue
		taken(id, true)
		if Net.paired_up():
			Net.send("taken", {"i": id, "g": false})


func taken(id: String, by_me: bool) -> void:
	if not list.has(id):
		return
	var f: Dictionary = list[id]
	list.erase(id)
	_unshow(f)
	if by_me:
		Game.give(f.item, 1)
		world.ui.item_toast(f.item, 1)
		Sfx.play("pickup", -4.0)


## The pair is over: nobody has to be asked any more.
func alone() -> void:
	for id in list:
		list[id].asked = false
	for id in _pending:
		var f: Dictionary = _pending[id]
		lie(id, f.item, _feet(f.to), f.level)
	_pending.clear()


# ------------------------------------------------------------------ messages, checked by coop.gd for their shape
func got(k: String, d: Dictionary) -> void:
	var id := str(d.get("i", "")).left(8)
	if id == "":
		return
	var item: String = d.o if d.get("o") is String and d.o in Potions.IDS else ""
	match k:
		"flask":
			var a: Variant = Net.vec(d.get("a"))
			var b: Variant = Net.vec(d.get("b"))
			if item == "" or a == null or b == null or a.distance_to(b) > float(cfg().reach) + 8.0 or _air.size() > 12:
				return
			if coop.mate and not coop.mate.away and world.level:
				_fly(id, item, a, b, false)
			else:                                     # nobody is there to catch it
				Net.send("lies", {"i": id, "o": item, "p": Net.cm(b), "l": Game.LEVELS.find(coop.their_level)})
				lie(id, item, b, coop.their_level)
		"caught":
			_pending.erase(id)
			Sfx.play_at("potion_break", coop.mate.global_position, -2.0)
		"lies":
			_pending.erase(id)
			var p: Variant = Net.vec(d.get("p"))
			var l := int(Net.num(d, "l", 0, Game.LEVELS.size() - 1))
			if item != "" and p != null:
				lie(id, item, p, Game.LEVELS[l])
		"take":
			if not Net.guest:
				Net.send("taken", {"i": id, "g": list.has(id)})
				taken(id, false)
		"taken":
			if Net.guest:
				taken(id, d.get("g") == true)
