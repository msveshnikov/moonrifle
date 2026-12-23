extends Node3D
## See run.sh. "-- clips": numbers only (headless). Otherwise screenshots <renderer>_<shot>.png.
const BEASTS := ["wolf", "fox", "bear", "hare", "squirrel", "hedgehog", "boar"]
var tag := "mobile"
var bad := 0


func clear():
	for c in get_children(): c.free()


func env(night: bool):
	var we := WorldEnvironment.new(); var en := Environment.new()
	en.background_mode = Environment.BG_COLOR
	en.background_color = Color(0.035, 0.05, 0.12) if night else Color(0.62, 0.55, 0.55)
	en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	en.ambient_light_color = Color(0.38, 0.45, 0.8) if night else Color(0.75, 0.72, 0.8)
	en.ambient_light_energy = 0.45 if night else 0.4
	en.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	en.glow_enabled = true; en.glow_intensity = 0.6
	we.environment = en; add_child(we)
	var d := DirectionalLight3D.new(); add_child(d); d.shadow_enabled = true
	d.light_color = Color(0.55, 0.68, 1) if night else Color(1.0, 0.86, 0.68)
	d.light_energy = 0.9 if night else 1.0
	d.rotation_degrees = Vector3(-38, 32, 0)
	var g := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(60, 60); g.mesh = p; add_child(g)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.10, 0.12, 0.09) if night else Color(0.24, 0.25, 0.17); m.roughness = 1; g.material_override = m


func shot(n, from: Vector3, to: Vector3, fov := 40.0):
	for a in OS.get_cmdline_user_args():                    # -- only=s2_crust,s2_family: just these pictures
		if a.begins_with("only=") and n not in a.substr(5).split(","): return
	var c := Camera3D.new(); add_child(c); c.fov = fov; c.position = from; c.look_at(to); c.current = true
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://%s_%s.png" % [tag, n])
	print("SHOT %s draws %d prims %d" % [n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	c.free()


func pose(n: Node3D, clip: String, t: float):
	var p: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
	p.play(clip); p.seek(t * p.get_animation(clip).length, true); p.pause()


func beast(kind: String, p: Vector3, yaw: float, curse: float, clip := "idle", t := 0.0) -> Node3D:
	var n := CreatureVisuals.spawn(kind, curse); add_child(n)
	n.position = p; n.rotation.y = deg_to_rad(yaw); pose(n, clip, t)
	return n


func selena(p: Vector3, yaw: float, clip: String, t: float, back := false) -> Node3D:
	var n: Node3D = load("res://assets/characters/selena.gltf").instantiate(); add_child(n)
	n.position = p; n.rotation.y = deg_to_rad(yaw)
	if back: n.find_child("WEAPON_rifle", true, false).reparent(n.find_child("SOCKET_back", true, false), false)
	pose(n, clip, t)
	return n


func check(kind: String):
	var d := CreatureVisuals.data(kind)
	var n: Node3D = load("res://assets/characters/%s.gltf" % kind).instantiate(); add_child(n)
	var p: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = n.find_child("Skeleton3D", true, false)
	CreatureVisuals.set_loops(p, d.clips)
	var out := []
	for c in d.clips:
		if not p.has_animation(c): printerr("MISSING ", kind, " ", c); bad += 1; continue
		var a := p.get_animation(c); var i: Dictionary = d.clips[c]
		if absf(a.length - i.length) > 0.06: printerr("LENGTH ", kind, " ", c, " ", a.length, " json ", i.length); bad += 1
		p.play(c); p.seek(0, true)
		var a0 := []; for b in sk.get_bone_count(): a0.append(sk.get_bone_global_pose(b))
		var moved := 0.0; var jump := 0.0
		p.seek(a.length * 0.4, true)
		for b in sk.get_bone_count(): moved = maxf(moved, a0[b].origin.distance_to(sk.get_bone_global_pose(b).origin) + a0[b].basis.x.normalized().distance_to(sk.get_bone_global_pose(b).basis.x.normalized()))
		if moved < 0.0005 and c not in ["aim", "statue"]: printerr("STILL ", kind, " ", c); bad += 1
		if i.loop:
			p.seek(a.length - 0.0005, true)
			for b in sk.get_bone_count(): jump = maxf(jump, a0[b].origin.distance_to(sk.get_bone_global_pose(b).origin))
			if jump > 0.01: printerr("LOOP SEAM ", kind, " ", c, " ", jump); bad += 1
		var s := "%s %.2f" % [c, a.length]
		if i.has("speed") and kind != "owl": s += " v=%.2f slide=%.3f" % [i.speed, slide(p, sk, a, i.speed)]
		out.append(s)
	for x in p.get_animation_list():
		if not d.clips.has(x): printerr("EXTRA ", kind, " ", x); bad += 1
	print(kind, ": ", ", ".join(out))
	for s in (["WEAK_spot", "MARK_eye_l", "MARK_eye_r", "MARK_mouth"] if d.has("weak_spot") else ["SOCKET_hand", "SOCKET_back", "WEAPON_rifle", "MARK_muzzle"] if kind == "selena" else ["MARK_eye_l", "MARK_eye_r"]):
		var m: Node3D = n.find_child(s, true, false)
		if m == null: printerr("NO SOCKET ", kind, " ", s); bad += 1
		elif s == "WEAK_spot":
			p.stop(); sk.reset_bone_poses(); sk.force_update_all_bone_transforms()
			var w: Array = d.weak_spot.rest_position
			print("   weak spot on ", m.get_parent().name, " off the skin point by %.3f, radius %.2f" % [m.global_position.distance_to(Vector3(w[0], w[1], w[2])), d.weak_spot.radius])
	n.free()


## The lowest foot bone must move backwards with exactly the ground speed.
func slide(p: AnimationPlayer, sk: Skeleton3D, a: Animation, speed: float) -> float:
	var feet := []
	for b in sk.get_bone_count():
		var nm := sk.get_bone_name(b)
		if nm.ends_with("_paw") or nm in ["L_Foot", "R_Foot"]: feet.append(b)
	var worst := 0.0; var n := int(a.length * 24.0)
	for f: int in feet:
		var P := []
		for i in n + 1:
			p.seek(minf(i / 24.0, a.length), true); P.append(sk.global_transform * sk.get_bone_global_pose(f).origin)
		var low := 1e9
		for v: Vector3 in P: low = minf(low, v.y)
		for i in n:
			if P[i].y < low + 0.006 and P[i + 1].y < low + 0.006: worst = maxf(worst, absf(P[i + 1].z - P[i].z + speed / 24.0))
	return worst


func _ready():
	if "clips" in OS.get_cmdline_user_args():
		for k in ["selena", "felix"] + BEASTS: check(k)
		print("CLIPS OK" if bad == 0 else "PROBLEMS %d" % bad); get_tree().quit(1 if bad else 0); return
	tag = "compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "mobile"
	for night in [true, false]:
		env(night)
		var c := 1.0 if night else 0.0
		beast("bear", Vector3(1.5, 0, -2.2), -12, c, "roar" if night else "idle", .5)
		beast("wolf", Vector3(-1.7, 0, -0.6), 28, c, "walk", .3)
		beast("boar", Vector3(-3.4, 0, -2.4), 40, c, "idle", .2)
		beast("fox", Vector3(0.1, 0, 0.3), -30, c, "walk", .4)
		beast("hare", Vector3(1.4, 0, 0.9), -50, c, "idle", 0)
		beast("squirrel", Vector3(2.5, 0, 0.4), -60, c, "idle", 0)
		beast("hedgehog", Vector3(-0.75, 0, 1.3), 30, c, "idle", 0)
		await shot("pack_" + ("night" if night else "dawn"), Vector3(0, 1.3, 5.6), Vector3(-0.35, .85, -0.6), 40)
		clear()
	# weak spots, each from the side where it is
	env(true)
	var cam := {"wolf": [20, 2.4], "fox": [25, 1.7], "bear": [12, 4.2], "hare": [115, 1.4], "squirrel": [130, 1.1], "hedgehog": [15, 1.1], "boar": [20, 2.4]}
	for k in BEASTS:
		var cl := "roar" if k == "bear" else "attack" if k == "hedgehog" else "idle"
		var n := beast(k, Vector3.ZERO, 0, 1, cl, .45 if k != "idle" else 0.0)
		for i in 2: await get_tree().process_frame
		var w := CreatureVisuals.of(n).weak_position(); var a := deg_to_rad(cam[k][0])
		await shot("weak_" + k, w + Vector3(sin(a), .18, cos(a)) * cam[k][1], w, 40)
		n.free()
	clear()
	env(true)
	selena(Vector3(-0.9, 0, 0), 35, "aim", 0); selena(Vector3(0.9, 0, 0), 150, "idle", .1, true)
	await shot("selena", Vector3(0, 1.4, 4.2), Vector3(0, 1.0, 0), 40)
	clear(); env(true)
	beast("felix", Vector3(-0.55, 0, 0), 25, 0, "idle", 0); beast("felix", Vector3(0.1, 0, 0), 0, 0, "sit_idle", .3); beast("felix", Vector3(0.75, 0, 0), -30, 0, "lie", .5)
	await shot("felix", Vector3(0, .6, 2.0), Vector3(0.1, .3, 0), 40)
	print("DONE test"); get_tree().quit()
