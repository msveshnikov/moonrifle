extends "res://test.gd"
## The beasts, bosses and the mother of stage 2. Same calls as test.gd: "-- clips" = numbers only, otherwise screenshots.
const NEW := ["stag", "lynx", "owl", "drowned", "toad", "crawler", "knight", "shade"]
const BOSSES := ["leshy", "mire", "shooter", "darkness"]


func sockets(kind: String):
	var d := CreatureVisuals.data(kind)
	var n := CreatureVisuals.spawn(kind, 1.0); add_child(n)
	var v := CreatureVisuals.of(n)
	if v.sockets.size() != (d.get("weak_spots", [0]).size() if d.has("weak_spot") else 0): printerr("WEAK SPOTS ", kind); bad += 1
	for s in d.get("shell", []):
		if not n.find_child(s.socket, true, false): printerr("NO SHELL ", kind, " ", s.socket); bad += 1
	for i in d.get("phases", []).size():
		v.set_phase(i)
		var w := v.weak_position()
		if v.weak_at(w, 0.05) != int(d.phases[i].weak[0]): printerr("WEAK AT ", kind, " ", i); bad += 1
	v.armor(); v.break_armor(-1, true); v.curse = 0.0; v.fade = 1.0; v.fade = 0.0
	n.free()


func strip(kind: String, clips: Array, from: Vector3, to: Vector3, gap: float, fov := 40.0, curse := 1.0):
	env(true)
	for i in clips.size():
		var n := beast(kind, Vector3((i - (clips.size() - 1) * 0.5) * gap, 0, 0), clips[i][2] if clips[i].size() > 2 else 25.0, curse, clips[i][0], clips[i][1])
		if CreatureVisuals.data(kind).has("phases"): CreatureVisuals.of(n).set_phase(mini(i, 2))
	await shot("s2_" + kind, from, to, fov)
	clear()


func _ready():
	if "clips" in OS.get_cmdline_user_args():
		for k in NEW + BOSSES + ["mother"]: check(k)
		for k in NEW + BOSSES + ["mother"]: sockets(k)
		print("STAGE2 OK" if bad == 0 else "PROBLEMS %d" % bad); get_tree().quit(1 if bad else 0); return
	tag = "compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "mobile"
	await strip("stag", [["idle", 0.2], ["charge", 0.3, 60.0], ["attack", 0.35, 60.0]], Vector3(0, 1.7, 8.2), Vector3(0, 1.2, 0), 2.7)
	await strip("lynx", [["idle", 0.2], ["pounce", 0.25, 50.0], ["pounce", 0.5, 50.0]], Vector3(0, 1.2, 5.4), Vector3(0, 0.75, 0), 1.9)
	await strip("owl", [["perch", 0.3], ["attack", 0.5, 20.0], ["idle", 0.5]], Vector3(0, 1.5, 7.2), Vector3(0, 1.0, 0), 2.6)
	await strip("drowned", [["idle", 0.2], ["walk", 0.4], ["attack", 0.45]], Vector3(0, 1.5, 5.6), Vector3(0, 1.0, 0), 1.7)
	await strip("toad", [["idle", 0.2], ["tongue", 0.5, 45.0], ["leap", 0.5]], Vector3(0, 1.7, 7.5), Vector3(0, 1.1, 0), 2.6)
	await strip("crawler", [["idle", 0.2], ["attack", 0.4, 45.0], ["emerge", 0.32]], Vector3(0, 1.7, 5.6), Vector3(0, 0.6, 0), 2.1)
	await strip("knight", [["statue", 0.0], ["idle", 0.2], ["attack", 0.4]], Vector3(0, 1.7, 6.4), Vector3(0, 1.2, 0), 2.1)
	await strip("shade", [["idle", 0.2], ["walk", 0.4], ["attack", 0.5]], Vector3(0, 1.5, 5.8), Vector3(0, 1.0, 0), 1.8)
	await strip("leshy", [["idle", 0.2, 10.0], ["roots", 0.4, 0.0], ["roar", 0.4, -10.0]], Vector3(0, 2.6, 15.5), Vector3(0, 2.1, 0), 5.0)
	await strip("mire", [["idle", 0.2, 10.0], ["slam", 0.2, 0.0], ["roar", 0.4, -10.0]], Vector3(0, 2.6, 15.0), Vector3(0, 1.9, 0), 4.6)
	await strip("shooter", [["idle", 0.2], ["aim", 0.2], ["aim_moon", 0.4, -20.0]], Vector3(0, 1.7, 6.0), Vector3(0, 1.15, 0), 2.1)
	await strip("darkness", [["idle", 0.2, 5.0], ["slam", 0.3, 0.0], ["wail", 0.5, -5.0]], Vector3(0, 2.6, 16.5), Vector3(0, 2.3, 0), 5.0)
	# by day: what the dawn leaves
	env(false)
	for i in NEW.size():
		var n := beast(NEW[i], Vector3((i % 4 - 1.5) * 2.7, 0, -3.2 * (1 - i / 4)), 15, 0.0, "statue" if NEW[i] == "knight" else "idle", 0.2)
		if NEW[i] == "knight": CreatureVisuals.of(n).set_petrify(1.0)
		if NEW[i] == "shade": CreatureVisuals.of(n).fade = 0.4
	await shot("s2_dawn", Vector3(0, 3.0, 9.6), Vector3(0, 0.9, -1.2), 42)
	clear(); env(true)
	# the crust on every kind that can wear it, the burst, the tongue, the wisps
	var ks := ["stag", "lynx", "toad", "crawler", "knight"]
	for i in ks.size():
		var n := beast(ks[i], Vector3((i - 2) * 2.3, 0, 0), 12, 1.0)
		CreatureVisuals.of(n).armor()
	await shot("s2_crust", Vector3(0, 1.9, 9.0), Vector3(0, 0.9, 0), 42)
	clear(); env(true)
	ks = ["owl", "lynx", "drowned", "shade", "knight"]        # the heads near: no plate may hide the eyes
	for i in ks.size():
		var n := beast(ks[i], Vector3((i - 2) * 1.35, [0.7, 1.0, 0.1, 0.1, -0.35][i], 0), 8, 1.0)
		CreatureVisuals.of(n).armor()
	await shot("s2_crust_eyes", Vector3(0, 1.6, 4.6), Vector3(0, 1.5, 0), 42)
	clear(); env(true)
	var l := beast("leshy", Vector3(-2.2, 0, 0), 8, 1.0); CreatureVisuals.of(l).armor([0, 1, 2])
	var l2 := beast("leshy", Vector3(2.6, 0, 0), -8, 1.0, "stagger", 0.4); CreatureVisuals.of(l2).set_phase(2)
	await shot("s2_leshy_crust", Vector3(0, 2.4, 10.0), Vector3(0, 2.1, 0), 40)
	clear(); env(true)
	var t := beast("toad", Vector3(-1.6, 0, 0), 70, 1.0, "tongue", 0.5)
	for i in 2: await get_tree().process_frame
	var tt := ToadTongue.lash(t, Vector3(2.4, 1.2, 1.0), 0.01, 5.0)
	for i in 3:
		var w := Wisp.make([Color(.45, 1, .75), Color(.4, .7, 1), Color(1, .25, .15)][i]); add_child(w); w.home = Vector3(-0.4 + i * 1.5, 1.6 + 0.3 * i, -0.8); w.seed_t = i
	await get_tree().create_timer(0.5).timeout
	await shot("s2_swamp_fx", Vector3(0.4, 1.6, 6.0), Vector3(0.4, 1.0, 0), 42)
	tt.free(); clear(); env(true)
	# the family
	var m := CreatureVisuals.spawn("mother", 0.0); add_child(m); pose(m, "idle", 0.1)
	selena(Vector3(-0.85, 0, 0), 12, "idle", .1, true)
	var leo: Node3D = load("res://assets/characters/leo.gltf").instantiate(); add_child(leo); leo.position = Vector3(0.9, 0, 0); leo.rotation.y = -0.2; pose(leo, "idle", .1)
	await shot("s2_family", Vector3(0, 1.5, 3.6), Vector3(0, 1.1, 0), 40)
	clear(); env(true)
	# the mother from near, awake: the face, the hands, the clips
	var lamp := OmniLight3D.new(); add_child(lamp); lamp.position = Vector3(1.2, 2.0, 1.4); lamp.light_color = Color(1, .75, .5); lamp.light_energy = 1.6
	var m2 := CreatureVisuals.spawn("mother", 0.0); add_child(m2); pose(m2, "idle", 0.1)
	await shot("s2_mother_awake", Vector3(0.12, 1.62, 0.75), Vector3(0, 1.56, 0), 32)
	await shot("s2_mother_hand", Vector3(0.75, 1.1, 0.75), Vector3(0.28, 0.95, 0.05), 30)
	m2.free()
	var mc := [["walk", 0.1, 40.0], ["walk", 0.6, 40.0], ["reach", 0.5, 20.0], ["hug", 0.3, 20.0]]
	for i in mc.size():
		var q := CreatureVisuals.spawn("mother", 0.0); add_child(q); q.position.x = (i - 1.5) * 1.15; q.rotation.y = deg_to_rad(mc[i][2]); pose(q, mc[i][0], mc[i][1])
	await shot("s2_mother_clips", Vector3(0, 1.5, 4.6), Vector3(0, 0.95, 0), 40)
	clear(); env(true)
	var bed: Node3D = load("res://assets/props/mother_bed.gltf").instantiate(); add_child(bed)
	var s := CreatureVisuals.spawn("mother", 0.0); add_child(s); CreatureVisuals.of(s).asleep = true; pose(s, "sleep", 0.2)
	s.position = Vector3(0, float(CreatureVisuals.data("mother").get("bed_y", 0.86)), 0.0)
	var bl: Node3D = load("res://assets/props/mother_blanket.gltf").instantiate(); add_child(bl); bl.position = s.position
	await shot("s2_mother_bed", Vector3(1.6, 2.4, 2.6), Vector3(0, 0.9, 0), 42)
	await shot("s2_mother_face", Vector3(0.55, 1.75, 0.35), Vector3(0, 1.0, -0.6), 34)
	bl.visible = false
	await shot("s2_mother_folded", Vector3(0.7, 1.9, 0.5), Vector3(0, 1.0, -0.1), 40)
	bl.visible = true; pose(s, "sit", 0.2)
	await shot("s2_mother_sit", Vector3(1.7, 1.9, 1.5), Vector3(0, 1.2, -0.2), 40)
	clear(); env(true)
	for i in 6:
		var p := Portrait.make(Portrait.PEOPLE[i], 1.0); add_child(p); p.position = Vector3((i - 2.5) * 1.4, 1.9, 0)
		var q := Portrait.make(Portrait.PEOPLE[i], 0.0); add_child(q); q.position = Vector3((i - 2.5) * 1.4, 3.8, 0)
	await shot("s2_portraits", Vector3(0, 2.8, 7.6), Vector3(0, 2.8, 0), 40)
	print("DONE stage2"); get_tree().quit()
