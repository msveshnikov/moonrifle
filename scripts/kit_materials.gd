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


## Corrections of single prop materials against the concept art: [albedo tint, factor on the emission].
const TUNE := {
	"P_burst_pod": [Color(0.80, 0.70, 0.92), 0.38],
	"P_cauldron": [Color.WHITE, 0.55],
	"P_anvil": [Color(0.8, 0.8, 0.85), 0.75],
	"P_ivy_hanging": [Color(0.50, 0.56, 0.50), 1.0],
	"P_lantern_post": [Color.WHITE, 0.75],
	"P_lantern_pillar": [Color.WHITE, 0.75],
}


static func apply(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D and TUNE.has(m.resource_name) and not m.has_meta("tuned"):
				var t: Array = TUNE[m.resource_name]
				m.albedo_color *= t[0]
				m.emission_energy_multiplier *= t[1]
				m.set_meta("tuned", true)
			if m and SWAP.has(m.resource_name):
				mi.set_surface_override_material(i, SWAP[m.resource_name])
				if m.resource_name != "M_terrain":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
