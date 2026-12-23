extends Node3D
## Level check. Arguments after "--":
##   shots [level] [preset] [camera]   screenshots of every camera in every preset -> shots/<renderer>_<level>_<camera>_<preset>.png
##   map                               top-down plan of `outside` -> outside_map.png
##                                     (with Felix, beasts and effects, and the cameras of <level>_population.json; "empty" leaves them out)
##   sweep [level] [preset] [camera]   "the room lights up" as a strip of frames -> shots/<renderer>_sweep_<n>.png (run with --fixed-fps 30)
##   bursts                            the one-shot effects a moment after their event -> shots/<renderer>_burst_<n>.png (--fixed-fps 30)
##   pop                               posts, spawn places, walks and flights of the population, names of effects and clips
##   walk                              markers stand on the floor, a body walks the routes, lights per mesh, node counts
const IDS := ["hall", "bedroom", "forge", "greenhouse", "library", "outside", "ring2"]
var tag := "mobile"
var fails := 0


func _ready() -> void:
	tag = "compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "mobile"
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] == "walk":
		await walk(a.slice(1))
	elif a.size() > 0 and a[0] == "pop":
		await pop_check()
	elif a.size() > 0 and a[0] == "bursts":
		await bursts()
	elif a.size() > 0 and a[0] == "sweep":
		await sweep(a.slice(1))
	elif "map" in a:
		await map()
	else:
		await shots(a.slice(1))
	get_tree().quit(1 if fails else 0)


func shots(f: PackedStringArray) -> void:
	DirAccess.make_dir_absolute("res://shots")
	var empty := "empty" in f
	var cam := Camera3D.new()
	add_child(cam)
	cam.far = 600.0
	for id in IDS:
		if f.size() > 0 and f[0] != "all" and not id in f[0].split(","):
			continue
		var lv := LevelBuilder.build(id)
		add_child(lv)
		var d: Dictionary = lv.get_meta("layout")
		var pop: Population = null
		for p in d.lighting.presets:
			if f.size() > 1 and f[1] != "all" and f[1] != p:
				continue
			LevelBuilder.apply_preset(lv, p)
			if not empty:
				if pop == null:
					pop = Population.add_to(lv)
				pop.apply_preset(p)
				pop.spawn_all()
			for c in d.cameras + ([] if empty else pop.data.cameras.map(func(q): return q.merged({"name": "pop_" + q.name}, true))):
				if f.size() > 2 and f[2] != "all" and not c.name.match(f[2]):
					continue
				if c.has("presets") and not p in c.presets:
					continue
				cam.fov = c.fov
				cam.look_at_from_position(LevelBuilder.v3(c.pos), LevelBuilder.v3(c.target))
				cam.keep_aspect = Camera3D.KEEP_WIDTH
				cam.current = true
				for i in 5:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var fn := "%s_%s_%s_%s" % [tag, id, c.name, p]
				get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % fn)
				print("SHOT %-40s draws %5d prims %8d" % [fn, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		lv.free()


func sweep(f: PackedStringArray) -> void:
	DirAccess.make_dir_absolute("res://shots")
	var id := f[0] if f.size() > 0 else "hall"
	var lv := LevelBuilder.build(id)
	add_child(lv)
	LevelBuilder.apply_preset(lv, f[1] if f.size() > 1 else "dark_room")
	Population.add_to(lv).spawn_all()
	var cam := Camera3D.new()
	add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	for c in lv.get_meta("layout").cameras:
		if c.name == (f[2] if f.size() > 2 else "from_gate"):
			cam.fov = c.fov
			cam.look_at_from_position(LevelBuilder.v3(c.pos), LevelBuilder.v3(c.target))
	cam.current = true
	for i in 5:
		await get_tree().process_frame
	var groups: Array = lv.get_meta("layout").lights.map(func(g): return g.name)
	Effects.light_sweep(lv, groups + ["base"], "lit_room")
	for i in 73:
		if i % 12 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/%s_sweep_%d.png" % [tag, i / 12])
		await get_tree().process_frame
	print("SHOT sweep ", id)


## [level, preset, camera of the population, event, frames to wait, place]
const BURSTS := [
	["forge", "night", "cauldron", "station:INT_station_cauldron", 14, null], ["forge", "night", "anvil", "station:INT_station_anvil", 6, null],
	["greenhouse", "lit_room", "fountain", "station:INT_station_burstpod", 10, null], ["library", "dark_room", "lectern", "station:INT_station_lectern", 14, null],
	["outside", "night", "wolf", "beast_killed", 10, "beast"], ["outside", "night", "hare", "drop:acorn", 45, "ground"], ["outside", "night", "bear", "drop:cache", 45, "ground"]]


func bursts() -> void:
	DirAccess.make_dir_absolute("res://shots")
	var cam := Camera3D.new()
	add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	var last := ""
	var lv: Node3D
	var pop: Population
	for n in BURSTS.size():
		var b: Array = BURSTS[n]
		if b[0] != last:
			if lv:
				lv.free()
			last = b[0]
			lv = LevelBuilder.build(b[0])
			add_child(lv)
			LevelBuilder.apply_preset(lv, b[1])
			pop = Population.add_to(lv)
			pop.spawn_all()
		for c in pop.data.cameras:
			if c.name == b[2]:
				cam.fov = c.fov
				cam.look_at_from_position(LevelBuilder.v3(c.pos), LevelBuilder.v3(c.target))
		cam.current = true
		for i in 4:
			await get_tree().process_frame
		var at := Vector3.INF
		if b[5] != null:
			for q in pop.beasts:
				if q.name.begins_with("ZONE_" + b[2]):
					at = CreatureVisuals.of(q).weak_position() if b[5] == "beast" else q.global_position + cam.global_basis.x * 0.9 + Vector3.UP * 0.1
					break
		if b[3].begins_with("drop:"):
			pop.drop(b[3].get_slice(":", 1), at)
		else:
			pop.trigger(b[3], at)
		for i in int(b[4]):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/%s_burst_%d.png" % [tag, n])
		print("SHOT burst ", b[3])


func map() -> void:
	var lv := LevelBuilder.build("outside")
	add_child(lv)
	LevelBuilder.apply_preset(lv, "night")
	var d: Dictionary = lv.get_meta("layout")
	var e: Environment = lv.get_node("Environment").environment
	e.fog_enabled = false
	e.glow_enabled = false
	e.ambient_light_energy = 1.9
	e.ambient_light_color = Color(0.72, 0.76, 1.0)
	for m in lv.find_children("MM_*", "MultiMeshInstance3D", true, false):
		m.visibility_range_end = 0.0
	lv.get_node("FX").visible = false
	var sun: DirectionalLight3D = lv.get_node("Sun")
	sun.shadow_enabled = false
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.5, -1.0, 0.45))
	var x: Array = d.rect.x
	var z: Array = d.rect.z
	var vp := SubViewport.new()          # resizing the window under xvfb can hang the exit
	vp.size = Vector2i((x[1] - x[0]) * 8, (z[1] - z[0]) * 8)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = x[1] - x[0]
	cam.far = 400.0
	cam.position = Vector3((x[0] + x[1]) / 2.0, 200, (z[0] + z[1]) / 2.0)
	cam.rotation_degrees.x = -90
	cam.current = true
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://outside_map.png")
	print("MAP ", vp.size)


# ------------------------------------------------------------------ physics
func fail(s: String) -> void:
	fails += 1
	print("FAIL ", s)


func capsule_free(p: Vector3, size := [0.32, 1.6]) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = size[0]
	c.height = maxf(size[1], size[0] * 2.0)
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (c.height / 2.0 + 0.15))
	var r := get_world_3d().direct_space_state.intersect_shape(q, 4)
	return ", ".join(r.map(func(h): return str(h.collider.get_parent().name) + "/" + str(h.collider.name)))


func floor_y(p: Vector3) -> float:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 3.0))
	return r.position.y if r else -999.0


const ROUTES := {
	"hall": [["gate to bedroom", [0, 0, 12], [6.8, 0, 2], [8.2, 0, -6.2], [8.2, 0, -8], [7.4, 1.5, -10.2], [5.6, 3, -11.4], [3.2, 4, -11.7], [0, 4, -13.6]],
		["gate to bedroom, west", [0, 0, 12], [-4.6, 0, 2], [-5.0, 0, -3.4], [-8.2, 0, -5.6], [-8.2, 0, -8], [-7.4, 1.5, -10.2], [-5.6, 3, -11.4], [-3.2, 4, -11.7], [0, 4, -13.6]],
		["landing to library", [0, 4, -13.6], [9, 4, -14], [11, 4, -14], [11, 4, -6], [10.7, 4, 0]],
		["landing to sealed west", [0, 4, -13.6], [-9, 4, -14], [-11, 4, -14], [-10.7, 4, -6]],
		["gate to forge", [0, 0, 12], [0, 0, -13], [0, 0, -15.2], [0, -2, -20], [0, -2, -21.6]],
		["gate to greenhouse", [0, 0, 12], [4, 0, 3], [10.6, 0, 0]]],
	"bedroom": [["door to bed", [2.8, 0, 0], [.6, 0, .2], [-.6, 0, -1.8], [-1.2, 0, -2.5]], ["bed to fire", [-1.2, 0, -2.5], [.4, 0, 0], [1.4, 0, 1.2]]],
	"forge": [["door to cauldron", [6, 2, -12.3], [6, 2, -10.3], [6, 0, -6], [5.8, 0, -4.4], [2.4, 0, -1.2], [0, 0, .7]], ["cauldron to anvil", [0, 0, .7], [1.0, 0, 3.9], [2.46, 0, 3.72]],
		["to the trophies", [0, 0, .7], [-3, 0, .4], [-4.0, 0, -1.0], [-6.2, 0, -1.0]]],
	"greenhouse": [["round the fountain", [0, 0, 5.2], [-2, 0, 1], [-2.6, 0, -1.8], [-1.2, 0, -3.6], [2, 0, -4.6], [3.6, 0, -1.6], [3.2, 0, 2], [0, 0, 5]]],
	"library": [["door to tier 2", [-2, 0, 4.2], [-1.6, 0, 1.4], [-1.6, 0, -3], [-4.6, 0, -3.3], [-5.3, 0, -2.4], "spiral", [-5.6, 4, -1.2], [-7, 4, -1]],
		["tier 2 to tier 3", [-7, 4, -1], [-7, 4, 5], [2.9, 4, 5], [5.3, 4, 3.4], [5.3, 4, 2.4], "spiral2", [5.6, 8, 1.2], [6.6, 8, 1], [6.6, 8, 5], [-6.6, 8, 5], [-6.8, 8, -5]],
		["door to lectern", [-2, 0, 4.2], [.6, 0, 3.2], [1.5, 0, 1.0], [1.55, 0, -1.4]]],
	"outside": [["gate to cross", [0, 0, 3], [0, 0, 24], [-1, 0, 30], [-5, 0, 38], [-2, 0, 47], [6, 0, 54], [7, 0, 63], [-1, 0, 71], [-9, 0, 79], [-6, 0, 90]],
		["to the bear", [-1, 0, 71], [12, 0, 77], [26, 0, 84]], ["to the wolves", [-2, 0, 47], [-14, 0, 50], [-27, 0, 54], [-37, 0, 62]], ["to the foxes", [6, 0, 54], [15, 0, 56], [27, 0, 52], [36, 0, 44]]],
}


func walk(f: PackedStringArray) -> void:
	for id in IDS:
		if f.size() > 0 and f[0] != "all" and not id in f[0].split(","):
			continue
		var lv := LevelBuilder.build(id)
		add_child(lv)
		LevelBuilder.apply_preset(lv, lv.get_meta("layout").lighting.presets.keys()[-1] if id != "outside" else "night")
		for i in 3:
			await get_tree().physics_frame
		var d: Dictionary = lv.get_meta("layout")
		# markers and the standing spots of doors and stations
		var spots := []
		for m in d.markers:
			spots.append([m.name, LevelBuilder.v3(m.pos), m.has("surface") or "felix" in m.name, "beast" in m.name])
		for s in d.stations:
			spots.append([s.name, LevelBuilder.v3(s.stand), false, false])
		for s in d.doors:
			spots.append([s.name + " use", LevelBuilder.v3(s.use), false, false])
		for s in spots:
			if s[0] == "MARK_rifle":
				continue
			var y := floor_y(s[1])
			var tol := 0.35 if s[3] or s[2] else 0.12
			if absf(y - s[1].y) > tol:
				fail("%s %s: floor at %.2f, marker at %.2f" % [id, s[0], y, s[1].y])
			if not s[2]:
				var hit := capsule_free(Vector3(s[1].x, maxf(y, s[1].y), s[1].z))
				if hit != "":
					fail("%s %s: blocked by %s" % [id, s[0], hit])
		# omni and spot lights per mesh (Mobile and Compatibility apply 8 of each)
		var lights: Array = lv.find_children("*", "Light3D", true, false).filter(func(l): return not l is DirectionalLight3D and l.is_visible_in_tree())
		var worst := {}
		var over := 0
		for m in lv.find_children("*", "GeometryInstance3D", true, false):
			var box: AABB = m.global_transform * m.get_aabb()
			var o := 0
			var s := 0
			var who := []
			for l in lights:
				if l.light_cull_mask & m.layers == 0:
					continue
				if l is OmniLight3D and _near(box, l.global_position) < l.omni_range:
					o += 1
					who.append("%s/%s" % [l.get_parent().name, l.name])
				elif l is SpotLight3D and _near(box, l.global_position) < l.spot_range:
					s += 1
			if o > 8 or s > 8:
				over += 1
				var nm := str(m.get_parent().name)
				worst[nm] = maxi(worst.get(nm, 0), maxi(o, s))
				if "verbose" in OS.get_cmdline_user_args():
					print("  many lights: %s <- %s" % [nm, ", ".join(who)])
		var nm2 := worst.keys()
		nm2.sort_custom(func(a, b): return worst[a] > worst[b])
		print("LEVEL %s: %d nodes, %d lights on, meshes with more than 8 lights: %d %s" % [id, lv.find_children("*", "Node", true, false).size(), lights.size(), over,
			", ".join(nm2.slice(0, 8).map(func(k): return "%s %d" % [k, worst[k]]))])
		for r in ROUTES.get(id, []):
			await _route(id, r)
		if id == "outside":
			await _borders()
		lv.free()
		for i in 2:
			await get_tree().physics_frame
	print("WALK ", "FAILED %d" % fails if fails else "OK")


## Body sizes: radius, height.
const BODIES := {"felix": [0.14, 0.34], "hare": [0.18, 0.45], "squirrel": [0.13, 0.3], "hedgehog": [0.15, 0.3], "fox": [0.26, 0.65], "wolf": [0.34, 0.95],
	"boar": [0.36, 0.95], "bear": [0.6, 1.5]}


func pop_check() -> void:
	for id in IDS:
		var lv := LevelBuilder.build(id)
		add_child(lv)
		LevelBuilder.apply_preset(lv, "night")
		var pop := Population.add_to(lv)
		for i in 3:
			await get_tree().physics_frame
		var systems := lv.find_children("*", "GPUParticles3D", true, false)
		var n := 0
		for p in systems:
			n += p.amount if p.is_visible_in_tree() and p.emitting else 0
			if not p.process_material or not p.draw_pass_1.material.albedo_texture:
				fail("%s %s: effect without material" % [id, p.name])
		print("LEVEL %s: %d particle systems, %d particles at night, %d halos" % [id, systems.size(), n, lv.find_children("FXL_halo*", "MeshInstance3D", true, false).size()])
		for t in pop.data.triggers:
			if not Effects.has(t.kind):
				fail("%s trigger %s: no effect %s" % [id, t.on, t.kind])
		var clips: Dictionary = CreatureVisuals.data("felix").clips
		for a in pop.data.actors:
			var b := Population.behaviour(a.behaviour)
			for c in b.clips + b.get("extra", []) + [a.clip]:
				if not clips.has(c):
					fail("%s %s: Felix has no clip %s" % [id, a.name, c])
			var p := LevelBuilder.v3(a.pos)
			var on: Dictionary = {}
			for m in lv.get_meta("layout").markers:
				if m.name == a.get("marker", ""):
					on = m
			if not on.has("surface"):
				if absf(floor_y(p) - p.y) > 0.06:
					fail("%s %s: floor at %.2f, post at %.2f" % [id, a.name, floor_y(p), p.y])
				var hit := capsule_free(p, BODIES.felix)
				if hit != "":
					fail("%s %s: blocked by %s" % [id, a.name, hit])
			if a.has("path"):
				await _route(id, [a.name] + a.path + [a.path[0]], BODIES.felix)
		for z in pop.data.get("zones", []):
			var size: Array = BODIES[z.who]
			var info: Dictionary = CreatureVisuals.data(z.who).clips
			for bn in [z.behaviour, z.dawn.behaviour]:
				var b := Population.behaviour(bn)
				var used: Array = b.get("clips", []).duplicate()
				for q in ["curl_clip", "windup_clip", "charge_clip", "stun_clip"]:
					if b.has(q):
						used.append(b[q])
				if b.has("roar"):
					used.append(b.roar.clip)
				for c in used:
					if not info.has(c):
						fail("%s: %s has no clip %s" % [z.name, z.who, c])
			if z.members.size() != int(z.count):
				fail("%s: %d places for %d beasts" % [z.name, z.members.size(), z.count])
			for m in z.members:
				var p := LevelBuilder.v3(m.pos)
				var y := floor_y(p)
				if absf(y - p.y) > 0.25:
					fail("%s: ground at %.2f, place at %.2f" % [z.name, y, p.y])
				var hit := capsule_free(Vector3(p.x, maxf(y, p.y) + 0.1, p.z), size)
				if hit != "":
					fail("%s: place %s blocked by %s" % [z.name, p, hit])
				await _route(id, [z.name + " joins", m.pos, z.wander[0]], size)
			await _route(id, [z.name + " walks"] + z.wander + [z.wander[0]], size)
			for q in z.get("flee_to", []):
				await _route(id, [z.name + " flees", z.pos, q], size)
		lv.free()
		for i in 2:
			await get_tree().physics_frame
	print("POP ", "FAILED %d" % fails if fails else "OK")


static func _near(b: AABB, p: Vector3) -> float:
	return p.distance_to(p.clamp(b.position, b.end))


func _body(p: Vector3, size := [0.32, 1.75]) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	var s := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = size[0]
	c.height = maxf(size[1], size[0] * 2.0)
	s.shape = c
	s.position.y = c.height / 2.0
	b.add_child(s)
	b.floor_max_angle = deg_to_rad(50)
	b.floor_snap_length = 0.4
	add_child(b)
	b.global_position = p + Vector3.UP * 0.05
	return b


## Walks along the points; only x and z steer, gravity and ramps do the rest. The height is compared at the last point.
func _route(id: String, r0: Array, size := [0.32, 1.75]) -> void:
	var r := []
	for q in r0:                              # a spiral stair as points on its walking line, radius 1.3
		if q is String and q in ["spiral", "spiral2"]:
			for k in 12:
				var a := deg_to_rad(4.0 + 29.0 * k)
				r.append([-4 - 1.3 * cos(a), 0, -1 + 1.3 * sin(a)] if q == "spiral" else [4 + 1.3 * cos(a), 0, 1 - 1.3 * sin(a)])
		else:
			r.append(q)
	var b := _body(Vector3(r[1][0], r[1][1] + (0.3 if id == "outside" else 0.0), r[1][2]), size)
	var low := INF
	for k in range(2, r.size()):
		var t := Vector2(r[k][0], r[k][2])
		var stuck := 0.0
		var best := INF
		while true:
			await get_tree().physics_frame
			var p := Vector2(b.global_position.x, b.global_position.z)
			var dist := p.distance_to(t)
			if dist < 0.25:
				break
			stuck = 0.0 if dist < best - 0.01 else stuck + 1.0 / 60.0
			best = minf(best, dist)
			if stuck > 1.0:
				var c := b.get_last_slide_collision()
				fail("%s '%s': stuck before point %d %s at (%.2f, %.2f, %.2f) normal %s %s" % [id, r[0], k - 1, r[k], b.global_position.x, b.global_position.y, b.global_position.z, c.get_normal() if c else Vector3.ZERO,
					(str(c.get_collider().get_parent().name) + "/" + str(c.get_collider().name)) if c else ""])
				for q in b.get_slide_collision_count():
					var h := b.get_slide_collision(q)
					print("    contact ", h.get_normal(), " at ", h.get_position(), " ", h.get_collider().name, " real ", b.get_real_velocity())
				b.free()
				return
			var v := (t - p).normalized() * minf(4.0, dist * 20.0)
			b.velocity = Vector3(v.x, b.velocity.y - 20.0 / 60.0 if not b.is_on_floor() else -1.0, v.y)
			b.move_and_slide()
			low = minf(low, b.global_position.y)
	var want: float = r[-1][1]
	if id != "outside" and absf(b.global_position.y - want) > 0.2:
		fail("%s '%s': ended at height %.2f instead of %.2f" % [id, r[0], b.global_position.y, want])
	else:
		print("  route %-28s ok, end (%.1f, %.2f, %.1f)" % [r[0], b.global_position.x, b.global_position.y, b.global_position.z])
	b.free()


## Runs from the middle of the forest in 24 directions and from the bridge sideways: nobody may leave ring 1 or fall into the moat.
func _borders() -> void:
	var bodies := []
	for k in 24:
		var a := TAU * k / 24.0
		var b := _body(Vector3(-1, 0.5, 70))
		b.collision_layer = 0
		b.set_meta("v", Vector3(cos(a), 0, sin(a)) * 9.0)
		bodies.append(b)
	for z in [4.0, 12.0, 20.0]:
		for s in [-1, 1]:
			var b := _body(Vector3(0, 0.6, z))
			b.collision_layer = 0
			b.set_meta("v", Vector3(s * 9.0, 0, 0))
			bodies.append(b)
	for i in 900:
		await get_tree().physics_frame
		for b in bodies:
			var v: Vector3 = b.get_meta("v")
			if b.is_on_wall() and i % 40 < 20 and absf(b.position.x) < 50 and b.position.z > 27:      # slide around trunks
				v = v.rotated(Vector3.UP, 1.1)
			b.velocity = Vector3(v.x, b.velocity.y - 20.0 / 60.0 if not b.is_on_floor() else -1.0, v.z)
			b.move_and_slide()
	var bad := 0
	for b in bodies:
		var p: Vector3 = b.global_position
		if absf(p.x) > 52.5 or p.z > 97.5 or p.z < -2.5 or p.y < -4.0:
			bad += 1
			fail("outside border: a runner got to %s" % p)
		b.free()
	print("  borders: %d runners, %d escaped" % [30, bad])
