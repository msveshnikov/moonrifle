class_name KitMaterials
extends RefCounted
## Swaps the plain glTF materials of the kit for the project shaders, by material name.
## Call KitMaterials.apply(node) once after instancing any glTF from assets/architecture or assets/props.

const SWAP := {
	"M_terrain": preload("res://assets/materials/terrain.tres"),
	"M_moat": preload("res://assets/materials/moat_water.tres"),
	"M_flame": preload("res://assets/materials/flame.tres"),
	"M_moonbeam": preload("res://assets/materials/moonbeam.tres"),
}


static func apply(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and SWAP.has(m.resource_name):
				mi.set_surface_override_material(i, SWAP[m.resource_name])
				if m.resource_name != "M_terrain":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
