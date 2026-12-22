extends "res://test.gd"
## Small scenes from the parts of stage 2 (task 8), next to the design text: not levels, only proof that the parts fit together.
## "-- phys" = collision probes.

func ground(tex: String, size := 60.0, y := 0.0, tint := Color.WHITE):
	var g := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(size, size); g.mesh = p; add_child(g); g.position.y = y
	var m := StandardMaterial3D.new(); m.albedo_texture = load("res://assets/textures/%s.jpg" % tex); m.normal_enabled = true; m.normal_texture = load("res://assets/textures/%s_n.jpg" % tex)
	m.uv1_scale = Vector3.ONE * size / 3.0; m.albedo_color = tint; m.roughness = 0.95; g.material_override = m
func water(y: float, size := 60.0):
	var g := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(size, size); g.mesh = p; add_child(g); g.position.y = y
	var m: ShaderMaterial = load("res://assets/materials/moat_water.tres").duplicate()      # the moat mirrors the castle; here is none
	m.set_shader_parameter("glow_strength", 0.0); m.set_shader_parameter("facade_z", 1000.0); m.set_shader_parameter("shallow", Color(0.05, 0.09, 0.07, 0.93)); m.set_shader_parameter("deep", Color(0.02, 0.05, 0.04, 0.98))
	m.set_shader_parameter("sky", Color(0.10, 0.17, 0.19)); g.material_override = m
func B(kind, x, y, z, yaw, clip, t := 0.2, curse := 1.0) -> Node3D:
	var n := CreatureVisuals.spawn(kind, curse); add_child(n); n.position = Vector3(x, y, z); n.rotation.y = deg_to_rad(yaw)
	var p: AnimationPlayer = CreatureVisuals.of(n).player; p.play(clip); p.seek(t * p.get_animation(clip).length, true); p.pause()
	return n
func hero(kind, x, y, z, yaw, clip):
	var n: Node3D = load("res://assets/characters/%s.gltf" % kind).instantiate(); add_child(n); n.position = Vector3(x, y, z); n.rotation.y = deg_to_rad(yaw)
	var p: AnimationPlayer = n.find_child("AnimationPlayer", true, false); p.play(clip); p.seek(0.3, true); p.pause()

func thicket():
	env(Color(0.35, 0.45, 0.75), 0.5, 0.022, Color(0.07, 0.10, 0.16), 0.9)
	ground("ground_litter", 80, 0, Color(0.6, 0.65, 0.6))
	P("giant_tree", -8.5, -0.3, -9, 20); P("giant_tree", 10, -0.3, -15, 140, 1.15); P("giant_tree", -17, -0.3, -20, 250, 1.2); P("giant_tree", 20, -0.3, -28, 70, 1.3)
	P("root_bridge", 1.0, -0.2, -6.5, 12); P("forester_hut", 7.2, -0.05, -5.0, -35); P("mushroom_giant", -4.6, 0, -2.4, 30); P("mushroom_giant", -7.0, 0, -1.2, 130, 0.7)
	P("mushroom_small", 2.4, 0, 0.6, -25); P("hollow_log", -1.6, 0, -11.0, 80); P("root_barrier", -0.5, 0, -19, 5); P("skull_lantern", 3.4, 0, -2.6, -25)
	for i in 16: P(["fern", "bush", "fern", "rock_moss"][i % 4], sin(i * 2.4) * (4.5 + i * 0.9), 0, -5 - cos(i * 2.4) * (4 + i * 0.8), i * 50.0)
	B("stag", -1.4, 0, -3.4, 18, "idle"); B("lynx", 1.9, 3.95, -6.35, -5, "idle"); B("owl", -5.4, 3.4, -5.0, 25, "idle", 0.45)
func swamp():
	env(Color(0.35, 0.5, 0.6), 0.5, 0.028, Color(0.08, 0.13, 0.14), 0.8)
	ground("ground_dirt", 80, -0.75, Color(0.35, 0.4, 0.3)); water(-0.05, 80)
	for i in 5: K("boardwalk_4" if i != 2 else "boardwalk_broken_4", 0, 0, 2 - i * 4.0)
	K("boardwalk_deck", 0, 0, -17.6); K("boardwalk_4", 3.6, 0, -17.6, 90); K("boardwalk_2", 6.6, 0, -17.6, 90); K("boardwalk_ramp", 0, 0, 4.8)
	P("sunken_house", -8.0, -0.6, -11, 40); P("sunken_house", 11, -1.4, -21, -50, 0.95); P("sunken_belfry", 7.0, -0.6, -10.5, -20); P("willow_dead", -5.0, -0.4, -3.5, 60); P("willow_dead", 9, -0.4, -2, 200, 0.9)
	P("boat_wreck", 3.1, -0.35, -2.2, 25); P("skull_lantern", -1.35, -0.2, -5.6, 30)
	for i in 14: P("reeds", (1.9 + (i % 5) * 1.3) * (1 if i % 2 else -1), -0.35, 2.5 - i * 1.7, i * 70.0, 0.8 + 0.1 * (i % 4))
	for i in 4:
		var w := Wisp.make(Color(0.45, 1.0, 0.7) if i != 3 else Color(0.4, 0.75, 1.0)); add_child(w); w.home = Vector3([-3.6, 3.8, -5.5, 5.4][i], 1.3 + 0.2 * i, [-7.5, -7.0, -13.0, -14.0][i]); w.seed_t = i
	B("drowned", 2.2, -0.65, -5.6, -20, "attack", 0.35); B("toad", -3.4, -0.35, -1.0, 40, "idle"); B("drowned", -2.6, -0.9, -10.0, 15, "idle")
func heart():
	env(Color(0.35, 0.42, 0.8), 0.5, 0.012, Color(0.09, 0.09, 0.20), 1.1)
	ground("ground_moss", 80, 0, Color(0.55, 0.6, 0.65)); K("dais_round", 0, 0, -8); K("ritual_circle", 0, 0.45, -8)
	for i in 4: P("moon_shard", 2.14 * cos(PI / 4 + i * PI / 2), 0.80, -8 + 2.14 * sin(PI / 4 + i * PI / 2), i * 90.0)
	for i in 7:
		var a := deg_to_rad(-180 + i * 30.0); P("standing_stone", 7.5 * cos(a), -0.1, -8 + 7.5 * sin(a), 90 - rad_to_deg(a) + 180, 0.85 + 0.12 * (i % 3))
	P("ruin_arch", 9.0, -0.1, -14, -30); P("ruin_wall", -10, -0.1, -12, 40); P("ruin_wall", -12, -0.1, -5, 80); P("stone_gate", 0, -0.1, -21, 0)
	P("grave_angel", -4.4, 0, -2.4, 30); P("tomb", 5.2, 0, -3.0, -60)
	for i in 6: P("gravestone", [-6.5, -7.6, -5.6, 6.6, 7.8, 8.6][i], -0.05, [-3.4, -1.6, -0.6, -1.2, -3.4, -5.4][i], [20, 40, 15, -15, -35, -50][i])
	B("knight", 3.2, 0, -4.0, -25, "idle"); B("shade", -2.9, 0, -3.8, 25, "idle"); B("shooter", 0, 0.55, -8.6, 0, "aim")
func observatory():
	env(Color(0.35, 0.42, 0.75), 0.35)
	K("floor_round9", 0, 0, 0); K("roof_dome9", 0, 0, 0)
	for i in 12: var a := deg_to_rad(i * 30.0); K("wall_r9_window" if i in [2, 10] else "wall_r9_plain", -4.5 * sin(a), 0, -4.5 * cos(a), i * 30.0)
	P("telescope", 0.3, 0, -1.4, 200); P("armillary", -2.9, 0, -1.6); P("desk", 3.0, 0, -1.7, -60); P("bookshelf", -3.5, 0, 0.6, 80); P("crystal_orb", 3.0, 1.0, -1.7, -60, 0.6); P("candelabrum", -1.9, 0, -3.3)
	hero("selena", 1.3, 0, -0.4, 150, "idle")
func rooms():
	env(Color(0.45, 0.42, 0.55), 0.3)
	for i in 4: for j in 2: K("floor_flag_4x4", i * 4 - 6, 0, j * 4 - 2); K("wall_4x4", i * 4 - 6, 0, -4)
	K("wall_4x4", -8, 0, -2, 90); K("wall_4x4", 8, 0, -2, -90)
	P("weapon_rack", -6.4, 0, -3.3); P("jacket_stand", -4.6, 0, -3.2); P("sword_bench", -2.6, 0, -2.9); P("training_dummy", -4.6, 0, -0.6, 15)
	P("potion_table", 1.2, 0, -3.2); P("potion_shelf", 2.9, 0, -3.6); P("cauldron", 4.4, 0, -2.8); P("wall_sconce", -0.6, 2.2, -3.98); P("wall_sconce", 5.6, 2.2, -3.98); P("wall_torch", -7.0, 2.3, -3.98)
	hero("leo", -1.3, 0, -1.5, -160, "idle"); P("crystal_orb", 6.6, 0.9, -2.9); P("table", 6.6, 0, -2.9, 0, 0.9)
func gallery():
	env(Color(0.4, 0.42, 0.6), 0.3)
	for i in 3: K("floor_checker_4x4", i * 4 - 4, 0, 0); K("wall_4x4", i * 4 - 4, 0, -2)
	for i in 6:
		var p := Portrait.make(Portrait.PEOPLE[i], 1.0 if i < 4 else 0.0); add_child(p); p.position = Vector3(-4.75 + i * 1.9, 2.05, -1.98)
	for i in 2: P("candelabrum", -5.7 + i * 11.4, 0, -1.2)
	hero("selena", 0.0, 0, 0.2, 180, "idle")
func mother_room():
	env(Color(0.35, 0.40, 0.8), 0.35)
	for i in 3: for j in 3: K("floor_checker_4x4", i * 4 - 4, 0, j * 4 - 4)
	K("wall_4x4", -4, 0, -6); K("wall_window_tall_4x8", 0, 0, -6); K("wall_4x4", 4, 0, -6)
	for z in [-4, 0]: K("wall_4x4", -6, 0, z, 90); K("wall_4x4", 6, 0, z, -90)
	K("dais_round", 0, 0, -2.6); P("mother_bed", 0, 0.45, -3.2); K("night_veil", 0, 0.45, -3.9)
	var m := B("mother", 0, 1.31, -3.2, 0, "sleep", 0.2, 0.0); CreatureVisuals.of(m).asleep = true; P("mother_blanket", 0, 1.31, -3.2)
	P("armor_stand", -4.6, 0, -4.8, 30); P("armillary", 4.6, 0, -4.4); P("candelabrum", -2.6, 0.15, -1.4); P("candelabrum", 2.6, 0.15, -1.4); P("crystal_orb", 3.9, 0.9, -1.2, -30); K("pedestal", 3.9, -0.2, -1.2)
	hero("selena", -1.9, 0.45, -2.3, 100, "idle"); hero("leo", 1.9, 0.45, -2.6, -105, "idle")

func _ready():
	tag = "compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "mobile"
	gain = 1.5
	if "phys" in OS.get_cmdline_user_args():
		K("boardwalk_4", 0, 0, 0); K("boardwalk_ramp", 10, 0, 0); K("ritual_circle", 20, 0, 0); K("dais_round", 30, 0, 0); P("root_bridge", 45, 0, 0); P("stone_gate", 60, 0, 0); P("ruin_arch", 75, 0, 0); P("hollow_log", 90, 0, 0); P("mother_bed", 105, 0, 0); P("giant_tree", 130, 0, 0)
		for i in 3: await get_tree().physics_frame
		print("walk top ", down(0.4, 0.3), "\nramp low/high ", down(10, 0.7), " | ", down(10, -0.7), "\nritual ", down(20, 0), "\ndais ", down(30, 0), " | ", down(33.3, 0), "\nbridge top ", down(45, 0), " foot ", down(40.3, 0))
		print("through the gate ", ray(Vector3(60, 1.2, 6), Vector3(60, 1.2, -6)), " | gate post ", ray(Vector3(62, 1.2, 6), Vector3(62, 1.2, -6)))
		for x in [-3.0, -2.0, -1.0, 0.0, 1.0, 2.0]: print("arch x ", x, " ", ray(Vector3(75 + x, 1.2, 6), Vector3(75 + x, 1.2, -6)))
		print("log side ", ray(Vector3(96, 1.1, 0), Vector3(84, 1.1, 0)), "\nbed ", down(105, 0), "\ntree ", ray(Vector3(130, 1.5, 20), Vector3(130, 1.5, 0)))
		get_tree().quit(); return
	thicket(); await shot("p2_thicket", Vector3(0.6, 2.0, 5.2), Vector3(-0.2, 2.9, -7), 66); clear()
	swamp(); await get_tree().create_timer(0.6).timeout; await shot("p2_swamp", Vector3(0.9, 2.3, 6.4), Vector3(0, 0.9, -7), 66); clear()
	heart(); await shot("p2_heart", Vector3(0.4, 2.2, 3.6), Vector3(0, 1.7, -8), 66); clear()
	observatory(); await shot("p2_observatory", Vector3(-0.6, 1.7, 3.9), Vector3(0.2, 2.5, -2), 80); clear()
	rooms(); await shot("p2_armoury", Vector3(-3.6, 1.8, 2.2), Vector3(-4.2, 1.2, -4), 72); await shot("p2_alchemy", Vector3(3.4, 1.8, 1.6), Vector3(3.6, 1.2, -4), 72); clear()
	gallery(); await shot("p2_gallery", Vector3(0.9, 1.9, 4.4), Vector3(0, 1.9, -2), 66); clear()
	mother_room(); await shot("p2_mother", Vector3(0.5, 2.7, 3.2), Vector3(0, 1.7, -4), 66); clear()
	print("DONE places"); get_tree().quit()
