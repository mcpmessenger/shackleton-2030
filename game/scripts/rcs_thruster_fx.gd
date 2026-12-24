# Cold-gas RCS thruster cluster visual puffs for orbital vehicles (HLS, Depot, Orion).
# Brief (~0.45 s) white vapor bursts fired on the side opposite to acceleration/deceleration.
class_name RcsThrusterFx
extends Node3D

const PUFF_DURATION := 0.45

var vehicle_name := "vehicle"
var _clusters: Dictionary = {}   # side_id -> Array[MeshInstance3D]
var _active: Array[Dictionary] = []


static func attach_to(vehicle: Node3D, v_name: String, radius: float = 4.55, y_offsets: Array[float] = [26.85]) -> RcsThrusterFx:
	var fx := RcsThrusterFx.new()
	fx.name = "RcsThrusterFx"
	fx.vehicle_name = v_name
	vehicle.add_child(fx)
	fx._build_clusters(radius, y_offsets)
	return fx


func _build_clusters(r: float, y_offsets: Array[float]) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.96, 1.0, 0.88)

	var dirs := {
		"plus_x": Vector3(1.0, 0.0, 0.0),
		"minus_x": Vector3(-1.0, 0.0, 0.0),
		"plus_z": Vector3(0.0, 0.0, 1.0),
		"minus_z": Vector3(0.0, 0.0, -1.0),
		"plus_y": Vector3(0.0, 1.0, 0.0),
		"minus_y": Vector3(0.0, -1.0, 0.0),
	}

	for side_id in dirs.keys():
		var dir: Vector3 = dirs[side_id]
		var list: Array[MeshInstance3D] = []
		for y_off in y_offsets:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.08
			cm.bottom_radius = 0.58
			cm.height = 3.2
			cm.radial_segments = 10
			mi.mesh = cm
			mi.material_override = mat.duplicate()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			var base_pos := Vector3(dir.x * r, y_off if absf(dir.y) < 0.5 else (y_off + dir.y * 4.0), dir.z * r)
			mi.position = base_pos
			mi.set_meta("base_pos", base_pos)
			mi.set_meta("dir", dir)
			# Orient cone so bottom_radius flares outward along dir
			if absf(dir.x) > 0.5:
				mi.rotation_degrees = Vector3(0.0, 0.0, -dir.x * 90.0)
			elif absf(dir.z) > 0.5:
				mi.rotation_degrees = Vector3(dir.z * 90.0, 0.0, 0.0)
			elif dir.y < 0.0:
				mi.rotation_degrees = Vector3(180.0, 0.0, 0.0)
			add_child(mi)
			list.append(mi)
		_clusters[side_id] = list


func fire(side_id: String, reason: String) -> void:
	if not _clusters.has(side_id):
		return
	var list: Array = _clusters[side_id]
	for mi in list:
		var m := mi as MeshInstance3D
		m.visible = true
		m.scale = Vector3(0.6, 0.4, 0.6)
		var mat := m.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0.92, 0.96, 1.0, 0.88)
	_active.append({"side": side_id, "t": 0.0})
	print("rcs_puff vehicle=%s side=%s reason=%s" % [vehicle_name, side_id, reason])


func _process(delta: float) -> void:
	if _active.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item in _active:
		item["t"] = float(item["t"]) + delta
		var u: float = float(item["t"]) / PUFF_DURATION
		var list: Array = _clusters.get(str(item["side"]), [])
		if u >= 1.0:
			for mi in list:
				(mi as MeshInstance3D).visible = false
		else:
			for mi in list:
				var m := mi as MeshInstance3D
				var base_pos: Vector3 = m.get_meta("base_pos")
				var dir: Vector3 = m.get_meta("dir")
				m.position = base_pos + dir * (1.2 + u * 2.4)
				var w := 0.8 + u * 1.1
				m.scale = Vector3(w, 0.6 + u * 0.9, w)
				var mat := m.material_override as StandardMaterial3D
				if mat:
					mat.albedo_color = Color(0.92, 0.96, 1.0, (1.0 - u) * 0.85)
			keep.append(item)
	_active = keep
