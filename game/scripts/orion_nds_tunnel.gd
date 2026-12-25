# Axial Overhead Orion Capsule -> Cylindrical NDS Docking Tunnel -> HLS Ceiling Hatch.
# Mates capsule-local (x=0, y=1.50, z=-2.30) to world (0.0, 6.10, 0.0) and the HLS cabin
# ceiling hatch at (0.0, 4.20, 0.0). True round cross-section, repeatable two-way traverse.
class_name OrionNdsTunnel
extends Node3D

signal arrived_in_cabin()

const AXIS_X := 0.0
const AXIS_Z := 0.0
const HLS_HATCH_Y := 4.20
const MATING_PLANE_Y := 5.15
const TUNNEL_TOP_Y := 6.10      # capsule-local z = -2.30
const ORION_HATCH_Y := 6.40     # capsule-local z = -2.00
const CAPSULE_POS := Vector3(0.0, 8.40, 1.50)

var capsule: Node3D
var capture_confirmed := true
var orion_hatch_open := false
var hls_hatch_open := false
var first_cabin_arrival := false
var current_zone := "orion"

var _hls_door: Node3D
var _rig: ZeroGRig
var _cabin: CabinBuilder
var _panel: BeatPanel
var _tunnel_panel: BeatPanel
var _pressure_state := "UNEQUALIZED"
var _equalize_timer := 0.0
var _pending_open_hatch := ""
var _orion_hatch_blocked := false
var _hls_hatch_blocked := false
var _last_panel_sig := ""
var _orion_goal_mat: StandardMaterial3D
var _hls_goal_mat: StandardMaterial3D
var _goal_pulse_target := "hls"
var _pulse_t := 0.0
var _orion_monitors: Array = []
var _orion_seat_targets: Array[Dictionary] = []


func build(rig: ZeroGRig, cabin: CabinBuilder, registry: HandrailRegistry, p_capsule: Node3D = null) -> void:
	name = "OrionNdsTunnel"
	_rig = rig
	_cabin = cabin

	if p_capsule != null:
		capsule = p_capsule
	else:
		var cap_scene := preload("res://orion_capsule/orion_capsule.tscn")
		capsule = cap_scene.instantiate() as Node3D
		add_child(capsule)
	capsule.position = CAPSULE_POS
	capsule.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	capsule.set("build_wall_collision", false)
	if capsule.has_method("set_flight_state"):
		capsule.call("set_flight_state", "docked")
	if capsule.has_method("set_dock_telemetry"):
		capsule.call("set_dock_telemetry", 0.0, 0.0, 0.0, 0.0, 0.0)

	# Keep Orion's forward hatch signal synchronized with tunnel gating
	if capsule.has_signal("hatch_forward_opened"):
		capsule.connect("hatch_forward_opened", func():
			orion_hatch_open = true
			if _rig: _rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
			_refresh_panel()
		)
	if capsule.has_signal("hatch_forward_closed"):
		capsule.connect("hatch_forward_closed", func():
			orion_hatch_open = false
			if _rig: _rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
			_refresh_panel()
		)
	if capsule.has_signal("button_pressed"):
		capsule.connect("button_pressed", func(bid: String):
			if bid == "hatch_fwd":
				var target_open := bool(capsule.call("is_forward_hatch_open"))
				if _rig and absf(_rig.get_head_position().y - ORION_HATCH_Y) < 0.42:
					_orion_hatch_blocked = true
					print("[TRANSFER] HATCH_BLOCKED target=orion reason=player_in_hatchway")
					capsule.call("set_forward_hatch", not target_open)
					_refresh_panel()
					return
				_orion_hatch_blocked = false
				orion_hatch_open = target_open
				if _rig: _rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
				print("[TRANSFER] ORION_HATCH state=%s dir=%s" % ["OPEN" if orion_hatch_open else "CLOSED", current_zone])
				_refresh_panel()
		)

	var mat_white := _make_mat(Color(0.86, 0.89, 0.93), 0.52, 0.12)
	var mat_dark := _make_mat(Color(0.10, 0.13, 0.17), 0.48, 0.45)
	var mat_metal := _make_mat(Color(0.56, 0.60, 0.66), 0.34, 0.78)
	var mat_accent := _make_mat(Color(0.306, 0.537, 0.769), 0.36, 0.28)

	# True cylindrical NDS docking tunnel (0.88 m ID, y = 4.20..6.10)
	var tunnel_len := TUNNEL_TOP_Y - HLS_HATCH_Y
	var tunnel_mid_y := (TUNNEL_TOP_Y + HLS_HATCH_Y) * 0.5
	var t_shell := _add_cyl(self, 0.45, 0.45, tunnel_len, Vector3(0.0, tunnel_mid_y, 0.0), mat_white, 32, Vector3.ZERO, true)
	t_shell.name = "NdsTunnelCylinder"

	# Outer white collar sleeve so exterior view also looks clean and cylindrical
	var t_outer := _add_cyl(self, 0.50, 0.50, tunnel_len, Vector3(0.0, tunnel_mid_y, 0.0), mat_white, 28, Vector3.ZERO, false)
	t_outer.name = "NdsTunnelOuterSleeve"

	# Androgynous mating ring + capture-latch indicator ring at MATING_PLANE_Y
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.41
	tm.outer_radius = 0.47
	ring.mesh = tm
	ring.position = Vector3(0.0, MATING_PLANE_Y, 0.0)
	ring.material_override = mat_dark
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	var latch_ring := MeshInstance3D.new()
	var ltm := TorusMesh.new()
	ltm.inner_radius = 0.435
	ltm.outer_radius = 0.455
	latch_ring.mesh = ltm
	latch_ring.position = Vector3(0.0, MATING_PLANE_Y - 0.08, 0.0)
	latch_ring.material_override = mat_accent
	latch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(latch_ring)

	# 3 cylindrical-aligned NDS guide petals (120 deg apart)
	for i in range(3):
		var a := float(i) * TAU / 3.0 + PI * 0.5
		var petal := _add_box(self, Vector3(0.16, 0.22, 0.04), Vector3(cos(a) * 0.41, MATING_PLANE_Y, sin(a) * 0.41), mat_metal, Vector3(0.0, -rad_to_deg(a) + 90.0, 0.0))
		petal.name = "NdsGuidePetal_%d" % i

	var t_light := OmniLight3D.new()
	t_light.position = Vector3(0.0, MATING_PLANE_Y, 0.0)
	t_light.light_color = Color(0.86, 0.92, 1.0)
	t_light.light_energy = 1.05
	t_light.omni_range = 3.2
	t_light.shadow_enabled = false
	add_child(t_light)

	# Bidirectional emissive chevron light strips along the tunnel bore + pulsing goal hatch rings
	var chev_mat := StandardMaterial3D.new()
	chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chev_mat.albedo_color = Color(0.32, 0.86, 1.0)
	for y_c in [4.46, 4.74, 5.02, 5.30, 5.58, 5.86]:
		var dir_sign := 1.0 if y_c >= MATING_PLANE_Y else -1.0
		for side_x in [-0.17, 0.17]:
			var l_arm := _add_box(self, Vector3(0.016, 0.085, 0.014), Vector3(side_x - 0.024, y_c, -0.39), chev_mat, Vector3(0.0, 0.0, -34.0 * dir_sign))
			l_arm.name = "TunnelChevronL"
			var r_arm := _add_box(self, Vector3(0.016, 0.085, 0.014), Vector3(side_x + 0.024, y_c, -0.39), chev_mat, Vector3(0.0, 0.0, 34.0 * dir_sign))
			r_arm.name = "TunnelChevronR"

	# Invisible annular blocker collars sealing both mate planes (Orion collar <-> tunnel at y=6.25, tunnel <-> HLS roof at y=4.20)
	var blk_mat := StandardMaterial3D.new()
	blk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blk_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	for mp_y in [HLS_HATCH_Y, TUNNEL_TOP_Y + 0.15]:
		var col_blk := MeshInstance3D.new()
		col_blk.name = "MatePlaneBlockerCollar"
		var ctm := TorusMesh.new()
		ctm.inner_radius = 0.44
		ctm.outer_radius = 1.15
		col_blk.mesh = ctm
		col_blk.position = Vector3(0.0, mp_y, 0.0)
		col_blk.material_override = blk_mat
		col_blk.visible = false
		add_child(col_blk)

	_orion_goal_mat = _make_mat(Color(0.36, 0.84, 1.0), 0.30, 0.20)
	_orion_goal_mat.emission_enabled = true
	_orion_goal_mat.emission = Color(0.32, 0.84, 1.0)
	_orion_goal_mat.emission_energy_multiplier = 0.0
	var orion_ring := MeshInstance3D.new()
	orion_ring.name = "OrionGoalRing"
	var ortm := TorusMesh.new()
	ortm.inner_radius = 0.395
	ortm.outer_radius = 0.440
	orion_ring.mesh = ortm
	orion_ring.position = Vector3(0.0, TUNNEL_TOP_Y - 0.04, 0.0)
	orion_ring.material_override = _orion_goal_mat
	orion_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(orion_ring)

	_hls_goal_mat = _make_mat(Color(0.36, 0.84, 1.0), 0.30, 0.20)
	_hls_goal_mat.emission_enabled = true
	_hls_goal_mat.emission = Color(0.32, 0.84, 1.0)
	_hls_goal_mat.emission_energy_multiplier = 0.0
	var hls_ring := MeshInstance3D.new()
	hls_ring.name = "HlsGoalRing"
	var hrtm := TorusMesh.new()
	hrtm.inner_radius = 0.395
	hrtm.outer_radius = 0.440
	hls_ring.mesh = hrtm
	hls_ring.position = Vector3(0.0, HLS_HATCH_Y + 0.04, 0.0)
	hls_ring.material_override = _hls_goal_mat
	hls_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hls_ring)

	# Register 1 continuous centerline pull rail running the full length of the NDS tunnel + capsule's 5 grabbable handrails
	if registry:
		var r_base := _make_mat(Color(0.32, 0.50, 0.72), 0.35, 0.55)
		var r_hov := _make_mat(Color(0.45, 0.74, 1.0), 0.28, 0.45)
		r_hov.emission_enabled = true
		r_hov.emission = Color(0.30, 0.56, 0.85)
		r_hov.emission_energy_multiplier = 0.85
		_add_tunnel_rail(registry, "tunnel_center_rail", "Tunnel Pull Rail", Vector3(0.0, HLS_HATCH_Y - 0.15, -0.36), Vector3(0.0, TUNNEL_TOP_Y + 0.15, -0.36), r_base, r_hov)
		_register_capsule_rails(registry, r_base, r_hov)

	# Locate CabinBuilder/OrionDockingHatch/CeilingHatchDoor
	var hatch_root := _cabin.get_node_or_null("OrionDockingHatch")
	if hatch_root:
		_hls_door = hatch_root.get_node_or_null("CeilingHatchDoor") as Node3D

	# Cabin-side overhead hatch control panel (mounted near ceiling rim so player can reopen/close for return trip!)
	_panel = BeatPanel.new()
	add_child(_panel)
	_panel.build(640, 260, Vector2(0.72, 0.29), "nasa", "hls_hatch_panel", false)
	_panel.position = Vector3(0.92, HLS_HATCH_Y - 0.55, 0.72)
	_panel.look_at(Vector3(0.0, 2.20, 0.0), Vector3.UP)
	_panel.rotate_object_local(Vector3.UP, PI)
	_panel.button_pressed.connect(_on_panel_btn)

	# Mid-tunnel interactive airlock control panel (mounted on +Z bore wall, facing -Z, reachable from both directions)
	_tunnel_panel = BeatPanel.new()
	add_child(_tunnel_panel)
	_tunnel_panel.build(640, 400, Vector2(0.46, 0.29), "nasa", "tunnel_airlock_panel", false)
	_tunnel_panel.position = Vector3(0.0, MATING_PLANE_Y + 0.05, 0.34)
	_tunnel_panel.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_tunnel_panel.button_pressed.connect(_on_tunnel_panel_btn)
	_refresh_panel()

	_rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
	_spawn_remaining_orion_crew()
	_build_orion_seats_and_monitors()
	print("[TRANSFER] ORION_CAPSULE_MATED capture=%s orion_hatch=%s hls_hatch=%s" % [
		str(capture_confirmed), str(orion_hatch_open), str(hls_hatch_open)
	])


func _build_orion_seats_and_monitors() -> void:
	_orion_seat_targets.clear()
	_orion_monitors.clear()
	if capsule == null:
		return
	for s_spec in [
		["SeatCommander", -1.02, true],
		["SeatPilot", -0.34, false],
		["SeatPlayer", 0.34, false],
		["SeatSpecialist", 1.02, true],
	]:
		var sid: String = s_spec[0]
		var sx: float = float(s_spec[1])
		var is_occ: bool = bool(s_spec[2])
		var anc := capsule.get_node_or_null(sid) as Node3D
		if anc:
			var box_xf := capsule.global_transform * Transform3D(Basis.IDENTITY, Vector3(sx, 0.68, -0.18))
			_orion_seat_targets.append({
				"id": sid,
				"occupied": is_occ,
				"transform": box_xf,
				"half_extents": Vector3(0.28, 0.62, 0.38),
				"eye_world": anc.global_position,
				"forward": (-anc.global_basis.z).normalized(),
			})

	var disp_dict: Variant = capsule.get("displays")
	if disp_dict is Dictionary:
		var pages := ["pfd", "systems", "camera", "dock"]
		for m_spec in [
			["orion_left", "commander", "page_left"],
			["orion_center", "pilot", "page_center"],
			["orion_right", "specialist", "page_right"],
		]:
			var mid: String = m_spec[0]
			var seat_key: String = m_spec[1]
			var ctrl_key: String = m_spec[2]
			var d_node: Node3D = (disp_dict as Dictionary).get(seat_key, null)
			if d_node:
				var vp: SubViewport = d_node.get("viewport")
				var mon := ExternalScreenMonitor.new()
				add_child(mon)
				mon.global_transform = d_node.global_transform
				mon.setup(mid, Vector2(0.40, 0.30), vp, func(uv: Vector2, _from_fs: bool):
					if uv.y >= 0.88 and capsule.has_method("set_display_page"):
						var p_idx := clampi(int(uv.x * 4.0), 0, 3)
						capsule.call("set_display_page", seat_key, pages[p_idx])
					elif capsule.has_method("press_control"):
						capsule.call("press_control", ctrl_key)
						if capsule.has_method("release_control"):
							capsule.call("release_control", ctrl_key)
				)
				_orion_monitors.append(mon)


func get_orion_monitors() -> Array:
	return _orion_monitors


func get_capsule_seat_targets() -> Array[Dictionary]:
	return _orion_seat_targets


func _spawn_remaining_orion_crew() -> void:
	if capsule == null:
		return
	var astro_scene := preload("res://crew/astronaut.tscn")
	for sp in [
		{"id": "commander", "x": -1.02, "accent": Color(0.74, 0.22, 0.22)},
		{"id": "specialist", "x": 1.02, "accent": Color(0.76, 0.58, 0.20)},
	]:
		var a := astro_scene.instantiate() as Node3D
		a.name = "OrionStay_" + str(sp["id"])
		a.set("initial_pose", "seated_orion")
		a.set("idle_enabled", false)
		a.position = Vector3(float(sp["x"]), 0.0, -0.10)
		capsule.add_child(a)
		a.call("set_accent", sp["accent"])
		a.call("set_pose", "seated_orion")
		Beat4Orion._disable_crew_shadows(a)


func get_panel() -> BeatPanel:
	return _panel


func get_tunnel_panel() -> BeatPanel:
	return _tunnel_panel


func _refresh_panel() -> void:
	if _panel:
		var btns := [
			{"id": "toggle_hls", "label": "CLOSE HLS HATCH (H)" if hls_hatch_open else "OPEN HLS HATCH (H)", "rect": Rect2(20, 76, 290, 54), "accent": not hls_hatch_open},
			{"id": "toggle_orion", "label": "CLOSE ORION HATCH" if orion_hatch_open else "OPEN ORION HATCH", "rect": Rect2(330, 76, 290, 54), "accent": not orion_hatch_open},
		]
		_panel.set_content({
			"dialect": "nasa",
			"title": "AXIAL DOCKING HATCH",
			"subtitle": "ORION FWD HATCH ↔ NDS TUNNEL ↔ HLS CEILING HATCH",
			"badge": "HARD DOCK",
			"buttons": btns,
			"caption": "Two-way mated path. Open hatches (H) to float between Orion and HLS.",
		})
	_refresh_tunnel_panel()


func _refresh_tunnel_panel() -> void:
	if not _tunnel_panel:
		return
	var on_rail := _rig != null and _rig.has_method("is_on_tunnel_rail") and bool(_rig.call("is_on_tunnel_rail"))
	var sig := "%s|%s|%s|%s|%s|%s" % [
		str(orion_hatch_open), str(hls_hatch_open), _pressure_state,
		str(_orion_hatch_blocked), str(_hls_hatch_blocked), str(on_rail)
	]
	if sig == _last_panel_sig:
		return
	_last_panel_sig = sig
	var orion_txt := "BLOCKED — CLEAR THE HATCHWAY" if _orion_hatch_blocked else ("OPEN" if orion_hatch_open else "CLOSED")
	var hls_txt := "BLOCKED — CLEAR THE HATCHWAY" if _hls_hatch_blocked else ("OPEN" if hls_hatch_open else "CLOSED")
	var press_txt := "EQUALIZING..." if _pressure_state == "EQUALIZING" else _pressure_state
	var guide := "GRAB THE RAIL — STICK TO SLIDE"
	if on_rail:
		guide = "ON RAIL"
	elif not orion_hatch_open or not hls_hatch_open:
		guide = "USE PANEL OR HATCH CONTROL TO OPEN"
	var t_btns := [
		{"id": "toggle_orion", "label": "ORION HATCH: CLOSE" if orion_hatch_open else "ORION HATCH: OPEN", "rect": Rect2(20, 178, 290, 56), "accent": not orion_hatch_open},
		{"id": "toggle_hls", "label": "HLS HATCH: CLOSE" if hls_hatch_open else "HLS HATCH: OPEN", "rect": Rect2(330, 178, 290, 56), "accent": not hls_hatch_open},
		{"id": "equalize", "label": "EQUALIZING..." if _pressure_state == "EQUALIZING" else "EQUALIZE PRESSURE", "rect": Rect2(20, 248, 600, 52), "accent": _pressure_state != "EQUALIZED"},
	]
	_tunnel_panel.set_content({
		"dialect": "nasa",
		"title": "NDS AIRLOCK CONTROL",
		"subtitle": "TUNNEL INTERLOCK STATION",
		"badge": "MATED",
		"metrics": [
			{"label": "MATE", "value": "MATED"},
			{"label": "ORION", "value": orion_txt},
			{"label": "HLS", "value": hls_txt},
			{"label": "PRESSURE", "value": press_txt},
		],
		"buttons": t_btns,
		"caption": guide,
	})


func _start_equalize_cycle(pending_hatch: String = "") -> void:
	if not pending_hatch.is_empty():
		_pending_open_hatch = pending_hatch
	if _pressure_state == "EQUALIZED":
		return
	if _pressure_state != "EQUALIZING":
		_pressure_state = "EQUALIZING"
		_equalize_timer = 2.0
		_refresh_tunnel_panel()


func _on_tunnel_panel_btn(bid: String) -> void:
	if bid == "equalize":
		var res := "ok"
		if _pressure_state == "EQUALIZED":
			_pressure_state = "UNEQUALIZED"
			_start_equalize_cycle("")
		elif _pressure_state != "EQUALIZING":
			_start_equalize_cycle("")
		print("[AIRLOCK] PANEL control=equalize action=cycle result=%s" % res)
	elif bid == "toggle_orion":
		var want_open := not orion_hatch_open
		var action := "open" if want_open else "close"
		if want_open and _pressure_state != "EQUALIZED":
			_start_equalize_cycle("orion")
			print("[AIRLOCK] PANEL control=orion_hatch action=open result=ok")
			return
		var ok := set_orion_hatch(want_open)
		print("[AIRLOCK] PANEL control=orion_hatch action=%s result=%s" % [action, "ok" if ok else "blocked"])
	elif bid == "toggle_hls":
		var want_open := not hls_hatch_open
		var action := "open" if want_open else "close"
		if want_open and _pressure_state != "EQUALIZED":
			_start_equalize_cycle("hls")
			print("[AIRLOCK] PANEL control=hls_hatch action=open result=ok")
			return
		var ok := set_hls_hatch(want_open)
		print("[AIRLOCK] PANEL control=hls_hatch action=%s result=%s" % [action, "ok" if ok else "blocked"])


func _on_panel_btn(bid: String) -> void:
	if bid == "toggle_orion":
		set_orion_hatch(not orion_hatch_open)
	elif bid == "toggle_hls":
		set_hls_hatch(not hls_hatch_open)


func set_orion_hatch(open: bool) -> bool:
	if _rig and absf(_rig.get_head_position().y - ORION_HATCH_Y) < 0.42:
		_orion_hatch_blocked = true
		print("[TRANSFER] HATCH_BLOCKED target=orion reason=player_in_hatchway action=%s" % ["open" if open else "close"])
		_refresh_panel()
		return false
	_orion_hatch_blocked = false
	orion_hatch_open = open
	if capsule and capsule.has_method("set_forward_hatch"):
		capsule.call("set_forward_hatch", open)
	if _rig:
		_rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
	print("[TRANSFER] ORION_HATCH state=%s zone=%s" % ["OPEN" if open else "CLOSED", current_zone])
	_refresh_panel()
	return true


func set_hls_hatch(open: bool) -> bool:
	if open and not capture_confirmed:
		print("[TRANSFER] HATCH_BLOCKED target=hls reason=capture_not_confirmed")
		return false
	if _rig and absf(_rig.get_head_position().y - HLS_HATCH_Y) < 0.42:
		_hls_hatch_blocked = true
		print("[TRANSFER] HATCH_BLOCKED target=hls reason=player_in_hatchway action=%s" % ["open" if open else "close"])
		_refresh_panel()
		return false
	_hls_hatch_blocked = false
	hls_hatch_open = open
	if _hls_door:
		_hls_door.rotation_degrees = Vector3(0.0, 0.0, -95.0 if open else 0.0)
	if _rig:
		_rig.set_axial_tunnel_state(true, orion_hatch_open, hls_hatch_open)
	print("[TRANSFER] HLS_HATCH state=%s zone=%s" % ["OPEN" if open else "CLOSED", current_zone])
	_refresh_panel()
	return true


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_H:
			if current_zone == "orion":
				set_orion_hatch(not orion_hatch_open)
			elif current_zone == "tunnel":
				if not hls_hatch_open:
					set_hls_hatch(true)
				elif not orion_hatch_open:
					set_orion_hatch(true)
			else:
				set_hls_hatch(not hls_hatch_open)


func _process(delta: float) -> void:
	if _pressure_state == "EQUALIZING":
		_equalize_timer -= delta
		if _equalize_timer <= 0.0:
			_equalize_timer = 0.0
			_pressure_state = "EQUALIZED"
			var pend := _pending_open_hatch
			_pending_open_hatch = ""
			if pend == "orion":
				set_orion_hatch(true)
			elif pend == "hls":
				set_hls_hatch(true)
			else:
				_refresh_tunnel_panel()
	if not _rig:
		return
	var hp := _rig.get_head_position()
	var hy := hp.y
	if _orion_hatch_blocked and absf(hy - ORION_HATCH_Y) >= 0.46:
		_orion_hatch_blocked = false
	if _hls_hatch_blocked and absf(hy - HLS_HATCH_Y) >= 0.46:
		_hls_hatch_blocked = false
	var next_zone := "outside"
	if _rig._is_inside_any_interior_zone(hp):
		next_zone = "orion" if hy >= ORION_HATCH_Y else ("tunnel" if hy > HLS_HATCH_Y else "cabin")
	if next_zone != current_zone:
		var prev_zone := current_zone
		current_zone = next_zone
		print("[TRANSFER] ZONE_CHANGE from=%s to=%s y=%.2f vel=%.2f" % [prev_zone, current_zone, hy, _rig.velocity.length()])
		if current_zone == "tunnel":
			_goal_pulse_target = "orion" if prev_zone == "cabin" else "hls"
			if _rig.has_method("show_tunnel_hint"):
				_rig.call("show_tunnel_hint", "FOLLOW THE LIGHTS — GRAB THE RAIL TO SLIDE.", 5.0)
				print("[TUNNEL] ENTRY_HINT_SHOWN dir_target=%s" % _goal_pulse_target)
		if current_zone == "cabin" and not first_cabin_arrival:
			first_cabin_arrival = true
			print("[TRANSFER] ARRIVED_IN_CABIN y=%.2f vel=%.2f" % [hy, _rig.velocity.length()])
			arrived_in_cabin.emit()
	_pulse_t += delta
	var pulse_val := 0.90 + 0.75 * sin(_pulse_t * 3.4)
	if _orion_goal_mat:
		_orion_goal_mat.emission_energy_multiplier = pulse_val if (current_zone == "tunnel" and _goal_pulse_target == "orion") else 0.0
	if _hls_goal_mat:
		_hls_goal_mat.emission_energy_multiplier = pulse_val if (current_zone == "tunnel" and _goal_pulse_target == "hls") else 0.0
	_refresh_tunnel_panel()


func _register_capsule_rails(registry: HandrailRegistry, r_base: StandardMaterial3D, r_hov: StandardMaterial3D) -> void:
	if capsule == null:
		return
	var interior := capsule.get_node_or_null("Interior")
	if interior == null:
		return
	var count := 0
	for child in interior.get_children():
		if child is Area3D and child.is_in_group("grabbable"):
			var area := child as Area3D
			var half_len := 0.35
			if area.get_child_count() > 0 and area.get_child(0) is CollisionShape3D:
				var cs := area.get_child(0) as CollisionShape3D
				if cs.shape is CapsuleShape3D:
					half_len = (cs.shape as CapsuleShape3D).height * 0.5
			var axis := area.global_basis.y.normalized()
			var ctr := area.global_position
			registry.register_rail("orion_" + area.name.to_lower(), "Orion " + area.name, ctr - axis * half_len, ctr + axis * half_len, null, r_base, r_hov)
			count += 1
	print("[TRANSFER] Registered %d capsule grabbable rails" % count)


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
