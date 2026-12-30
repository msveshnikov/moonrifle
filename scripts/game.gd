extends Node
## Autoload "Game": the state of the world, the tables, save and load, settings and the input map.
## Nothing here knows "the player": heroes are in the group "heroes" and ask Game for the shared castle state.

signal changed                      ## inventory, ammo, rooms: the HUD redraws
signal toast(text: String, color: Color)
signal settings_changed
signal saved                        ## the state went to its file

const SAVE := "user://save.json"
const SAVE_LEO := "user://save_leo.json"      ## --hero=leo: his own walk through the game, hers stays untouched
const SETTINGS := "user://settings.json"
const AMMO := ["ammo_moon", "ammo_fire", "ammo_burst", "ammo_pierce"]
const TROPHIES := ["tuft", "fang", "acorn", "quill", "bristle", "antler", "feather", "algae", "chitin", "claw", "dust", "crystal"]      # the order in which "any trophy" is taken
const ESSENCES := ["essence_moon", "essence_fire", "essence_burst", "essence_pierce"]
const PLANTS := ["flower_fire", "pod_burst"]
const LEVELS := ["hall", "bedroom", "forge", "greenhouse", "library", "outside",      # the place in this list is the number in the messages: only append
	"ring2", "ring3", "ring4", "observatory", "armory", "potions", "gallery", "mother"]
const RINGS := {"outside": 1, "ring2": 2, "ring3": 3, "ring4": 4}      ## the levels under the open sky; "mother" is the finale and no ring
const POTIONS := Potions.IDS

var s := {}                         ## the saved state, see fresh()
var settings := {
	"lang": "", "quality": -1, "bright": 1.1, "sens": 1.0, "invert_y": false, "gyro": true, "gyro_sens": 1.0, "assist": true, "guide": true, "big_ui": false,
	"master": 0.9, "music": 0.6, "sfx": 0.9, "voice": 1.0, "fullscreen": false, "shake": true, "helpers": true, "name": "", "finished": false, "difficulty": 1,
}
var loot := {}
var difficulty := {}                ## assets/data/difficulty.json
var google_play := OS.has_feature("googleplay") or "--googleplay" in OS.get_cmdline_user_args()      ## the edition for Google Play: "Moon Rifle", its own icon, no line of credits on the title
var touch := false                  ## on-screen controls
var last_device := "mouse"          ## mouse | pad | touch: decides the aim assist and the prompts
var flags := {}                     ## command line after "--"
var save_enabled := true
var hero_id := "selena"            ## the hero of this screen: selena | leo (--hero=leo)
var shake := 0.0
var slot := ""                      ## file of an adventure that is not her own game, "" = save_path() by hero
var mate_level := -1                ## the difficulty of the partner, -1 = nobody here
var paired := false                 ## a partner is here (or his line is broken for a moment): the world never stops, beasts are tougher


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		flags[kv[0]] = kv[1] if kv.size() > 1 else true
	if flags.get("hero", "") == "leo":
		hero_id = "leo"
	loot = Effects.loot()
	difficulty = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/difficulty.json"))
	s = fresh()
	_load_settings()
	_input_map()
	touch = flags.has("touch") or OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if touch:
		last_device = "touch"
	if flags.has("autotest") or flags.has("tour"):
		save_enabled = false
	apply_settings()


func fresh() -> Dictionary:
	return {
		"version": 1, "items": {"ammo_moon": int(Effects.loot().ammo.ammo_moon.start)}, "trip": {}, "ammo": "ammo_moon",
		"doors": {}, "lit": {}, "visited": {}, "stations": {}, "upgrades": {}, "harvest": {}, "dead": {},
		"kills": 0, "zones_killed": {}, "ring1": false, "cache": {}, "time": 0.0, "recharge": 0.0,
		"trips": 0, "deaths": 0, "shots": 0, "pages": [], "quests": {}, "said": {}, "level": "bedroom", "intro": false,
		"potion": "potion_heal", "life": {}, "wid": "", "gifts": [], "cleared": {}, "letters": {}, "falls": {},
	}


## A game in which everything before this level is done, for tests and for looking at a place (--level=<id>, --rings=<id>).
func test_state(level: String) -> Dictionary:
	var before := {"ring2": 1, "ring3": 2, "ring4": 3, "mother": 4, "observatory": 1, "potions": 1, "gallery": 2, "armory": 1}
	var d := fresh()
	d.intro = true
	d.kills = 12
	d.trips = 5
	for l in LEVELS:
		d.visited[l] = ring_of(l) <= int(before.get(level, 0)) and l != level and l != "mother"
		if not d.visited[l]:
			d.visited.erase(l)
	for x in loot.doors:
		d.doors[x] = true
	for l in RINGS:
		if int(RINGS[l]) <= int(before.get(level, 0)):
			if l == "outside":
				d.ring1 = true
				d.zones_killed.ZONE_bear_1 = 1
			else:
				d.cleared[l] = true
	for x in ["INT_station_fireflower", "INT_station_burstpod"]:
		d.stations[x] = true
	if int(before.get(level, 0)) > 1:
		d.stations["INT_station_telescope"] = true
	d.pages = ["0", "1", "2", "3", "4"]
	d.upgrades = {"moon_reservoir": 1}
	for x in Quests.ORDER.slice(0, Quests.ORDER.find("bear") + 1):
		d.quests[x] = true
	for x in ["greenhouse", "library"]:
		d.lit[x] = {}
		for g in LevelBuilder.load_layout(x).lights:
			d.lit[x][g.name] = true
	for a in AMMO:
		d.items[a] = int(loot.ammo[a].max)
	d.items.merge({"potion_heal": 3, "potion_torch": 1, "essence_moon": 6, "tuft": 4, "fang": 4, "crystal": 2})
	return d


# ------------------------------------------------------------------ inventory
func count(item: String) -> int:
	return int(s.items.get(item, 0)) + int(s.trip.get(item, 0))


func trophies() -> int:
	var n := 0
	for t in TROPHIES:
		n += count(t)
	return n


func give(item: String, n: int, on_trip := false) -> void:
	var to: Dictionary = s.trip if on_trip and item in TROPHIES else s.items
	to[item] = int(to.get(item, 0)) + n
	if item in AMMO:
		s.items[item] = mini(int(s.items[item]), ammo_max(item))
	elif item in POTIONS:
		s.items[item] = mini(int(s.items[item]), potion_max(item))
	changed.emit()


func take(item: String, n: int) -> void:
	for d: Dictionary in [s.trip, s.items]:
		var k := mini(n, int(d.get(item, 0)))
		if k > 0:
			d[item] = int(d[item]) - k
			n -= k
	changed.emit()


func can_pay(cost: Dictionary, times := 1) -> bool:
	for k in cost:
		if k == "trophy_any":
			var left := trophies()
			for t in cost:
				if t in TROPHIES:
					left -= int(cost[t]) * times
			if left < int(cost[k]) * times:
				return false
		elif count(k) < int(cost[k]) * times:
			return false
	return true


func pay(cost: Dictionary, times := 1) -> bool:
	if not can_pay(cost, times):
		return false
	for k in cost:
		if k != "trophy_any":
			take(k, int(cost[k]) * times)
	var any := int(cost.get("trophy_any", 0)) * times
	for t in TROPHIES:
		var n := mini(any, count(t))
		if n > 0:
			take(t, n)
			any -= n
	return true


func bank_trip() -> int:
	var n := 0
	for k in s.trip:
		s.items[k] = int(s.items.get(k, 0)) + int(s.trip[k])
		n += int(s.trip[k])
	s.trip = {}
	changed.emit()
	return n


func recipe_open(r: Dictionary) -> bool:
	return not r.has("needs") or s.stations.has(r.needs)


func craft(r: Dictionary, times := 1) -> bool:
	if not recipe_open(r):
		return false
	if not pay(r.use, times):
		return false
	for k in r.make:
		give(k, int(r.make[k]) * times)
	return true


func item_info(k: String) -> Dictionary:
	for t in ["trophies", "plants", "essences", "ammo", "potions"]:
		if loot[t].has(k):
			return loot[t][k]
	return {}


func item_name(k: String) -> String:
	if k == "trophy_any":
		return Tx.t("any_trophy")
	return item_info(k).get("name", {}).get(lang(), k)


func item_color(k: String) -> Color:
	var i := item_info(k)
	if k in AMMO:
		i = item_info(i.essence)
	var c: Array = i.get("color", [0.85, 0.8, 0.7])
	return Color(c[0], c[1], c[2])


# ------------------------------------------------------------------ ammo and upgrades
## The value of an upgrade effect at its bought level, or the default.
func effect(k: String, default: float) -> float:
	var v := default
	for u in loot.upgrades:
		for i in int(s.upgrades.get(u.id, 0)):
			v = u.levels[i].effect.get(k, v)
	return v


func ammo_max(a: String) -> int:
	return int(effect(a + "_max", loot.ammo[a].max))


func ammo_known(a: String) -> bool:
	return a == "ammo_moon" or count(a) > 0 or s.stations.has(loot.ammo[a].get("unlocked_by", ""))


func next_ammo(step := 1) -> void:
	var i := AMMO.find(s.ammo)
	for k in AMMO.size():
		i = posmod(i + step, AMMO.size())
		if ammo_known(AMMO[i]):
			break
	s.ammo = AMMO[i]
	changed.emit()


# ------------------------------------------------------------------ potions
func potion_max(k: String) -> int:
	return int(loot.potions[k].max) + int(effect("potion_more", 0.0))


## The potion in the hand: the chosen one, or the first there is.
func potion() -> String:
	if count(s.potion) > 0:
		return s.potion
	for k in POTIONS:
		if count(k) > 0:
			return k
	return ""


func next_potion(step := 1) -> void:
	var i := POTIONS.find(potion())
	for k in POTIONS.size():
		i = posmod(i + step, POTIONS.size())
		if count(POTIONS[i]) > 0:
			break
	s.potion = POTIONS[i]
	changed.emit()


func recharge_cap() -> int:
	return int(effect("ammo_moon_recharge_up_to", loot.ammo.ammo_moon.recharge.up_to))


## Moon charges come back slowly in the moonlight, up to a small cap.
func recharge(dt: float) -> void:
	if count("ammo_moon") >= recharge_cap():
		s.recharge = 0.0
		return
	s.recharge = float(s.recharge) + dt
	if s.recharge >= float(loot.ammo.ammo_moon.recharge.seconds):
		s.recharge = 0.0
		give("ammo_moon", 1)
		Sfx.play("recharge", -8.0)


# ------------------------------------------------------------------ rooms
func door_open(n: String) -> bool:
	return s.doors.has(n)


func is_lit(level: String, group: String) -> bool:
	return s.lit.get(level, {}).has(group)


func set_lit(level: String, group: String) -> void:
	s.lit.get_or_add(level, {})[group] = true
	changed.emit()


func lit_count(level: String) -> int:
	return s.lit.get(level, {}).size()


# ------------------------------------------------------------------ the ring
## `life` numbers the lives of one place, so that a kill told twice counts once. False when it was known already.
func killed(zone: Dictionary, who: String, life := -1) -> bool:
	var known := int(s.life.get(who, 0))
	if life >= 0 and life < known:
		return false
	s.life[who] = (life if life >= 0 else known) + 1
	s.kills = int(s.kills) + 1
	s.dead[who] = s.time
	s.zones_killed[zone.name] = int(s.zones_killed.get(zone.name, 0)) + 1
	changed.emit()
	return true


## 1 to 4 for the levels under the open sky, 0 for a room.
func ring_of(level: String) -> int:
	return RINGS.get(level, 0)


## The sun has risen there. `s.ring1` is older than the other rings and stays, for old saves.
func cleared(level: String) -> bool:
	return bool(s.ring1) if level == "outside" else s.cleared.has(level)


func set_cleared(level: String) -> void:
	if level == "outside":
		s.ring1 = true
	else:
		s.cleared[level] = true
	for who in s.dead.keys():                   # nobody comes back there
		if ring_name(who) == level:
			s.dead.erase(who)
	changed.emit()


## The level a zone or a beast belongs to: "ZONE_r2_stag_1" lives in ring2, names without a ring are older and mean the first one.
static func ring_name(zone: String) -> String:
	var a := zone.get_slice("_", 1)
	return "ring" + a[1] if a.length() == 2 and a[0] == "r" and a[1].is_valid_int() else ("mother" if a == "mother" else "outside")


func kills_in(level: String) -> int:
	if level == "outside":
		return int(s.kills)
	var n := 0
	for z in s.zones_killed:
		if ring_name(z) == level and not "_call_" in z:      # whom a boss or a beacon has called does not count
			n += int(s.zones_killed[z])
	return n


## Moon shards: one for each of the first three rings.
func shards() -> int:
	return int(s.ring1) + int(s.cleared.has("ring2")) + int(s.cleared.has("ring3"))


## Is a way open? `needs` names a cleared ring, "shards" or a station somebody has used.
func way_open(needs: String) -> bool:
	match needs:
		"":
			return true
		"shards":
			return shards() >= 3
	return cleared(needs) if RINGS.has(needs) or needs == "mother" else s.stations.has(needs)


## Kills that free a ring: more for two.
func ring_need(level := "outside") -> int:
	if level == "mother":
		return 1
	if level == "outside":
		return int(Net.coop_data().pair.ring_kills) if paired else 12
	return 12 if paired else 8


func ring_ready(level: String, ring: Dictionary) -> bool:
	if cleared(level) or kills_in(level) < maxi(int(ring.clear.kills), ring_need(level)):
		return false
	if Beacons.left(level) > 0:
		return false
	for z in ring.clear.must:
		if not s.zones_killed.has(z):
			return false
	return true


# ------------------------------------------------------------------ save and settings
func save() -> void:
	if not save_enabled:
		return
	write_save(save_path())
	saved.emit()


func save_path() -> String:
	if slot != "":
		return slot
	return SAVE_LEO if hero_id == "leo" else SAVE


func write_save(path: String) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("cannot write %s" % path)
		return
	f.store_string(JSON.stringify(s))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func has_save() -> bool:
	return FileAccess.file_exists(save_path())


func load_save(path := save_path()) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or int(d.get("version", 0)) != 1:
		return false
	s = fresh()
	s.merge(d, true)
	changed.emit()
	return true


func _load_settings() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if d is Dictionary:
		settings.merge(d, true)
	if settings.lang == "":
		settings.lang = "ru" if OS.get_locale_language() in ["ru", "be", "uk", "kk"] else "en"
	if flags.has("lang"):
		settings.lang = flags.lang
	if int(settings.quality) < 0:
		settings.quality = 0 if OS.has_feature("web_android") or OS.has_feature("web_ios") else (1 if OS.has_feature("android") or OS.has_feature("web") else 2)
	if flags.has("quality"):
		settings.quality = int(flags.quality)


func save_settings() -> void:
	if flags.has("autotest") or flags.has("tour"):
		return
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


# ------------------------------------------------------------------ difficulty
## 0 easy, 1 normal, 2 hard: a choice of the player, not of the saved game.
func level() -> int:
	if flags.has("difficulty"):                  # --difficulty=easy|normal|hard, for the tests
		return maxi(0, ["easy", "normal", "hard"].find(str(flags.difficulty)))
	return clampi(int(settings.difficulty), 0, 2)


## A number of this player alone: how deep the teeth go, how fast wounds close.
func mine(k: String) -> float:
	return float(difficulty.mine[k][level()])


## A number of the beasts: in a pair the easier level of the two.
func shared(k: String) -> float:
	return float(difficulty.shared[k][mini(level(), mate_level) if paired and mate_level >= 0 else level()])


func lang() -> String:
	return settings.lang


func quality() -> int:
	return int(settings.quality)


func apply_settings() -> void:
	var vp := get_viewport()
	apply_msaa(vp)
	vp.scaling_3d_scale = [0.65, 0.85, 1.0][quality()]
	Effects.quality = [0.35, 0.65, 1.0][quality()]
	LevelBuilder.reach = [0.72, 0.86, 1.0][quality()]
	var k := 1.0
	if settings.big_ui:
		k = 1.35
	elif touch:
		k = 1.15
	get_window().content_scale_factor = k
	if not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless" and not flags.has("autotest") and not flags.has("tour"):
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var now := DisplayServer.window_get_mode()
		if (now == DisplayServer.WINDOW_MODE_FULLSCREEN) != bool(settings.fullscreen):
			DisplayServer.window_set_mode(want)
	settings_changed.emit()


## Global rule: MSAA is off on Android only. Every SubViewport goes through here as well.
static func apply_msaa(vp: Viewport) -> void:
	vp.msaa_3d = Viewport.MSAA_DISABLED if OS.get_name() == "Android" else Viewport.MSAA_2X


# ------------------------------------------------------------------ input map
func _input_map() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "jump": [KEY_SPACE], "interact": [KEY_E, KEY_ENTER], "shove": [KEY_F], "ammo_next": [KEY_Q], "ammo_prev": [],
		"journal": [KEY_J, KEY_TAB], "ammo_1": [KEY_1], "ammo_2": [KEY_2], "ammo_3": [KEY_3], "ammo_4": [KEY_4], "pause": [KEY_ESCAPE, KEY_P], "aim": [], "fire": [],
		"heavy": [KEY_F], "dodge": [KEY_Q, KEY_C],
		"drink": [KEY_R], "throw": [KEY_G], "potion_next": [KEY_T], "potion_prev": [], "mark": [KEY_V],
		"mark_1": [KEY_1], "mark_2": [KEY_2], "mark_3": [KEY_3], "mark_4": [KEY_4],
		"look_left": [], "look_right": [], "look_up": [], "look_down": [],
	}
	var pad := {
		"jump": JOY_BUTTON_A, "shove": JOY_BUTTON_B, "interact": JOY_BUTTON_X, "ammo_next": JOY_BUTTON_RIGHT_SHOULDER,
		"ammo_prev": JOY_BUTTON_LEFT_SHOULDER, "sprint": JOY_BUTTON_LEFT_STICK, "pause": JOY_BUTTON_START, "journal": JOY_BUTTON_BACK,
		"heavy": JOY_BUTTON_RIGHT_SHOULDER, "dodge": JOY_BUTTON_B,
		"drink": JOY_BUTTON_DPAD_UP, "throw": JOY_BUTTON_DPAD_DOWN, "potion_next": JOY_BUTTON_DPAD_RIGHT, "potion_prev": JOY_BUTTON_DPAD_LEFT,
		"mark": JOY_BUTTON_RIGHT_STICK, "mark_1": JOY_BUTTON_DPAD_UP, "mark_2": JOY_BUTTON_DPAD_RIGHT, "mark_3": JOY_BUTTON_DPAD_DOWN, "mark_4": JOY_BUTTON_DPAD_LEFT,
	}
	var axes := {
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0], "move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0], "look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
		"aim": [JOY_AXIS_TRIGGER_LEFT, 1.0], "fire": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	}
	for a in keys:
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.18)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a in pad:
		var e := InputEventJoypadButton.new()
		e.button_index = pad[a]
		e.device = -1
		InputMap.action_add_event(a, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = axes[a][0]
		e.axis_value = axes[a][1]
		e.device = -1
		InputMap.action_add_event(a, e)
	for m in [["aim", MOUSE_BUTTON_RIGHT], ["fire", MOUSE_BUTTON_LEFT], ["ammo_next", MOUSE_BUTTON_WHEEL_DOWN], ["ammo_prev", MOUSE_BUTTON_WHEEL_UP],
			["heavy", MOUSE_BUTTON_MIDDLE], ["dodge", MOUSE_BUTTON_XBUTTON1]]:
		var e := InputEventMouseButton.new()
		e.button_index = m[1]
		InputMap.action_add_event(m[0], e)


func _input(e: InputEvent) -> void:
	var d := last_device
	if e is InputEventScreenTouch:
		d = "touch"
		if not touch:                       # a touch screen on a desktop browser
			touch = true
			apply_settings()
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		d = "pad"
	elif e is InputEventKey or (e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION and not touch):
		d = "mouse"
	if d != last_device:
		last_device = d
		changed.emit()


## The label of an action for the prompts, for the device in use.
func key_label(a: String) -> String:
	if last_device == "pad":
		return {"interact": "X", "jump": "A", "shove": "B", "fire": "RT", "aim": "LT", "ammo_next": "RB", "pause": "START", "heavy": "RB", "dodge": "B", "drink": "▲", "throw": "▼", "potion_next": "►", "mark": "RS"}.get(a, "?")
	return {"interact": "E", "jump": "SPACE", "shove": "F", "fire": Tx.t("lmb"), "aim": Tx.t("rmb"), "ammo_next": "Q", "pause": "ESC", "heavy": "F", "dodge": "Q", "drink": "R", "throw": "G", "potion_next": "T", "mark": "V"}.get(a, "?")
