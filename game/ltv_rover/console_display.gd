extends MeshInstance3D
## Convenience accessor so the screen material is reachable from this node too.

var display_material: StandardMaterial3D:
	get:
		return get_surface_override_material(0) as StandardMaterial3D
