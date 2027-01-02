class_name LunarlinkSky
extends Node3D

## Lunarlink polar constellation (9 sats) + 6-sat train spectacle pass.

const SKY_RADIUS_M := 2800.0
const CONSTELLATION_COUNT := 9
const TRAIN_COUNT := 6
const HERITAGE_COUNT := 3
const TOTAL_SATS := 18
const ORBIT_PERIOD_S := 180.0
const TRAIN_PERIOD_S := 240.0
const HERITAGE_PERIOD_S := 7200.0
const TRAIN_SPACING_RAD := 0.042 # ~2.4 deg along track
const HERITAGE_DEFS := [
	{"name": "LRO", "raan_deg": 12.0, "incl_deg": 89.2, "phase0_deg": 84.0},
	{"name": "CHANDRAYAAN-2", "raan_deg": 72.0, "incl_deg": 89.8, "phase0_deg": 65.0},
	{"name": "DANURI", "raan_deg": 135.0, "incl_deg": 89.5, "phase0_deg": 115.0},
]

var sky_clock_s: float = 0.0
var _core_mm: MultiMesh
var _halo_mm: MultiMesh
var _sat_positions: Array[Vector3] = []
var _visible_count: int = 0
var _constellation_visible: int = 0
var _train_visible: int = 0
var _heritage_visible: int = 0


func _ready() -> void:
	_sat_positions.resize(TOTAL_SATS)
	_build_meshes()
	_update_orbits(0.0)


func _build_meshes() -> void:
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 6.0
	core_mesh.height = 12.0
	core_mesh.radial_segments = 8
	core_mesh.rings = 4
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.98, 0.99, 1.0, 1.0)
	core_mesh.material = core_mat

	_core_mm = MultiMesh.new()
	_core_mm.transform_format = MultiMesh.TRANSFORM_3D
	_core_mm.mesh = core_mesh
	_core_mm.instance_count = TOTAL_SATS

	var core_mmi := MultiMeshInstance3D.new()
	core_mmi.name = "LunarlinkCores"
	core_mmi.multimesh = _core_mm
	core_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mmi.layers = 4
	add_child(core_mmi)

	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 16.0
	halo_mesh.height = 32.0
	halo_mesh.radial_segments = 8
	halo_mesh.rings = 4
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(0.94, 0.97, 1.0, 0.22)
	halo_mat.no_depth_test = false
	halo_mesh.material = halo_mat

	_halo_mm = MultiMesh.new()
	_halo_mm.transform_format = MultiMesh.TRANSFORM_3D
	_halo_mm.mesh = halo_mesh
	_halo_mm.instance_count = TOTAL_SATS

	var halo_mmi := MultiMeshInstance3D.new()
	halo_mmi.name = "LunarlinkHalos"
	halo_mmi.multimesh = _halo_mm
	halo_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo_mmi.layers = 4
	add_child(halo_mmi)


func _orbit_pos(incl_rad: float, raan_rad: float, phase_rad: float) -> Vector3:
	# Orbital plane local coords -> world sky dome (Y up, polar inclination)
	var x_orb := cos(phase_rad)
	var y_orb := sin(phase_rad)
	# Tilt by inclination around X, then rotate by RAAN around Y
	var x1 := x_orb
	var y1 := y_orb * sin(incl_rad)
	var z1 := y_orb * cos(incl_rad)
	var wx := x1 * cos(raan_rad) - z1 * sin(raan_rad)
	var wz := x1 * sin(raan_rad) + z1 * cos(raan_rad)
	return Vector3(wx, y1, wz) * SKY_RADIUS_M


func _process(delta: float) -> void:
	sky_clock_s += delta
	_update_orbits(sky_clock_s)


func set_sky_clock(t_s: float) -> void:
	sky_clock_s = t_s
	_update_orbits(sky_clock_s)


func _update_orbits(t_s: float) -> void:
	var vis_c := 0
	var vis_t := 0
	# 9 constellation satellites: 3 polar planes x 3 sats
	for p_i in range(3):
		var raan := deg_to_rad(float(p_i) * 60.0 + 18.0)
		var incl := deg_to_rad(84.0)
		for s_i in range(3):
			var idx := p_i * 3 + s_i
			var phase0 := deg_to_rad(float(s_i) * 120.0 + float(p_i) * 35.0)
			var phase := phase0 + (TAU / ORBIT_PERIOD_S) * t_s
			var pos := _orbit_pos(incl, raan, phase)
			_sat_positions[idx] = pos
			var above := pos.y > 0.0
			if above:
				vis_c += 1
			var xf := Transform3D(Basis.IDENTITY, pos) if above else Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -500.0, 0.0))
			_core_mm.set_instance_transform(idx, xf)
			_halo_mm.set_instance_transform(idx, xf)

	# 6-sat train crossing every 240 s; at t=120 s phase is PI/2 (zenith)
	var train_raan := deg_to_rad(25.0)
	var train_incl := deg_to_rad(88.0)
	var train_base_phase := (TAU / TRAIN_PERIOD_S) * t_s - PI * 0.5
	for j in range(TRAIN_COUNT):
		var idx := CONSTELLATION_COUNT + j
		var phase := train_base_phase - float(j) * TRAIN_SPACING_RAD
		var pos := _orbit_pos(train_incl, train_raan, phase)
		_sat_positions[idx] = pos
		var above := pos.y > 0.0
		if above:
			vis_t += 1
		var xf := Transform3D(Basis.IDENTITY, pos) if above else Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -500.0, 0.0))
		_core_mm.set_instance_transform(idx, xf)
		_halo_mm.set_instance_transform(idx, xf)

	_constellation_visible = vis_c
	_train_visible = vis_t
	var vis_h := 0
	for h_i in range(HERITAGE_COUNT):
		var hd: Dictionary = HERITAGE_DEFS[h_i]
		var idx := CONSTELLATION_COUNT + TRAIN_COUNT + h_i
		var raan := deg_to_rad(float(hd["raan_deg"]))
		var incl := deg_to_rad(float(hd["incl_deg"]))
		var phase := deg_to_rad(float(hd["phase0_deg"])) + (TAU / HERITAGE_PERIOD_S) * t_s
		var pos := _orbit_pos(incl, raan, phase)
		_sat_positions[idx] = pos
		# Sunlit overhead; eclipsed when below horizon or deep in lunar shadow
		var in_shadow_cone := (pos.x > 650.0 and pos.y < 520.0)
		var above := pos.y > 0.0 and not in_shadow_cone
		if above:
			vis_h += 1
		var zenith_sc := lerpf(0.75, 1.35, clampf(pos.y / SKY_RADIUS_M, 0.0, 1.0)) if above else 0.001
		var xf := Transform3D(Basis.from_scale(Vector3.ONE * zenith_sc), pos if above else Vector3(0.0, -500.0, 0.0))
		_core_mm.set_instance_transform(idx, xf)
		_halo_mm.set_instance_transform(idx, xf)
	_heritage_visible = vis_h
	_visible_count = vis_c + vis_t + vis_h


func get_link_text() -> String:
	if _visible_count <= 0:
		return "LUNARLINK · NO PASS"
	if _heritage_visible > 0:
		return "LUNARLINK · %d SATS (+%d HERITAGE)" % [_visible_count, _heritage_visible]
	return "LUNARLINK · %d SATS" % _visible_count


func get_visible_satellites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_sat_positions.size()):
		var p: Vector3 = _sat_positions[i]
		if i >= CONSTELLATION_COUNT + TRAIN_COUNT:
			var in_shadow_cone := (p.x > 650.0 and p.y < 520.0)
			if p.y > 0.0 and not in_shadow_cone:
				var h_idx := i - (CONSTELLATION_COUNT + TRAIN_COUNT)
				out.append({"name": str(HERITAGE_DEFS[h_idx]["name"]), "pos": p})
		elif p.y > 0.0:
			out.append({"name": "LUNARLINK-%02d" % (i + 1), "pos": p})
	return out


func get_sky_state() -> Dictionary:
	var t_pos: Array = []
	for j in range(TRAIN_COUNT):
		var p: Vector3 = _sat_positions[CONSTELLATION_COUNT + j]
		t_pos.append({"x": p.x, "y": p.y, "z": p.z})
	return {
		"visible_count": _visible_count,
		"constellation_visible": _constellation_visible,
		"train_visible": _train_visible,
		"sky_clock_s": sky_clock_s,
		"link_text": get_link_text(),
		"train_positions": t_pos,
	}
