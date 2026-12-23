extends "res://scripts/whole_test.gd"
## --whole=<seed> --coop=host|guest: two bots play the whole game together, in real time. Selena follows the tasks, Leo joins from the title and
## stays with her: goes where she goes, fights what is near, raises her. Started by  bash tools/coop_test.sh whole

var who := ""
var sync := ""
var coop: Coop
var raised := 0
var falls := 0
var _was_down := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	who = str(Game.flags.coop)
	sync = str(Game.flags.get("sync", "user://sync")) + "/"
	Engine.max_fps = 60
	Game.settings.name = {"host": "Алиса", "guest": "Марк"}[who]
	run.call_deferred()


func note(t: String) -> void:
	print("COOP ", t)
	if out == "":
		return
	if _file == null:
		_file = FileAccess.open(_at_disk("play.txt"), FileAccess.WRITE)
	_file.store_line(t)
	_file.flush()


func tell(k: String) -> void:
	FileAccess.open(sync + who + "." + k, FileAccess.WRITE).store_string("1")


func told(from: String, k: String) -> bool:
	return FileAccess.file_exists(sync + from + "." + k)


func run() -> void:
	coop = world.coop
	seed(hash(who) + int(str(Game.flags.whole)))
	Game.settings.lang = "ru"
	out = sync + who + "_"
	brain = Brain.new()
	brain.skill = float(Game.flags.get("skill", 0.8))
	if who == "host":
		if Game.flags.has("from"):
			Game.load_save(str(Game.flags.from))
			await world.start("hall" if Game.s.intro else "bedroom", "MARK_spawn")
		else:
			await world.new_game()
		await _ready_to_act()
		tell("ready")
		check("a partner comes", await until(func(): return Game.paired, 90.0))
		await _host()
	else:
		Game.s = Game.fresh()
		Game.s.intro = true
		Game.save()
		await until(func(): return told("host", "ready"), 200.0)
		world.show_title()
		check("the question appears", await until(func(): return world.menus.asking(), 40.0))
		await wait(0.3)
		_press("offer_yes")
		check("he is in her world", await until(func(): return Game.paired and world.playing and not world.busy and world.level != null and world.hero is HeroLeo, 60.0))
		await _guest()
	await wait(3.0)
	note("falls %d, raised %d, deaths %s, lifted %d times, together at the end: %s" % [falls, raised, _deaths, helped, Net.connected()])
	note("traffic: %.0f kB out, %.0f kB in, round trip %d ms, missing sounds %s" % [Net.bytes_out / 1024.0, Net.bytes_in / 1024.0, Net.rtt, Sfx.missing.keys()])
	note("%s, %d checks failed" % ["PASSED" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


var _no_step := 0

func _press(text: String) -> void:
	for b: Button in world.menus.stack.back().find_children("*", "Button", true, false):
		if b.text.begins_with(Tx.t(text).split("%s")[0]):
			b.pressed.emit()
			return
	check("a button '%s'" % Tx.t(text), false)


func _host() -> void:
	var most := float(Game.flags.get("hours", 2.5)) * 3600.0
	while clock < most and fails == 0:
		await get_tree().process_frame
		await _ready_to_act()
		if await _help():
			continue
		Quests.update()
		var s := Quests.step()
		_told(s)
		if s.id == str(Game.flags.get("stop", "free")):
			break
		await _do(s)
	_told({"id": "end"})
	check("the story has an end for her", Quests.current() == "" and Game.cleared("mother"), [Quests.current(), _stamp()]) if not Game.flags.has("stop") else null
	note("%s of play together" % _stamp())
	await until(func(): return not world.story.playing and not world.busy, 200.0)
	tell("end")
	await until(func(): return told("guest", "end"), 200.0)


func _guest() -> void:
	var most := float(Game.flags.get("hours", 2.5)) * 3600.0
	while clock < most and not told("host", "end") and fails == 0:
		await get_tree().process_frame                  # some of the ways below end at once
		await _ready_to_act()
		if not Net.connected():
			await wait(0.5)
			continue
		if await _help():
			continue
		if coop.their_level != world.level_id:
			if coop.their_level != "" and coop.their_level in Game.LEVELS:
				_what = "after her to " + coop.their_level
				await _travel(coop.their_level)
				if world.level_id != coop.their_level:
					await wait(0.3)
			else:
				await wait(0.3)
			continue
		var b := _threat()
		if b:
			await _fight(b, 40.0)
			continue
		if not world.wild():
			await wait(0.5)
			continue
		var d := Beast._flat(coop.mate.global_position - hero.global_position)
		if d.length() > 6.0:
			await _walk_after()
		else:
			await _gather() if not world.drops.is_empty() else await wait(0.3)
	if not Game.flags.has("stop"):
		check("the story has an end for him", Quests.current() == "" and Game.cleared("mother"), [Quests.current(), world.level_id])
	tell("end")
	await until(func(): return told("host", "end"), 30.0)


## A short way towards her, she moves meanwhile.
func _walk_after() -> void:
	var to := coop.mate.global_position
	_what = "after her"
	var way := _path(to, 3.0)
	if way.size() > 30:
		way = way.slice(0, 30)
	var was := hero.global_position
	if way.is_empty() or not await _walk(way[-1], 0.8):
		await wait(0.3)
	if hero.global_position.distance_to(was) > 1.0 or not _free() or not coop.together():
		_no_step = 0
		return
	_no_step += 1
	await wait(0.3)
	if _no_step > 12:                                   # she got through where he does not
		_no_step = 0
		helped += 1
		note("     %s no way to her in %s from %s to %s, set beside her" % [_stamp(), world.level_id, hero.global_position.round(), to.round()])
		hero.teleport(coop.mate.global_position + Vector3(1.2, 0.4, 0), 0)


## The other one lies on the ground: that comes before everything.
func _help() -> bool:
	if hero.down and not _was_down:
		falls += 1
	_was_down = hero.down
	if not coop.together() or not coop.mate.down or not hero.alive or hero.down:
		return false
	_what = "help"
	var t0 := clock
	while coop.together() and coop.mate.down and _free() and clock - t0 < 25.0:
		if coop.mate.global_position.distance_to(hero.global_position) > 1.5:
			if not await _walk(coop.mate.global_position, 0.9, false):
				await wait(0.3)
				hero.teleport(coop.mate.global_position + Vector3(0.8, 0.3, 0), 0)
				await wait(0.5)
		bot.clear()
		if world.use.get("kind", "") == "raise":
			bot.press("interact")
			raised += 1
			await wait(1.6)
		else:
			await wait(0.2)
	return true


func _ready_to_act() -> void:
	if hero and hero.down:
		if not _was_down:
			falls += 1
		_was_down = true
		await until(func(): return world.hero and not world.hero.down, 60.0)
	await super()


func _free() -> bool:
	return super() and not hero.down
