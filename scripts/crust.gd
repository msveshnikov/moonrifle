class_name Crust
extends RefCounted
## The crust of an armoured beast: flat sharp slabs of dark moon stone with an ember in the cracks, grown over the weak spot.
## The mesh is assets/characters/crust_shell.gltf (blender/scripts/build_crust.py): radius 1, front = +Z, one mesh per plate.
##
##   look.armor() / look.break_armor()     beasts and bosses with SHELL_n sockets (creature_visuals.gd)
##   Crust.make(radius)                    a closed ball, for a beast that has only the weak spot

const SCENE := "res://assets/characters/crust_shell.gltf"

static var _all: ArrayMesh                 # all plates and the ember in one mesh: two draw calls
static var _plates: Array[Mesh] = []
static var _pos: Array[Vector3] = []


static func _setup() -> void:
	if _all:
		return
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.roughness = 0.38
	rock.metallic_specular = 0.45
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.albedo_color = Color(1.7, 0.26, 0.10)      # above 1: the cracks glow
	var n: Node3D = (load(SCENE) as PackedScene).instantiate()
	var st := SurfaceTool.new()
	var core := SurfaceTool.new()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "GLOW":
			core.append_from(mi.mesh, 0, mi.transform)
			continue
		st.append_from(mi.mesh, 0, mi.transform)
		mi.mesh.surface_set_material(0, rock)
		_plates.append(mi.mesh)
		_pos.append(mi.position)
	n.free()
	_all = st.commit()
	_all = core.commit(_all)
	_all.surface_set_material(0, rock)
	_all.surface_set_material(1, ember)


## Plates for a SHELL socket: they lie on the skin and look along its +Z.
static func plates(radius: float) -> Node3D:
	_setup()
	var mi := MeshInstance3D.new()
	mi.name = "Crust"
	mi.mesh = _all
	mi.scale = Vector3(radius, radius, radius * 0.5)
	mi.position.z = -radius * 0.14
	return mi


## `radius` of the weak spot. The front of the socket is not known, so the plates cover a ball.
static func make(radius: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Crust"
	for i in 2:
		var p := plates(radius)
		p.scale = Vector3.ONE * radius * 0.92
		p.position = Vector3.ZERO
		p.rotation = Vector3(0, PI * i, 0.4 * i)
		n.add_child(p)
	return n


## Bursts plates made by plates() where they are.
static func burst(n: Node3D) -> void:
	var holder := n.get_tree().current_scene if n.get_tree().current_scene else n.get_tree().root as Node
	_fly(holder, n.global_transform, n.global_basis.get_scale().x)


static func shatter(parent: Node, at: Vector3, radius: float) -> void:
	_fly(parent, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * radius), at), radius)


static func _fly(parent: Node, t: Transform3D, radius: float) -> void:
	_setup()
	ShotFx.flash(parent, t.origin, Color(1.0, 0.3, 0.15), 1.4, 0.2)
	Effects.burst(parent, "anvil_strike", t.origin, {"color": [1.0, 0.45, 0.2], "amount": 1.6, "scale": 1.0})
	for i in _plates.size():
		var p := MeshInstance3D.new()
		p.mesh = _plates[i]
		parent.add_child(p)
		var from := t * _pos[i]
		var size := t.basis.get_scale()
		var turn := t.basis.orthonormalized()
		p.global_transform = Transform3D(turn.scaled_local(size), from)
		var v := (turn * _pos[i].normalized() + Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 1.1), randf_range(-0.4, 0.4))) * randf_range(1.6, 3.2) * (0.6 + radius)
		var axis := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var spin := randf_range(5.0, 12.0)
		var tw := p.create_tween()
		tw.tween_method(func(s: float):
			var k := size * (1.0 - smoothstep(0.55, 0.85, s) * 0.99)
			p.global_transform = Transform3D((Basis(axis, spin * s) * turn).scaled_local(k), from + v * s + Vector3.DOWN * 6.0 * s * s), 0.0, 0.85, 0.85)
		tw.tween_callback(p.queue_free)
