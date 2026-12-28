# Extensible data-driven Objective Thread & Diegetic Guide Light (0.8.0 UX Pass).
class_name ObjectiveSystem
extends RefCounted

const DEFAULT_STEPS := [
	{"id": "descend_to_surface", "text": "01 DESCEND — Use main console to begin powered descent", "anchor": "float_console", "event": "descent_started"},
	{"id": "unbuckle_and_hatch", "text": "Unbuckle and climb down the floor hatch to Deck 1 berths", "anchor": "float_floor_hatch", "event": "deck_transit_deck1"},
	{"id": "take_floor_hatch", "text": "Take the floor hatch down to Deck 2 airlock", "anchor": "deck1_floor_hatch", "event": "deck_transit_airlock"},
	{"id": "cycle_airlock_out", "text": "Enter the airlock and cycle out", "anchor": "airlock_inner_door", "event": "airlock_cycle_out_done"},
	{"id": "ride_elevator_down", "text": "Board the elevator and ride it down", "anchor": "elevator_platform", "event": "elevator_bottom_exit"},
	{"id": "scan_shadow_ice", "text": "Cross into the permanent shadow and scan for ice", "anchor": "shadow_entry_point", "event": "prospect_scan_shadow"},
	{"id": "mark_rich_ground", "text": "Drop a survey marker on rich ground (60%+)", "anchor": "live_scanner_prompt", "event": "prospect_marker_rich"},
	{"id": "extract_load", "text": "Extract a load at a marked hotspot", "anchor": "marked_hotspot", "event": "extract_loaded"},
]

var steps: Array[Dictionary] = []
var current_idx: int = 0
var thread_complete: bool = false
var briefing_active: bool = false


func _init() -> void:
	for s in DEFAULT_STEPS:
		steps.append(s.duplicate())


func register_step(step_id: String, text: String, anchor: String, completion_event: String) -> void:
	steps.append({"id": step_id, "text": text, "anchor": anchor, "event": completion_event})


func start_thread(start_idx: int = 0) -> void:
	current_idx = clampi(start_idx, 0, maxi(0, steps.size() - 1))
	thread_complete = false
	if not steps.is_empty():
		print("[UX] OBJECTIVE %d \"%s\"" % [current_idx + 1, str(steps[current_idx]["text"])])
		print("[UX] GUIDE target=%s" % str(steps[current_idx]["anchor"]))


func notify_event(ev_id: String) -> bool:
	if thread_complete or current_idx >= steps.size():
		return false
	if str(steps[current_idx]["event"]) != ev_id:
		return false
	current_idx += 1
	if current_idx >= steps.size():
		thread_complete = true
		print("[UX] THREAD_COMPLETE")
		print("[UX] GUIDE target=none")
	else:
		print("[UX] OBJECTIVE %d \"%s\"" % [current_idx + 1, str(steps[current_idx]["text"])])
		print("[UX] GUIDE target=%s" % str(steps[current_idx]["anchor"]))
	return true


func set_briefing_active(active: bool) -> void:
	briefing_active = active


func get_hud_line(in_ship: bool = true) -> String:
	if briefing_active:
		return "UNIT DIRECTIVES — EXTRACT WATER ICE · HAUL · PROCESS · BANK"
	if thread_complete or current_idx >= steps.size():
		return "OBJECTIVE — Return via the elevator and airlock" if in_ship else "OBJECTIVE — Prospect the shadow — mark rich ground"
	return "OBJECTIVE — %s" % str(steps[current_idx]["text"])


func get_current_anchor() -> String:
	if thread_complete or current_idx >= steps.size():
		return ""
	return str(steps[current_idx]["anchor"])


static func build_guide_light() -> Node3D:
	var root := Node3D.new()
	root.name = "DiegeticGuideLight"

	var m_beam := StandardMaterial3D.new()
	m_beam.albedo_color = Color(0.16, 0.82, 1.0, 0.28)
	m_beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_beam.emission_enabled = true
	m_beam.emission = Color(0.16, 0.82, 1.0)
	m_beam.emission_energy_multiplier = 1.6
	m_beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var pillar := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.06; pm.bottom_radius = 0.14; pm.height = 1.6
	pm.radial_segments = 8; pm.rings = 1
	pillar.mesh = pm; pillar.material_override = m_beam
	pillar.position = Vector3(0.0, 0.80, 0.0)
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pillar)

	var m_chev := StandardMaterial3D.new()
	m_chev.albedo_color = Color(0.32, 0.94, 1.0, 1.0)
	m_chev.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_chev.emission_enabled = true
	m_chev.emission = Color(0.24, 0.88, 1.0)
	m_chev.emission_energy_multiplier = 2.2
	m_chev.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for sgn in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.24, 0.04, 0.04)
		arm.mesh = bm; arm.material_override = m_chev
		arm.position = Vector3(sgn * 0.08, 1.55, 0.0)
		arm.rotation_degrees = Vector3(0.0, 0.0, sgn * 32.0)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(arm)

	return root


static func update_guide_fade(guide: Node3D, cam_pos: Vector3, fade_radius: float = 1.5) -> void:
	if guide == null or not guide.visible:
		return
	var d := cam_pos.distance_to(guide.global_position)
	var fade := clampf((d - 0.55) / maxf(fade_radius - 0.55, 0.05), 0.0, 1.0)
	for child in guide.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mat:
				var base_a := 0.28 if mi.mesh is CylinderMesh else 1.0
				mat.albedo_color.a = base_a * fade
				mat.emission_energy_multiplier = (1.6 if mi.mesh is CylinderMesh else 2.2) * fade
			mi.visible = fade > 0.02
