extends Node
## --story=<scene>[+<scene>] [--skip=<seconds>] [--hero=leo]   plays scenes in their levels and says how long they were; a picture every 1.2 s with --shots=<prefix>

var world: Node3D
const WHERE := {"intro": "bedroom", "dawn_outside": "outside", "dawn_ring2": "ring2", "dawn_ring3": "ring3", "dawn_ring4": "ring4", "darkness": "mother", "finale": "mother"}
const AT := {"outside": Vector3(24.0, 1.0, 84.0), "ring2": Vector3(1.5, 1.5, 112.0), "ring3": Vector3(1.0, 3.0, 108.0), "ring4": Vector3(-2.0, 1.5, 98.0), "mother": Vector3(1.0, 0.1, 1.0)}
var _n := 0
var bad := 0
var _heard := []                                 ## what Felix says around the first scene: [line, was the scene over]


func _ready() -> void:
	Game.save_enabled = false
	Game.flags["scenes"] = true
	run.call_deferred()


func check(what: String, ok: bool, more: Variant = "") -> void:
	bad += int(not ok)
	print("STORY %s: %s %s" % ["ok" if ok else "FAIL", what, more])


func _listen() -> void:
	while not world.felix or world.level_id != "bedroom":
		await get_tree().process_frame
	world.felix.spoke.connect(func(k, _a): _heard.append([k, world.story.lines.size() > 0 and not world.story.playing]))


func run() -> void:
	for id in str(Game.flags.story).split("+"):
		var lv: String = WHERE[id]
		Game.s = Game.test_state(lv) if lv != "bedroom" else Game.fresh()
		Game.s.time = 9400.0
		Game.s.deaths = 7
		var skip := float(Game.flags.get("skip", 0.0))
		if skip > 0.0:
			get_tree().create_timer(skip).timeout.connect(func(): pass)
		var t0 := Time.get_ticks_msec()
		if id == "intro":
			_heard.clear()
			world.start(lv, "MARK_respawn")
			_listen()
		elif id == "darkness":
			world.start(lv, "MARK_spawn")
		else:
			Game.s.said["scene_darkness"] = true
			await world.start(lv, "MARK_spawn")
			world.hero.teleport(AT[lv], 0.0)
			for b in world.beasts.duplicate():
				if b is Boss:
					world.beasts.erase(b)
					b.queue_free()
			await get_tree().process_frame
			await get_tree().physics_frame
			Game.s.zones_killed["ZONE_%s_wolf_1" % ("r" + lv.right(1))] = 20
			for z in world.pop.data.ring.clear.must:
				Game.s.zones_killed[z] = 1
			for o in Beacons.of(lv):                        # the night only ends when they burn
				Game.set_lit(lv, o.name)
			world.check_ring()
		await _until(func(): return world.story.playing, 40.0)
		check(id + " begins", world.story.playing and world.hero.frozen)
		t0 = Time.get_ticks_msec()
		var last := 0
		while world.story.playing and Time.get_ticks_msec() - t0 < 200000:
			await get_tree().process_frame
			if skip > 0.0 and Time.get_ticks_msec() - t0 > skip * 1000.0:
				world.story.skip()
			if Game.flags.has("shots") and Time.get_ticks_msec() - last > int(float(Game.flags.get("every", 1.4)) * 1000.0):
				last = Time.get_ticks_msec()
				await RenderingServer.frame_post_draw
				_n += 1
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://%s_%03d.png" % [Game.flags.shots, _n]))
		check("%s ends" % id, not world.story.playing, "after %.1f s, %d lines: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, world.story.lines.size(), " ".join(world.story.lines)])
		await get_tree().create_timer(0.6).timeout
		check("the hero is free, on the ground, with the own camera", not world.hero.frozen and world.hero.is_on_floor() and world.hero.camera.current and world.ui.root.get_child_count() > 5, world.hero.global_position)
		if id == "intro":
			await get_tree().create_timer(12.0).timeout
			check("Felix is silent until the scene is over, then has one thing to say", _heard.all(func(l): return l[1]) and _heard.size() == 1, _heard)
		if lv != "bedroom" and id != "darkness":
			check("it is morning", world.preset == "dawn" and Game.cleared(lv))
		if id == "finale":
			check("Mother stands, Leo's game is open", world.sleeper.awake and Game.settings.finished and world.sleeper.position.distance_to(LevelBuilder.v3(world.layout.mother.stand)) < 0.1)
		if Game.flags.has("shots"):
			await RenderingServer.frame_post_draw
			_n += 1
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://%s_%03d.png" % [Game.flags.shots, _n]))
	print("STORY " + ("PASSED" if bad == 0 else "FAILED %d" % bad))
	get_tree().quit(int(bad > 0))


func _until(f: Callable, secs: float) -> void:
	var t := Time.get_ticks_msec()
	while not f.call() and Time.get_ticks_msec() - t < secs * 1000.0:
		await get_tree().process_frame
