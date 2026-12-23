extends Node
## --tour=<level>:<x>,<y>,<z>,<yaw>[,<pitch>][;...]   screenshots behind her back at given places, renders/game/tour_*.png
##   --sun   Mother is awake   --do="boss()._wake(hero)" --frames=90   something happens before the picture
##   --lit   every lamp of the rooms burns        --dawn   ring 1 is cleared        --nohud

var world: Node3D


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders/game"))
	var first := str(Game.flags.tour).get_slice(":", 0)
	Game.s = Game.test_state(first) if Game.ring_of(first) > 1 or first == "mother" else Game.fresh()      # the task on the screen fits the place
	Game.s.intro = true
	Game.s.doors.merge({"INT_door_greenhouse": true, "INT_door_library": true})
	Game.s.ring1 = Game.s.ring1 or Game.flags.has("dawn")
	if Game.flags.has("dawn"):
		for l in ["ring2", "ring3", "ring4"]:
			Game.s.cleared[l] = true
	if Game.flags.has("cache"):                      # --cache: lost trophies at 0, 0, 40
		Game.s.cache = {"pos": [0, 0.2, 40], "items": {"fang": 2}}
	if Game.flags.has("sun"):                        # --sun: the last morning, Mother is awake
		Game.s.cleared["mother"] = true
	if Game.flags.has("open"):                       # --open: the gates of the rings are gone, the rooms have no seals
		for l in Game.LEVELS:
			for g in LevelBuilder.load_layout(l).get("gates", []):
				Game.s.doors[g.name] = true
	if Game.flags.has("lit"):
		for l in Game.LEVELS:
			for g in LevelBuilder.load_layout(l).lights:
				Game.set_lit(l, g.name)
	if Game.flags.has("beacons"):                    # --beacons: the old fires burn (one of three stays cold)
		for l in ["ring2", "ring3", "ring4"]:
			for b in Beacons.of(l).slice(1):
				Game.set_lit(l, b.name)
	var n := 0
	for stop in str(Game.flags.tour).split(";"):
		var id := stop.get_slice(":", 0)
		var a := stop.get_slice(":", 1).split_floats(",") if ":" in stop else PackedFloat64Array()
		if world.level_id != id or not world.playing:
			if world.playing:
				await world.go(id, "MARK_spawn")
			else:
				await world.start(id, "MARK_spawn")
		if a.size() >= 4:
			world.hero.teleport(Vector3(a[0], a[1], a[2]), a[3])
			if a.size() > 4:
				world.hero.cam_pitch = a[4]
		world.ui.root.visible = not Game.flags.has("nohud")
		if Game.flags.has("do"):                       # --do="sleeper.wake()": an expression on World before each picture, with --frames=<n> to wait
			var e := Expression.new()
			if e.parse(str(Game.flags.do)) == OK:
				e.execute([], world)
		for i in int(Game.flags.get("frames", 24)):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		n += 1
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://%s_%02d_%s.png" % [Game.flags.get("out", "renders/game/tour"), n, id]))
		print("TOUR %d %s draw calls %d primitives %d" % [n, stop, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
