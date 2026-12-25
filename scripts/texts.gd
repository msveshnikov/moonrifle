class_name Tx
extends RefCounted
## Every text of the interface in ru and en: assets/data/texts.json. Felix speaks from assets/data/felix_lines.json.

static var _db := {}
static var _felix := {}


static func _load() -> void:
	if _db.is_empty():
		_db = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/texts.json"))


static func has(k: String) -> bool:
	_load()
	return _db.has(k)


## The whole entry: a line of a scene also knows who says it.
static func entry(k: String) -> Dictionary:
	_load()
	return _db.get(k, {})


static func t(k: String, args := []) -> String:
	_load()
	if k in ["outside", "go_outside"] and Game.cleared("outside"):               # nobody calls it cursed any more
		k += "_dawn"
	var e: Variant = _db.get(k + "_leo") if Game.hero_id == "leo" else null      # his words where they differ from hers
	if e == null:
		e = _db.get(k)
	if e == null:
		push_warning("no text: " + k)
		return k
	var x: String = e.get(Game.lang(), e.en)
	return x % args if args.size() > 0 else x


static func felix() -> Dictionary:
	if _felix.is_empty():
		_felix = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/felix_lines.json"))
	return _felix
