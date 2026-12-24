# Physical Orion Interior -> NDS Docking Tunnel -> HLS Aft Hatch continuous traverse.
# Mates directly onto CabinBuilder/OrionDockingHatch at (0.0, 1.95, 3.68) with zero fades or teleports.
# - Orion interior: z = 5.65..7.70 (forward hatch at z = 5.65)
# - NDS docking tunnel (~0.88 m ID): z = 3.74..5.65 (androgynous ring, 3 guide petals, capture-latch ring, 2 handrails)
# - HLS aft hatch: existing CabinBuilder/OrionDockingHatch at z = 3.68 (door leaf swung open on unlatch)
class_name OrionNdsTunnel
extends Node3D

signal arrived_in_cabin()

const AXIS_Y := 1.95
const HLS_HATCH_Z := 3.68
const ORION_HATCH_Z := 5.65
const MATING_PLANE_Z := 4.70
const ORION_AFT_Z := 7.70

var capture_confirmed := true
var orion_hatch_open := false
var hls_hatch_open := false
var traversed := false

var _orion_door: Node3D
var _hls_door_nodes: Array[Node3D] = []
var _hls_door_orig_pos: Array[Vector3] = []
var _rig: ZeroGRig
var _cabin: CabinBuilder
var _panel: BeatPanel
var _tunnel_entered_logged := false
var _hls_opened_logged := false


func build(rig: ZeroGRig, cabin: CabinBuilder, registry: HandrailRegistry) -> void:
	name = "OrionNdsTunnel"
	_rig = rig
	_cabin = cabin

	var mat_white := _make_mat(Color(0.86, 0.89, 0.93), 0.52, 0.12)
	var mat_orion := _make_mat(Color(0.22, 0.25, 0.30), 0.68, 0.18)
	var mat_dark := _make_mat(Color(0.10, 0.13, 0.17), 0.48, 0.45)
	var mat_metal := _make_mat(Color(0.56, 0.60, 0.66), 0.34, 0.78)
	var mat_accent := _make_mat(Color(0.306, 0.537, 0.769), 0.36, 0.28)

	# 1. Orion forward interior shell (z = 5.65..7.70)
	var orion_cyl := _add_cyl(self, 1.18, 1.18, 2.08, Vector3(0.0, AXIS_Y, 6.69), mat_orion, 24, Vector3(90.0, 0.0, 0.0), true)
	orion_cyl.name = "OrionInteriorHull"
	# Aft Orion bulkhead behind spawn
	_add_cyl(self, 1.20, 1.20, 0.14, Vector3(0.0, AXIS_Y, ORION_AFT_Z), mat_dark, 24, Vector3(90.0, 0.0, 0.0))
	# Forward Orion bulkhead framing the 0.88 m tunnel opening
	_add_box(self, Vector3(2.40, 0.74, 0.14), Vector3(0.0, AXIS_Y + 0.82, ORION_HATCH_Z), mat_orion)
	_add_box(self, Vector3(2.40, 0.74, 0.14), Vector3(0.0, AXIS_Y - 0.82, ORION_HATCH_Z), mat_orion)
	_add_box(self, Vector3(0.74, 0.92, 0.14), Vector3(-0.82, AXIS_Y, ORION_HATCH_Z), mat_orion)
	_add_box(self, Vector3(0.74, 0.92, 0.14), Vector3(0.82, AXIS_Y, ORION_HATCH_Z), mat_orion)

	var o_light := OmniLight3D.new()
	o_light.position = Vector3(0.0, AXIS_Y + 0.75, 6.70)
	o_light.light_color = Color(0.84, 0.90, 1.0)
	o_light.light_energy = 1.35
	o_light.omni_range = 4.5
	o_light.shadow_enabled = false
	add_child(o_light)

	# Orion forward hatch door (pivots open around left hinge)
	_orion_door = Node3D.new()
	_orion_door.name = "OrionForwardHatchDoor"
	_orion_door.position = Vector3(-0.46, AXIS_Y, ORION_HATCH_Z + 0.08)
	add_child(_orion_door)
	_add_cyl(_orion_door, 0.44, 0.44, 0.06, Vector3(0.46, 0.0, 0.0), mat_metal, 24, Vector3(90.0, 0.0, 0.0))
	_add_box(_orion_door, Vector3(0.32, 0.04, 0.08), Vector3(0.46, -0.10, 0.04), mat_accent)

	# 2. NDS-pattern Docking Tunnel (~0.88 m ID, z = 3.74..5.65)
	var tunnel_len := ORION_HATCH_Z - HLS_HATCH_Z
	var tunnel_mid_z := (ORION_HATCH_Z + HLS_HATCH_Z) * 0.5
	var t_shell := _add_cyl(self, 0.45, 0.45, tunnel_len, Vector3(0.0, AXIS_Y, tunnel_mid_z), mat_white, 24, Vector3(90.0, 0.0, 0.0), true)
	t_shell.name = "NdsTunnelTube"

	# Androgynous mating ring + capture-latch ring at MATING_PLANE_Z
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.41
	tm.outer_radius = 0.47
	ring.mesh = tm
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.position = Vector3(0.0, AXIS_Y, MATING_PLANE_Z)
	ring.material_override = mat_dark
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	# Capture-latch indicator ring (muted blue)
	var latch_ring := MeshInstance3D.new()
	var ltm := TorusMesh.new()
	ltm.inner_radius = 0.435
	ltm.outer_radius = 0.455
	latch_ring.mesh = ltm
	latch_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	latch_ring.position = Vector3(0.0, AXIS_Y, MATING_PLANE_Z - 0.08)
	latch_ring.material_override = mat_accent
	latch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(latch_ring)

	# 3 NDS guide petals (120 deg apart) protruding subtly along the mating collar
	for i in range(3):
		var a := float(i) * TAU / 3.0 + PI * 0.5
		var petal := _add_box(self, Vector3(0.18, 0.04, 0.24), Vector3(cos(a) * 0.41, AXIS_Y + sin(a) * 0.41, MATING_PLANE_Z), mat_metal, Vector3(0.0, 0.0, rad_to_deg(a) + 90.0))
		petal.name = "NdsGuidePetal_%d" % i

	# Tunnel interior light
	var t_light := OmniLight3D.new()
	t_light.position = Vector3(0.0, AXIS_Y + 0.30, MATING_PLANE_Z)
	t_light.light_color = Color(0.86, 0.92, 1.0)
	t_light.light_energy = 0.95
	t_light.omni_range = 3.2
	t_light.shadow_enabled = false
	add_child(t_light)

	# Register 2 visible handrails inside the NDS tunnel + 2 in Orion interior so player can grab & brake
	if registry:
		var r_base := _make_mat(Color(0.32, 0.50, 0.72), 0.35, 0.55)
		var r_hov := _make_mat(Color(0.45, 0.74, 1.0), 0.28, 0.45)
		r_hov.emission_enabled = true
		r_hov.emission = Color(0.30, 0.56, 0.85)
		r_hov.emission_energy_multiplier = 0.85
		_add_tunnel_rail(registry, "tunnel_rail_port", "Tunnel Port Rail", Vector3(-0.36, AXIS_Y, 3.90), Vector3(-0.36, AXIS_Y, 5.50), r_base, r_hov)
		_add_tunnel_rail(registry, "tunnel_rail_stbd", "Tunnel Stbd Rail", Vector3(0.36, AXIS_Y, 3.90), Vector3(0.36, AXIS_Y, 5.50), r_base, r_hov)
		_add_tunnel_rail(registry, "orion_hatch_rail_l", "Orion Hatch Left", Vector3(-0.62, AXIS_Y - 0.35, 5.85), Vector3(-0.62, AXIS_Y + 0.35, 5.85), r_base, r_hov)
		_add_tunnel_rail(registry, "orion_hatch_rail_r", "Orion Hatch Right", Vector3(0.62, AXIS_Y - 0.35, 5.85), Vector3(0.62, AXIS_Y + 0.35, 5.85), r_base, r_hov)

	# Locate existing CabinBuilder OrionDockingHatch door leaf meshes (without modifying cabin_builder.gd)
	var hatch_root := _cabin.get_node_or_null("OrionDockingHatch")
	if hatch_root:
		for c in hatch_root.get_children():
			if c is Node3D:
				var n3 := c as Node3D
				# Door disc (z=0.06), viewport bezel (z=0.005, 0.003), latch bar (z=-0.02, 0.02)
				if n3.position.z >= -0.025 and n3.position.y > -0.25 and n3.position.y < 0.25:
					_hls_door_nodes.append(n3)
					_hls_door_orig_pos.append(n3.position)

	# Hide the single aft hull wall panel behind OrionDockingHatch so the physical passageway is open
	var hull_root := _cabin.get_node_or_null("HullShell")
	if hull_root:
		for c in hull_root.get_children():
			if c is MeshInstance3D:
				var mi := c as MeshInstance3D
				if mi.position.z > 3.70 and absf(mi.position.x) < 0.80 and mi.position.y > 1.0 and mi.position.y < 3.0:
					mi.visible = false

	# Small interactive glass hatch-control panel on Orion bulkhead (also reachable via H key)
	_panel = BeatPanel.new()
	add_child(_panel)
	_panel.build(640, 260, Vector2(0.56, 0.23), "nasa", "orion_hatch_panel")
	_panel.position = Vector3(0.68, AXIS_Y + 0.22, ORION_HATCH_Z + 0.08)
	_panel.rotation_degrees = Vector3(0.0, -24.0, 0.0)
	_panel.button_pressed.connect(_on_panel_btn)
	_refresh_panel()

	_rig.set_tunnel_traverse(true, orion_hatch_open, hls_hatch_open)
	print("[TRANSFER] ORION_INTERIOR_READY capture=%s orion_hatch=%s hls_hatch=%s" % [
		str(capture_confirmed), str(orion_hatch_open), str(hls_hatch_open)
	])


func get_panel() -> BeatPanel:
	return _panel


func _refresh_panel() -> void:
	if not _panel:
		return
	var btns := [
		{"id": "toggle_orion", "label": "CLOSE ORION HATCH" if orion_hatch_open else "OPEN ORION HATCH (H)", "rect": Rect2(20, 76, 290, 54), "accent": not orion_hatch_open},
		{"id": "toggle_hls", "label": "HLS HATCH: OPEN" if hls_hatch_open else "OPEN HLS HATCH (H)", "rect": Rect2(330, 76, 290, 54), "accent": orion_hatch_open and not hls_hatch_open},
	]
	_panel.set_content({
		"dialect": "nasa",
		"title": "NDS TRANSFER ADAPTER",
		"subtitle": "ORION FWD HATCH → 0.8M TUNNEL → HLS AFT HATCH",
		"badge": "CAPTURED",
		"buttons": btns,
		"caption": "Open Orion hatch (H), float through NDS tunnel, then open HLS hatch.",
	})


func _on_panel_btn(bid: String) -> void:
	if bid == "toggle_orion":
		set_orion_hatch(not orion_hatch_open)
	elif bid == "toggle_hls":
		set_hls_hatch(not hls_hatch_open)


func set_orion_hatch(open: bool) -> void:
	if not open and _rig and absf(_rig.get_head_position().z - ORION_HATCH_Z) < 0.45:
		print("[TRANSFER] HATCH_BLOCKED target=orion reason=player_in_hatchway")
		return
	orion_hatch_open = open
	if _orion_door:
		_orion_door.rotation_degrees = Vector3(0.0, 96.0 if open else 0.0, 0.0)
	if _rig:
		_rig.set_tunnel_traverse(not traversed, orion_hatch_open, hls_hatch_open)
	print("[TRANSFER] ORION_HATCH state=%s" % ("OPEN" if open else "CLOSED"))
	_refresh_panel()


func set_hls_hatch(open: bool) -> void:
	if open and not capture_confirmed:
		print("[TRANSFER] HATCH_BLOCKED target=hls reason=capture_not_confirmed")
		return
	if not open and _rig and absf(_rig.get_head_position().z - HLS_HATCH_Z) < 0.45:
		print("[TRANSFER] HATCH_BLOCKED target=hls reason=player_in_hatchway")
		return
	hls_hatch_open = open
	for i in range(_hls_door_nodes.size()):
		var n := _hls_door_nodes[i]
		if open:
			n.position = _hls_door_orig_pos[i] + Vector3(-1.35, 0.0, -0.05)
			n.visible = false
		else:
			n.position = _hls_door_orig_pos[i]
			n.visible = true
	if _rig:
		_rig.set_tunnel_traverse(not traversed, orion_hatch_open, hls_hatch_open)
	if open and not _hls_opened_logged:
		_hls_opened_logged = true
	print("[TRANSFER] HLS_HATCH state=%s" % ("OPEN" if open else "CLOSED"))
	_refresh_panel()


func _input(event: InputEvent) -> void:
	if traversed:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_H:
			if not orion_hatch_open:
				set_orion_hatch(true)
			elif not hls_hatch_open:
				set_hls_hatch(true)


func _process(_delta: float) -> void:
	if traversed or not _rig:
		return
	var hz := _rig.get_head_position().z
	if not _tunnel_entered_logged and hz < ORION_HATCH_Z - 0.15:
		_tunnel_entered_logged = true
		print("[TRANSFER] ENTERED_NDS_TUNNEL z=%.2f" % hz)
	if hz <= 3.35:
		traversed = true
		_rig.set_tunnel_traverse(false, orion_hatch_open, hls_hatch_open)
		print("[TRANSFER] ARRIVED_IN_CABIN z=%.2f vel=%.2f" % [hz, _rig.velocity.length()])
		arrived_in_cabin.emit()


func _add_tunnel_rail(registry: HandrailRegistry, id: String, label: String, a: Vector3, b: Vector3, base_mat: StandardMaterial3D, hover_mat: StandardMaterial3D) -> void:
	var dir := b - a
	var length := dir.length()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.018
	cm.height = length
	cm.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = cm
	mi.material_override = base_mat
	mi.position = (a + b) * 0.5
	var up_dir := dir.normalized()
	if absf(up_dir.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(up_dir.cross(Vector3.UP).normalized(), up_dir, up_dir.cross(Vector3.UP).cross(up_dir).normalized())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	registry.register_rail(id, label, a, b, mi, base_mat, hover_mat)


func _make_mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 24, rot_deg: Vector3 = Vector3.ZERO, inside: bool = false) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	if inside:
		var im := mat.duplicate() as StandardMaterial3D
		im.cull_mode = BaseMaterial3D.CULL_FRONT
		mi.material_override = im
	else:
		mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
