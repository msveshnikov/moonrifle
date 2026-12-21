extends Node3D
var cache := {}
var tag := "mobile"
func inst(path: String, p: Vector3, yaw := 0.0, s := 1.0) -> Node3D:
	if not cache.has(path):
		cache[path] = load(path)
	if cache[path] == null:
		printerr("NO ", path); return null
	var n: Node3D = cache[path].instantiate()
	add_child(n)
	n.position = p; n.rotation.y = deg_to_rad(yaw); n.scale = Vector3.ONE * s
	KitMaterials.apply(n)
	for l in n.find_children("*", "Light3D", true, false):
		l.light_energy *= gain
	return n
var gain := 1.0
func K(n, x, y, z, yaw := 0.0): return inst("res://assets/architecture/%s.gltf" % n, Vector3(x, y, z), yaw)
func P(n, x, y, z, yaw := 0.0, s := 1.0): return inst("res://assets/props/%s.gltf" % n, Vector3(x, y, z), yaw, s)
func clear():
	for c in get_children(): c.free()
func env(ambient: Color, e: float, fog := 0.0, fogc := Color.BLACK, moon := 0.0):
	var we := WorldEnvironment.new(); var en := Environment.new()
	en.background_mode = Environment.BG_COLOR; en.background_color = Color(0.03, 0.05, 0.13)
	en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; en.ambient_light_color = ambient; en.ambient_light_energy = e
	en.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	en.glow_enabled = true; en.glow_intensity = 0.5
	if fog > 0: en.fog_enabled = true; en.fog_density = fog; en.fog_light_color = fogc
	we.environment = en; add_child(we)
	if moon > 0:
		var d := DirectionalLight3D.new(); d.light_color = Color(0.55, 0.68, 1); d.light_energy = moon; d.shadow_enabled = true
		add_child(d); d.rotation_degrees = Vector3(-42, -35, 0)
func shot(n, from: Vector3, to: Vector3, fov := 65.0):
	var c := Camera3D.new(); add_child(c); c.fov = fov; c.position = from; c.look_at(to); c.current = true
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://%s_%s.png" % [tag, n])
	print("SHOT ", n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
func hall():
	env(Color(0.35, 0.42, 0.75), 0.35)
	for i in 3:
		for j in 3: K("floor_checker_4x4", i * 4 - 4, 0, j * 4 - 4)
	K("floor_medallion", 0, 0, 1); K("rug_runner_8", 4, 0, 0)
	# back wall (faces +Z): gate wall 8x8 + tall window
	K("wall_gate_8x8", -2, 0, -6); K("wall_window_tall_4x8", 4, 0, -6)
	# right wall faces -X (yaw -90)
	K("wall_door_4x4", 6, 0, -4, -90); K("wall_niche_4x4", 6, 0, 0, -90); K("wall_window_violet_4x4", 6, 0, 4, -90)
	K("wall_window_4x4", 6, 4, -4, -90); K("wall_door_4x4", 6, 4, 0, -90); K("wall_4x4", 6, 4, 4, -90)
	for z in [-4, 0, 4]: K("gallery_4", 6, 4, z, -90)
	# left wall
	K("wall_4x4", -6, 0, -4, 90); K("wall_4x4", -6, 0, 0, 90); K("wall_arch_4x4", -6, 0, 4, 90); K("wall_4x4_cornice", -6, 4, -4, 90); K("wall_window_lit_4x4", -6, 4, 0, 90); K("wall_4x4", -6, 4, 4, 90)
	K("pillar_8", 5, 0, -5.2); K("pedestal", -5, 0, -3); P("armor_stand", -5, 1.1, -3, 60)
	P("fireplace_grand", -4.7, 0, 0.6, 90); P("armchair", -2, 0, 2.6, -140); P("chandelier", 0, 7.2, 0); P("banner", -5.9, 7.6, -4, 90); P("portrait_lady", 5.95, 2.6, 2.0, -90)
	P("wall_sconce", 5.95, 2.2, -2, -90); P("candelabrum", 3.2, 0, -4.6); P("armillary", -3.4, 0, 4.4); K("brazier", 2.2, 0, 3.4)
	for x in [-4, 0, 4]:
		for z in [-4, 0, 4]: K("vault_4x4", x, 8, z)
	K("stairs_grand_left", 0, 0, 3.0, 0).visible = false
func forge():
	env(Color(0.5, 0.45, 0.5), 0.2)
	for i in 3:
		for j in 3: K("floor_flag_4x4", i * 4 - 4, 0, j * 4 - 4); K("cellar_vault_4x4", i * 4 - 4, 2.3, j * 4 - 4)
	for x in [-2, 2]:
		for z in [-2, 2]: K("pillar_cellar", x, 0, z)
	K("wall_cellar_4x4", -4, 0, -6); K("wall_door_cellar_4x4", 0, 0, -6); K("wall_cellar_4x4", 4, 0, -6)
	for z in [-4, 0, 4]: K("wall_cellar_4x4", -6, 0, z, 90)
	K("wall_window_small_cellar_4x4", 6, 0, -4, -90); K("wall_cellar_4x4", 6, 0, 0, -90); K("wall_cellar_4x4", 6, 0, 4, -90)
	P("cauldron", 0, 0, -2.6); P("anvil", 3.6, 0, -1.2, -25); P("bullet_rack", 4.2, 0.98, 1.6, -30); P("forge_table", 4.4, 0, 1.6, -60)
	P("potion_shelf", -3.6, 0, -5.4); P("trophy_shelf", -5.4, 0, -2.6, 90); P("barrel", 5, 0, -4.6); P("wall_torch", -1.9, 2.0, -5.98); P("wall_torch", 1.9, 2.0, -5.98)
	P("lantern_hanging", 0, 3.7, 1.2); K("chain_hook", -2.6, 3.6, -3.6); P("workbench", -4.6, 0, 1.4, 90); P("crystal_cluster", 5.1, 0, -2.8)
func bedroom():
	env(Color(0.35, 0.42, 0.75), 0.35)
	K("floor_round9", 0, 0, 0); K("roof_round9", 0, 4, 0); K("rug_round", 0.4, 0.01, 0.4)
	for i in 12:
		var a := deg_to_rad(i * 30.0)
		K("wall_r9_window" if i in [1, 11, 3] else "wall_r9_door" if i == 9 else "wall_r9_plain", -4.5 * sin(a), 0, -4.5 * cos(a), i * 30.0)
	P("bed", 0, 0, -2.9); P("nightstand", 1.5, 0, -3.6); P("candle_trio", 1.5, 0.68, -3.6); P("wardrobe", -3.3, 0, 1.6, 115); P("desk", 3.4, 0, -1.9, -60)
	P("chair", 2.7, 0, -1.5, 120); P("fireplace", -3.3, 0, -1.7, 60); P("chest", 0.2, 0, -1.1); P("armchair", -1.6, 0, 1.2, -160)
func greenhouse():
	env(Color(0.35, 0.5, 0.75), 0.5, 0.0, Color.BLACK, 0.6)
	K("floor_round14", 0, 0, 0); K("greenhouse_shell", 0, 0, 0); P("fountain", 0, 0, 0)
	for i in 8:
		var a := deg_to_rad(i * 45.0 + 22.5)
		P(["planter_box", "fire_plant", "planter_box", "burst_pod", "clay_pots", "planter_box", "fire_plant", "burst_pod"][i], -5.2 * sin(a), 0, -5.2 * cos(a), i * 45.0 + 22.5)
	P("workbench", 3.4, 0, -4.4, -38); P("lantern_hanging", 0, 5, 3); P("ivy_hanging", -4.6, 4.2, -4.6, 45)
func library():
	env(Color(0.45, 0.42, 0.55), 0.3)
	for i in 4:
		for j in 3: K("floor_wood_4x4", i * 4 - 6, 0, j * 4 - 4); K("ceiling_beams_4x4", i * 4 - 6, 8, j * 4 - 4)
	for y in [0, 4]:
		for i in 4: K("wall_window_4x4" if y == 4 and i in [1, 2] else "wall_4x4", i * 4 - 6, y, -6)
		for j in 3: K("wall_4x4", -8, y, j * 4 - 4, 90); K("wall_4x4", 8, y, j * 4 - 4, -90)
	for i in 4: K("gallery_4", i * 4 - 6, 4, -6)
	for i in 2: K("gallery_4", -8, 4, i * 4 - 2, 90)
	K("gallery_corner_2x2", -8, 4, -6)
	for x in [-6, -2.8, 2.8, 6]: P("bookcase_wide", x, 0, -5.4)
	P("bookcase_wide", -7.4, 0, -1.5, 90); P("bookshelf", -7.6, 0, 1.4, 90); P("bookshelf", -2, 4, -5.6); P("bookshelf", 4, 4, -5.6)
	P("rune_bench", 1.5, 0, 0.5); P("lectern", -1.6, 0, -1.4, 20); P("armillary", 4.6, 0, -1); P("bust", 0, 0, -5.2); P("book_pile", 3.2, 0, 1.4); K("rug_runner_4", -3.6, 0.01, 1)
	P("wall_sconce", 0, 2.4, -5.98); P("candles_melted", 0.9, 1.0, 0.4); P("chandelier", 0, 7.6, -1); K("stairs_spiral", 5.8, 0, 3.5); K("ladder", -4.4, 0, -4.6)
func outside():
	env(Color(0.35, 0.45, 0.8), 0.45, 0.006, Color(0.10, 0.08, 0.2), 0.9)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/levels/outside_kit.json"))
	for k in d.kit: K(k, 0, 0, 0)
	for i in d.instances: P(i.asset, i.pos[0], i.pos[1], i.pos[2], i.yaw, i.scale)
	print("BODIES ", find_children("*", "StaticBody3D", true, false).size(), " LIGHTS ", find_children("*", "Light3D", true, false).size())
	var l = find_children("INT_gateleaf_L", "Node3D", true, false); l[0].rotation.y = deg_to_rad(32)
func ray(a: Vector3, b: Vector3) -> String:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
	return "-" if r.is_empty() else "%.2f,%.2f,%.2f n%.1f %s" % [r.position.x, r.position.y, r.position.z, r.normal.y, r.collider.get_parent().name + "/" + r.collider.name]
func down(x, z, y := 12.0) -> String: return ray(Vector3(x, y, z), Vector3(x, -12, z))
func phys():
	outside()
	for i in 3: await get_tree().physics_frame
	for z in [2, 6, 13, 20, 24.8, 26, 30, 47, 63, 90]: print("down z=", z, " ", down(0.3, z, 5.0))
	for x in [-60, -30, 30, 60]: print("east/west ", x, " ", ray(Vector3(0, 6, 70), Vector3(x, 6, 70)))
	print("to moat ", ray(Vector3(20, 3, 40), Vector3(20, 3, 0)), " | bridge side ", ray(Vector3(0, 1.0, 10), Vector3(10, 1.0, 10)), " | over parapet ", ray(Vector3(0, 3, 10), Vector3(10, 3, 10)))
	print("ring2 ", ray(Vector3(2.5, 2, 90), Vector3(2.5, 2, 110)), " | gate leaf ", ray(Vector3(1, 1.5, 5), Vector3(1, 1.5, -20)))
	for n in ["bridge/door gap"]: print("land seam ", ray(Vector3(0, 2, 30), Vector3(0, 0.6, -0.5)))
	clear()
	var k := 0
	for n in ["stairs_3x4", "stairs_grand_left", "stairs_grand_right", "stairs_spiral", "gallery_curve_90", "wall_door_4x4", "greenhouse_shell", "gallery_4"]: K(n, k * 30, 0, 0); k += 1
	for i in 3: await get_tree().physics_frame
	for z in [-0.5, -3, -5.9]: print("stairs_3x4 ", down(0, z))
	for d in [2, 25, 50, 75, 98]:
		var a := deg_to_rad(d)
		print("grand L ", d, " ", down(30 + 4.2 * cos(a), -4.2 * sin(a)), " R ", down(60 + 4.2 * cos(a), 4.2 * sin(a)))
	for d in [2, 90, 180, 270, 320]: print("spiral ", d, " ", down(90 + 1.2 * cos(deg_to_rad(d)), -1.2 * sin(deg_to_rad(d))))
	print("curve gallery ", down(120 + 4 * cos(0.7), -4 * sin(0.7)), " gallery ", down(210, 1.0))
	print("door ", ray(Vector3(150, 1.2, 3), Vector3(150, 1.2, -3)), " | greenhouse door ", ray(Vector3(180, 1.2, 12), Vector3(180, 1.2, 0)), " wall ", ray(Vector3(180, 1.2, 0), Vector3(170, 1.2, 0)))
	var leaf: Node3D = find_children("INT_door", "Node3D", true, false)[0]
	leaf.rotation.y = deg_to_rad(95); for i in 2: await get_tree().physics_frame
	print("door open ", ray(Vector3(150, 1.2, 3), Vector3(150, 1.2, -3)))
func _ready():
	tag = "compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "mobile"
	var names := DirAccess.get_files_at("res://assets/props")
	for dir in ["props", "architecture"]:
		for f in DirAccess.get_files_at("res://assets/" + dir):
			if f.ends_with(".gltf") and load("res://assets/%s/%s" % [dir, f]) == null: printerr("BAD ", f)
	gain = 1.5
	if "phys" in OS.get_cmdline_user_args():
		await phys(); get_tree().quit(); return
	if not "out" in OS.get_cmdline_user_args():
		hall(); await shot("hall", Vector3(-3.5, 2.6, 5.7), Vector3(1.4, 2.7, -4)); await shot("hall2", Vector3(3.6, 5.8, 5.6), Vector3(-3, 1.5, -3), 75); clear()
		forge(); await shot("forge", Vector3(1.6, 1.9, 5.4), Vector3(-0.3, 1.3, -3), 70); clear()
	if "rooms" in OS.get_cmdline_user_args():
		bedroom(); await shot("bedroom", Vector3(1.2, 2.3, 3.7), Vector3(-0.6, 1.3, -3), 80); clear()
		greenhouse(); await shot("greenhouse", Vector3(1.5, 2.2, 6.2), Vector3(0, 2.6, -3), 78); clear()
		library(); await shot("library", Vector3(3, 3.0, 5.8), Vector3(-1.5, 2.8, -4), 78); clear()
		get_tree().quit(); return
	gain = 2.0
	outside()
	await shot("out1", Vector3(-3.6, 3.4, 42.5), Vector3(3.5, 11.5, -6), 62)
	await shot("out2", Vector3(24, -1.5, 23), Vector3(0, 1, 2), 60)
	await shot("out3", Vector3(1, 2.2, 56), Vector3(1, 6, 0), 60)
	await shot("out4", Vector3(0, 2.4, 6), Vector3(-1, 0.5, 40), 65)
	print("DONE test"); get_tree().quit()
