class_name Quests
extends RefCounted
## The story as a chain of small tasks: what to do now, how to do it, how far it is and where. Everything is worked out from Game.s, so
## old saves join in the middle; a finished task is remembered in Game.s.quests and never comes back.
## Texts: q_<id> and q_<id>_how in texts.json. Felix has a line for every step (group `felix` in felix_lines.json).

const ORDER := ["hall", "hunt", "brew", "greenhouse", "lamps", "plants", "charge", "library", "candles", "book", "rune", "ring", "bear",
	"thicket", "beacons2", "roots", "leshy", "observatory", "telescope", "swamp", "beacons3", "bog", "mire", "heart", "beacons4", "graves", "shards", "shooter", "gallery", "mother"]
const BREW := ["moon_tuft", "moon_fang", "moon_any"]      ## claws and crystals are worth more at the rune bench
const FIRST_KILLS := 3
const PAGES := 5                          ## of the book in the library; one more, by another hand, appears after the first ring and is not counted
const SMALL := ["hare", "squirrel", "hedgehog", "fox"]
const GAME := ["hare", "squirrel", "hedgehog", "fox", "wolf", "boar"]
const GAME2 := ["stag", "lynx", "owl", "wolf", "boar"]
const GAME3 := ["drowned", "toad", "crawler", "fox"]
const GAME4 := ["knight", "shade", "owl", "wolf"]
const PARENT := {"bedroom": "hall", "forge": "hall", "greenhouse": "hall", "library": "hall", "outside": "hall", "observatory": "hall", "armory": "hall", "gallery": "hall", "mother": "gallery",
	"potions": "forge", "ring2": "outside", "ring3": "ring2", "ring4": "ring3"}      ## the way from room to room

## Where the way to another floor begins: level -> [floor she is on, floor of the target, point].
const STAIRS := {
	"library": [[0.0, 4.0, Vector3(-5.3, 1.0, -2.4)], [4.0, 0.0, Vector3(-5.6, 5.0, -1.2)]],
	"hall": [[0.0, 4.0, Vector3(8.2, 1.0, -7.6)], [4.0, 0.0, Vector3(3.2, 5.0, -11.8)], [4.0, -2.0, Vector3(3.2, 5.0, -11.8)],
		[0.0, -2.0, Vector3(0, 1.0, -14.8)], [-2.0, 0.0, Vector3(0, 1.0, -14.8)], [-2.0, 4.0, Vector3(0, 1.0, -14.8)]],
}


static func finished(id: String) -> bool:
	return Game.s.quests.has(id)


static func pages_read() -> int:
	return range(PAGES).filter(func(i): return Game.s.pages.has(str(i))).size()


static func _done(id: String) -> bool:
	var s: Dictionary = Game.s
	match id:
		"hall": return s.visited.has("hall") or int(s.trips) > 0
		"hunt": return int(s.kills) >= FIRST_KILLS or Game.door_open("INT_door_greenhouse")
		"brew": return Game.count("essence_moon") >= 3 or Game.door_open("INT_door_greenhouse")
		"greenhouse": return Game.door_open("INT_door_greenhouse")
		"lamps": return Game.lit_count("greenhouse") >= 3
		"plants": return s.stations.has("INT_station_fireflower") and s.stations.has("INT_station_burstpod")
		"charge": return Game.count("ammo_fire") + Game.count("ammo_burst") > 0
		"library": return Game.door_open("INT_door_library")
		"candles": return Game.lit_count("library") >= 4
		"book": return pages_read() >= PAGES
		"rune": return not s.upgrades.is_empty()
		"ring": return s.ring1 or int(s.kills) >= Game.ring_need()
		"bear": return s.ring1 or s.zones_killed.has("ZONE_bear_1")
		"thicket": return s.visited.has("ring2")
		"beacons2", "beacons3", "beacons4":
			var lv := "ring" + id.right(1)
			return Game.cleared(lv) or Beacons.left(lv) == 0
		"roots": return Game.cleared("ring2") or Game.kills_in("ring2") >= Game.ring_need("ring2")
		"leshy": return Game.cleared("ring2") or s.zones_killed.has("ZONE_r2_leshy_1")
		"observatory": return Game.door_open("INT_door_observatory") or s.visited.has("ring3")
		"telescope": return s.stations.has("INT_station_telescope") or s.visited.has("ring3")
		"gallery": return s.visited.has("mother")
		"mother": return Game.cleared("mother")
		"swamp": return s.visited.has("ring3")
		"bog": return Game.cleared("ring3") or Game.kills_in("ring3") >= Game.ring_need("ring3")
		"mire": return Game.cleared("ring3") or s.zones_killed.has("ZONE_r3_mire_1")
		"heart": return s.visited.has("ring4")
		"graves": return Game.cleared("ring4") or Game.kills_in("ring4") >= Game.ring_need("ring4")
		"shards": return Game.cleared("ring4") or Game.door_open("GATE_r4_arena")
		"shooter": return Game.cleared("ring4") or s.zones_killed.has("ZONE_r4_shooter_1")
	return false


## Marks what is done since the last call and returns it.
static func update() -> Array:
	var fresh := []
	for id in ORDER:
		if not finished(id) and _done(id):
			Game.s.quests[id] = true
			fresh.append(id)
	return fresh


static func current() -> String:
	for id in ORDER:
		if not finished(id):
			return id
	return ""


# ------------------------------------------------------------------ the step she is on
## {id, title, how, n, of, felix, target}; target = {level, and one of: door, station, light, beast, cache} or {}.
static func step() -> Dictionary:
	if not Game.s.cache.get("items", {}).is_empty():       # in a pair it may hold only what the other one has lost
		return _make("cache", "hint_cache", {"level": Game.s.cache.get("level", "outside"), "cache": true})
	var id := current()
	var moon := Game.count("essence_moon")
	match id:
		"hall":
			return _make(id, "hint_hunt", {"level": "hall"})
		"hunt":
			return _make(id, "hint_hunt", _prey(SMALL), int(Game.s.kills), FIRST_KILLS)
		"brew":
			return _need({"essence_moon": 3}, _make(id, "hint_cauldron", _station("cauldron"), moon, 3))
		"greenhouse":
			return _need(Game.loot.doors.INT_door_greenhouse, _make(id, "hint_greenhouse_open", {"level": "hall", "door": "INT_door_greenhouse"}))
		"lamps":
			return _make(id, "q_lamps", {"level": "greenhouse", "light": true}, Game.lit_count("greenhouse"), 3)
		"plants":
			var got := int(Game.s.stations.has("INT_station_fireflower")) + int(Game.s.stations.has("INT_station_burstpod"))
			return _make(id, "q_plants", _station("burstpod" if Game.s.stations.has("INT_station_fireflower") else "fireflower"), got, 2)
		"charge":
			return _charge()
		"library":
			return _need(Game.loot.doors.INT_door_library, _make(id, "hint_library_open", {"level": "hall", "door": "INT_door_library"}))
		"candles":
			return _make(id, "q_candles", {"level": "library", "light": true}, Game.lit_count("library"), 4)
		"book":
			return _make(id, "q_book", _station("lectern"), pages_read(), PAGES)
		"rune":
			return _rune()
		"ring":
			return _make(id, "q_ring_pair" if Game.paired else "q_ring", _prey(GAME), int(Game.s.kills), Game.ring_need())
		"bear":
			return _make(id, "hint_bear", _prey(["bear"]))
	if not Game.s.ring1:                               # 12 beasts and the bear, only the sunrise is missing; or the pair is one again
		return _make("ring", "q_ring", _prey(GAME), int(Game.s.kills), Game.ring_need())
	match id:
		"thicket":
			return _make(id, "q_thicket", {"level": "ring2"})
		"beacons2", "beacons3", "beacons4":
			var lv := "ring" + id.right(1)
			return _make(id, "q_" + id, {"level": lv, "beacon": true}, Beacons.of(lv).size() - Beacons.left(lv), Beacons.of(lv).size())
		"roots":
			return _make(id, "q_roots", _prey(GAME2, "ring2"), Game.kills_in("ring2"), Game.ring_need("ring2"))
		"leshy":
			return _make(id, "hint_leshy", _prey(["leshy"], "ring2"))
		"observatory":
			return _need(Game.loot.doors.INT_door_observatory, _make(id, "q_observatory", {"level": "hall", "door": "INT_door_observatory"}))
		"telescope":
			return _make(id, "q_telescope", {"level": "observatory", "station": "INT_station_telescope"})
		"gallery":
			return _make(id, "q_gallery", {"level": "mother"})
		"mother":
			return _make(id, "q_mother", _prey(["darkness"], "mother"))
		"swamp":
			return _make(id, "q_swamp", {"level": "ring3"})
		"bog":
			return _make(id, "q_bog", _prey(GAME3, "ring3"), Game.kills_in("ring3"), Game.ring_need("ring3"))
		"mire":
			return _make(id, "hint_mire", _prey(["mire"], "ring3"))
		"heart":
			return _make(id, "q_heart", {"level": "ring4"})
		"graves":
			return _make(id, "q_graves", _prey(GAME4, "ring4"), Game.kills_in("ring4"), Game.ring_need("ring4"))
		"shards":
			return _make(id, "q_shards", {"level": "ring4", "station": "INT_station_shards"})
		"shooter":
			return _make(id, "hint_shooter", _prey(["shooter"], "ring4"))
	return _make("free", "hint_dawn", {})


static func _make(id: String, felix: String, target: Dictionary, n := 0, of := 0) -> Dictionary:
	return {"id": id, "title": Tx.t("q_" + id), "how": how("q_%s_how" % id), "n": mini(n, of), "of": of, "felix": felix, "target": target}


## The text with the names of the buttons of the device in use.
static func how(k: String, args := []) -> String:
	var t := Tx.t(k, args)
	var keys := {"{use}": "interact", "{aim}": "aim", "{fire}": "fire", "{heavy}": "heavy", "{dodge}": "dodge"}
	for a in keys:
		if a in t:
			var act: String = keys[a]
			t = t.replace(a, Tx.t("btn_" + act) if Game.touch else Game.key_label(act))
	return t


static func _station(n: String) -> Dictionary:
	return {"level": {"cauldron": "forge", "anvil": "forge", "lectern": "library", "runebench": "library"}.get(n, "greenhouse"), "station": "INT_station_" + n}


static func _prey(kinds: Array, level := "outside") -> Dictionary:
	return {"level": level, "beast": kinds}


## The step as it is when its price can be paid; otherwise the way to what is missing.
static func _need(cost: Dictionary, s: Dictionary) -> Dictionary:
	var moon := int(cost.get("essence_moon", 0))
	var have := Game.count("essence_moon")
	if have < moon:
		s.n = have
		s.of = moon
		if have + _yield(int(cost.get("trophy_any", 0))) >= moon:      # one way home, not one for every tuft
			if s.id != "brew":
				s.how = Tx.t("q_need_brew", [have, moon])
			s.target = _station("cauldron")
			s.felix = "hint_cauldron"
			return s
		return _hunt(s, Tx.t("q_need_hunt", [have, moon]), GAME)
	if not Game.can_pay(cost) and cost.has("trophy_any"):
		return _hunt(s, Tx.t("q_need_trophy", [Game.trophies(), int(cost.trophy_any)]), GAME)
	return s


## How many moon essences the cauldron gives for what is in the bag, when `keep` trophies must stay.
static func _yield(keep: int) -> int:
	var bag := {}
	var all := 0
	for t in Game.TROPHIES:
		bag[t] = Game.count(t)
		all += bag[t]
	var n := 0
	for pass_dear in [false, true]:                    # claws and crystals only once the first ring is over
		for r in Game.loot.recipes:
			if not r.make.has("essence_moon") or not Game.recipe_open(r) or r.use.keys().any(func(k): return not bag.has(k)):
				continue
			if (r.id in BREW) == pass_dear or pass_dear and not Game.s.ring1:
				continue
			var k: String = r.use.keys()[0]
			while bag[k] >= int(r.use[k]) and all - int(r.use[k]) >= keep:
				bag[k] -= int(r.use[k])
				all -= int(r.use[k])
				n += int(r.make.essence_moon)
	return n + maxi(0, all - keep) / 4


## After the dawn nobody is hunted any more: the beasts shed, and that is enough.
static func _hunt(s: Dictionary, text: String, kinds: Array) -> Dictionary:
	s.how = text + ("\n" + Tx.t("q_need_gather") if Game.s.ring1 else "")
	s.target = _prey(kinds)
	s.felix = "q_gather" if Game.s.ring1 else "hint_hunt"
	return s


static func _charge() -> Dictionary:
	var s := _make("charge", "q_charge", _station("anvil"))
	if Game.count("essence_fire") + Game.count("essence_burst") > 0:
		s.how = Tx.t("q_charge_anvil")
		return s
	for r in Game.loot.recipes:
		if r.station == "cauldron" and (r.make.has("essence_fire") or r.make.has("essence_burst")) and Game.recipe_open(r) and Game.can_pay(r.use):
			s.target = _station("cauldron")
			return s
	if Game.count("flower_fire") + Game.count("pod_burst") > 0:
		var kinds := []
		if Game.count("flower_fire") > 0:
			kinds += ["squirrel", "boar"]
		if Game.count("pod_burst") > 0:
			kinds += ["hedgehog"]
		return _hunt(s, Tx.t("q_charge_hunt"), kinds)
	s.how = Tx.t("q_charge_plant")
	s.target = _station("fireflower")
	return s


static func _rune() -> Dictionary:
	var s := _make("rune", "q_rune", _station("runebench"))
	var best := {}
	for u in Game.loot.upgrades:
		if u.station != "runebench":
			continue
		if Game.can_pay(u.levels[0].cost):
			return s
		for k in u.levels[0].cost:                       # the one whose rare part she has
			if k != "essence_moon" and Game.count(k) >= int(u.levels[0].cost[k]):
				best = {"essence_moon": u.levels[0].cost.essence_moon}
	if not best.is_empty():
		return _need(best, s)
	return _hunt(s, Tx.t("q_rune_crystal"), ["wolf", "boar", "fox", "bear"])


# ------------------------------------------------------------------ where it is
## The point in the level she is in that brings her closer to the target, or null.
static func point(target: Dictionary, world: Node3D) -> Variant:
	if target.is_empty() or not world.hero:
		return null
	var from: Vector3 = world.hero.global_position
	var to: Variant = null
	var level_y := from.y                              # the floor the target is on
	if target.level != world.level_id or target.has("door"):
		var next := next_level(world.level_id, target.level)
		for d in world.layout.doors:
			if d.name == target.door if target.level == world.level_id else d.get("target", "") == next:
				to = LevelBuilder.v3(d.use) + Vector3.UP * 1.9
				level_y = float(d.use[1])
	elif target.has("station"):
		for x in world.layout.stations:
			if x.name == target.station:
				to = LevelBuilder.v3(x.fx) + Vector3.UP * 0.35 if x.has("fx") else LevelBuilder.v3(x.stand) + Vector3.UP * 1.4
				level_y = float(x.stand[1])
	elif target.has("light"):
		var near := INF
		for l in world.layout.lights:
			if not Game.is_lit(world.level_id, l.name):
				var p := LevelBuilder.v3(l.pos)
				var y := 4.0 if p.y > 4.0 else 0.0
				var d := from.distance_to(p) + (100.0 if absf(y - from.y) > 2.0 else 0.0)      # those on her floor first
				if d < near:
					near = d
					to = p + Vector3.UP * 0.5
					level_y = y
	elif target.has("beacon"):
		if world.beacons:
			var near := INF
			for i in world.beacons.list.size():
				var o: Dictionary = world.beacons.list[i]
				if i == world.beacons.active or world.beacons.active < 0 and not Game.is_lit(world.level_id, o.name) and from.distance_to(o.pos) < near:
					near = from.distance_to(o.pos)
					to = o.pos + Vector3.UP * 2.0
	elif target.has("cache"):
		if world.cache_node:
			to = world.cache_node.global_position + Vector3.UP
	elif target.has("beast"):
		to = _nearest_prey(target.beast, world, from)
	if to == null:
		return null
	for s in STAIRS.get(world.level_id, []):
		if absf(from.y - s[0]) < 0.9 and absf(level_y - s[1]) < 0.9 and Vector2(from.x - s[2].x, from.z - s[2].z).length() > 1.5:
			return s[2]
	return to


## The next room on the way from one level to another.
static func next_level(here: String, to: String) -> String:
	var x := to
	while PARENT.has(x):
		if PARENT[x] == here:
			return x
		x = PARENT[x]
	return PARENT.get(here, "hall")


static func _nearest_prey(kinds: Array, world: Node3D, from: Vector3) -> Variant:
	var best: Variant = null
	var near := INF
	var free: bool = Game.cleared(world.level_id)
	if free or not world.drops.is_empty():         # what lies on the ground comes first
		for d in world.drops:
			var l := from.distance_to(d.pos)
			if l < near and (free or l < 25.0):
				near = l
				best = d.pos + Vector3.UP * 0.8
		if best != null or free:
			return best
	for b: Beast in world.beasts:
		if is_instance_valid(b) and b.kind in kinds and b.state != Beast.DEAD:
			var l := from.distance_to(b.global_position)
			if l < near:
				near = l
				best = b.global_position + Vector3.UP * (float(b.info.size_m[1]) + 0.5 + b.above())
	return best
