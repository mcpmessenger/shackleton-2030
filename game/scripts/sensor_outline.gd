class_name SensorOutline
extends RefCounted

## Builds inverted-hull / through-geometry silhouette meshes for pinged assets.
## Renders monochrome white with no_depth_test = true for 6 s (fading over final 2 s).


static func build_ghost_for(target: Node3D, asset_label: String, radius: float = 4.0) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.grow = true
	mat.grow_amount = 0.045
	mat.albedo_color = Color(0.96, 0.97, 1.0, 0.0)

	if target != null:
		var stack: Array[Node] = [target]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is DoorPlate or n is WorldMonitor:
				continue
			if n is MeshInstance3D:
				var src := n as MeshInstance3D
				if src.mesh != null and src.name != "SensorGhostMesh" and src.visible:
					var g := MeshInstance3D.new()
					g.name = "SensorGhostMesh"
					g.mesh = src.mesh
					g.material_override = mat
					g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					g.visible = false
					src.add_child(g)
					meshes.append(g)
			for ch in n.get_children():
				stack.append(ch)

	return {
		"label": asset_label,
		"node": target,
		"meshes": meshes,
		"mat": mat,
		"radius": radius,
	}


static func set_ghost_alpha(entry: Dictionary, alpha_01: float) -> void:
	var mat := entry.get("mat") as StandardMaterial3D
	var vis := alpha_01 > 0.01
	if mat != null:
		mat.albedo_color = Color(0.96, 0.97, 1.0, 0.42 * clampf(alpha_01, 0.0, 1.0))
	for m in entry.get("meshes", []):
		var mi := m as MeshInstance3D
		if mi and is_instance_valid(mi):
			mi.visible = vis
