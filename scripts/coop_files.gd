class_name CoopFiles
extends RefCounted
## The files of playing together. The own save of a player is never written while he is somebody's guest:
##   user://pair/<pid>.json          the adventure with that partner, as the guest sees it (his bag, her world)
##   user://pair/<pid>_<time>.json   a copy he goes on with alone, as Selena: an ordinary game in its own file
##   user://gift.json                what he may carry into his own game, by walk; it is unpacked when that game is next opened

const DIR := "user://pair/"
const GIFT := "user://gift.json"

var world: Node3D
var _start := {}                           ## how much of everything he had when this walk began


func _init(w: Node3D) -> void:
	world = w


static func _read(path: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


static func _write(path: String, d: Dictionary) -> void:
	if not Game.save_enabled:
		return
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()
		DirAccess.rename_absolute(path + ".tmp", path)


# ------------------------------------------------------------------ the adventure of the guest
## Game.s becomes the world of the host with the guest's bag: the old one if it is the same adventure, else a small start.
func open_adventure(shared: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	Game.hero_id = "leo"
	Game.slot = DIR + Net.partner.pid + ".json"
	var old := _read(Game.slot)
	Game.s = Game.fresh()
	Game.s.merge(shared, true)
	if shared.wid != "" and old.get("wid", "") == shared.wid and int(old.get("version", 0)) == 1:
		for k in ["items", "trip", "ammo", "potion", "harvest", "deaths", "shots", "recharge"]:
			if old.has(k):
				Game.s[k] = old[k]
		Game.bank_trip()
	else:
		for k in Net.coop_data().start:
			Game.s.items[k] = int(Net.coop_data().start[k])
	Game.s.intro = true
	Game.s["pair"] = {"name": Net.partner.name, "pid": Net.partner.pid}
	_start = {}
	for k in Net.coop_data().gift:
		_start[k] = Game.count(k)


## Every save of the guest also writes down what he may carry home.
func on_saved() -> void:
	if not (Net.guest and Net.paired_up()) or Game.hero_id != "leo" or Game.slot == "":
		return
	var most: Dictionary = Net.coop_data().gift
	var got := {}
	for k in most:
		var n := clampi(Game.count(k) - int(_start.get(k, 0)), 0, int(most[k]))
		if n > 0:
			got[k] = n
	var all := _read(GIFT)
	if got.is_empty() and not all.has(Net.session):
		return
	all[Net.session] = {"items": got}
	_write(GIFT, all)


## Back in the own game: the loot of the walks with others arrives, each walk once.
func unpack_gifts() -> void:
	if Game.slot != "" or Game.hero_id != "selena" or not Game.save_enabled:
		return
	var most: Dictionary = Net.coop_data().gift
	var all := _read(GIFT)
	var sum := {}
	for id in all:
		if id in Game.s.gifts or not all[id] is Dictionary or not all[id].get("items") is Dictionary:
			continue
		Game.s.gifts.append(id)
		for k in all[id].items:
			if most.has(k):
				sum[k] = int(sum.get(k, 0)) + clampi(int(all[id].items[k]), 0, int(most[k]))
	if all.is_empty():
		return
	while Game.s.gifts.size() > 60:
		Game.s.gifts.pop_front()
	for k in sum:
		Game.give(k, sum[k])
	Game.save()
	DirAccess.remove_absolute(GIFT)
	if not sum.is_empty():
		world.ui.toast(Tx.t("gift"), UiKit.GOLD)
		for k in sum:
			world.ui.item_toast(k, sum[k])


# ------------------------------------------------------------------ going on alone
## Adventures with others: [{path, name, solo, at, kills}], newest first.
static func adventures() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	for f in DirAccess.get_files_at(DIR):
		var d := _read(DIR + f) if f.ends_with(".json") else {}
		if int(d.get("version", 0)) == 1:
			var p: Variant = d.get("pair")
			out.append({"path": DIR + f, "name": Net.clean_name(str(p.get("name", ""))) if p is Dictionary else "", "solo": "_" in f,
				"at": FileAccess.get_modified_time(DIR + f), "kills": int(d.get("kills", 0))})
	out.sort_custom(func(a, b): return a.at > b.at)
	return out


## Game.s, loaded from a shared adventure, becomes a game of Selena in its own file. The original stays for the next time together.
static func make_own(from: String) -> void:
	Game.hero_id = "selena"
	if "_" in from.get_file():
		Game.slot = from
		return
	Game.slot = "%s_%d.json" % [from.get_basename(), int(Time.get_unix_time_from_system())]
	Game.s.wid = ""                            # another world from now on
	Game.s.items["ammo_moon"] = maxi(Game.count("ammo_moon"), int(Game.loot.ammo.ammo_moon.start))
	if Game.s.cache.has("other"):
		Game.s.cache.erase("other")
		if Game.s.cache.get("items", {}).is_empty():
			Game.s.cache = {}
