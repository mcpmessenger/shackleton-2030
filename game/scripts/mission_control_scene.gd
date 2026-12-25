# Mission Control Room destination + Coverage Director (v0.3.0).
# Wraps res://mission_control/mission_control.tscn without modifying package internals.
class_name MissionControlScene
extends Node3D

signal proceed_to_orion()
signal menu_requested()

const STORY_SEQUENCE := ["hls_launch", "leo_topoff", "heo_topoff", "sls_launch"]

var room: Node3D
var panel: BeatPanel
var extra_monitors: Array = []
var camera_anchor := Vector3(0.0, 2.30, 3.60)
var camera_look_at := Vector3(0.0, 2.45, -4.94)

var _registered := {}
var _coverage_active := false
var _coverage_done := false
var _seq_idx := -1
var _active_clip_id := ""
var _clip_elapsed := 0.0
var _skip_timer := 0.0
var _met_s := 0.0
var _clock_timer := 0.0
var _telem_timer := 0.0
var _tx_idx := 0
var _last_panel_sig := ""


func build() -> void:
	name = "MissionControlDestination"

	# Low ambient WorldEnvironment scoped to Mission Control only (per INTEGRATION.md)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.012, 0.020)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.30, 0.40)
	env.ambient_light_energy = 0.14
	VisualGrade.apply(env)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var mc_scene := preload("res://mission_control/mission_control.tscn")
	room = mc_scene.instantiate() as Node3D
	room.connect("clip_started", _on_clip_started)
	room.connect("clip_finished", _on_clip_finished)

	# Register available NASA / mission clips before add_child per INTEGRATION.md
	var candidates := {
		"hls_launch": "res://media/hls_launch.ogv",
		"leo_topoff": "res://media/leo_topoff.ogv",
		"heo_topoff": "res://media/heo_topoff.ogv",
		"sls_launch": "res://media/pad.ogv",
	}
	for cid in candidates.keys():
		var path: String = candidates[cid]
		if ResourceLoader.exists(path):
			room.call("register_clip", cid, path)
			_registered[cid] = path
			print("[MC] CLIP_REGISTERED id=%s path=%s" % [cid, path])

	add_child(room)

	extra_monitors.clear()
	for s_spec in [
		["mc_main", "ScreenMain", "_main_vp", Vector2(6.6, 3.71)],
		["mc_telemetry", "ScreenLeft", "_left_vp", Vector2(2.5, 3.2)],
		["mc_comms", "ScreenRight", "_right_vp", Vector2(2.5, 3.2)],
	]:
		var mid: String = s_spec[0]
		var anc := room.get_node_or_null(str(s_spec[1])) as Node3D
		var vp := room.get(str(s_spec[2])) as SubViewport
		if anc and vp:
			var mon := ExternalScreenMonitor.new()
			add_child(mon)
			mon.global_transform = anc.global_transform
			mon.setup(mid, s_spec[3], vp)
			extra_monitors.append(mon)

	var eye := room.get_node_or_null("PlayerStand/Eye") as Node3D
	if eye:
		camera_anchor = eye.global_position
	var scr_main := room.get_node_or_null("ScreenMain") as Node3D
	if scr_main:
		camera_look_at = scr_main.global_position

	room.call("set_clock", 0.0)
	room.call("set_event_banner", "TRACKING — MISSION CONTROL STANDBY")
	room.call("set_telemetry", 0.0, "STARSHIP HLS / ORION", "PRE-COVERAGE", 0.0, 0.0, 100.0, "RUN COVERAGE")
	room.call("push_transcript", "FLIGHT", "Mission Control online. Tracking board nominal. Ready for launch coverage.")

	# Compact glass control console in front of PlayerStand railing (leaves main wall unobstructed)
	panel = BeatPanel.new()
	panel.name = "MissionControlGlassConsole"
	add_child(panel)
	panel.build(720, 260, Vector2(0.84, 0.30), "spacex", "mc_control_panel", false)
	panel.position = Vector3(0.0, 1.38, 2.75)
	panel.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	panel.button_pressed.connect(_on_panel_btn)
	_refresh_panel()


func start_coverage() -> void:
	if _coverage_active:
		return
	_coverage_active = true
	_coverage_done = false
	_seq_idx = -1
	_met_s = 0.0
	_skip_timer = 0.0
	_telem_timer = 0.0
	print("[MC] COVERAGE_STARTED")
	_advance_sequence()
	_refresh_panel()


func stop_coverage() -> void:
	if not _coverage_active:
		return
	_coverage_active = false
	_coverage_done = true
	_active_clip_id = ""
	_skip_timer = 0.0
	if room:
		room.call("stop_clip")
		room.call("set_event_banner", "TRACKING — COVERAGE COMPLETE")
		room.call("push_transcript", "FLIGHT", "Coverage standby. Ready to proceed to Orion.")
	print("[MC] COVERAGE_STOPPED")
	_refresh_panel()


func _advance_sequence() -> void:
	_seq_idx += 1
	_clip_elapsed = 0.0
	_tx_idx = 0
	if _seq_idx >= STORY_SEQUENCE.size():
		_coverage_active = false
		_coverage_done = true
		_active_clip_id = ""
		if room:
			room.call("stop_clip")
			room.call("set_event_banner", "COVERAGE COMPLETE — PROCEED TO ORION")
			room.call("set_telemetry", _met_s, "ORION / HLS STACK", "PRE-DOCKING", 185.0, 7790.0, 98.0, "PROCEED TO ORION")
			room.call("push_transcript", "FLIGHT", "All available launch feeds complete. Crew cleared to proceed to Orion.")
		print("[MC] COVERAGE_FINISHED")
		_refresh_panel()
		return

	var cid: String = STORY_SEQUENCE[_seq_idx]
	if not _registered.has(cid):
		_active_clip_id = ""
		_skip_timer = 2.0
		var pending_banner := "LEO TOP-OFF — COVERAGE PENDING" if cid == "leo_topoff" else "HEO TOP-OFF — COVERAGE PENDING"
		var pending_phase := "LEO TOP-OFF (PENDING)" if cid == "leo_topoff" else "HEO TOP-OFF (PENDING)"
		if room:
			room.call("set_event_banner", pending_banner)
			room.call("set_telemetry", _met_s, "STARSHIP DEPOT", pending_phase, 240.0 if cid == "leo_topoff" else 1850.0, 7760.0 if cid == "leo_topoff" else 8920.0, 82.0, "NEXT FEED")
			room.call("push_transcript", "FLIGHT", "%s — advancing to next coverage window." % pending_banner)
		print("[MC] CLIP_SKIPPED id=%s reason=unregistered" % cid)
		_refresh_panel()
		return

	_active_clip_id = cid
	if room:
		room.call("play_clip", cid)
	_refresh_panel()


func _on_clip_started(clip_id: String) -> void:
	print("[MC] clip_started id=%s" % clip_id)
	_clip_elapsed = 0.0
	_tx_idx = 0
	if not room:
		return
	if clip_id == "hls_launch":
		room.call("set_event_banner", "LIFTOFF")
		room.call("push_transcript", "BOOSTER", "HLS Starship liftoff! Tower clear, 33 Raptors nominal.")
	elif clip_id == "sls_launch":
		room.call("set_event_banner", "SLS LAUNCH")
		room.call("push_transcript", "CAPCOM", "Artemis liftoff! SLS clearing the tower, Orion crew nominal.")


func _on_clip_finished(clip_id: String) -> void:
	print("[MC] clip_finished id=%s" % clip_id)
	if _coverage_active and clip_id == _active_clip_id:
		_advance_sequence()


func _process(delta: float) -> void:
	_met_s += delta
	_clock_timer += delta
	if _clock_timer >= 0.5:
		_clock_timer = 0.0
		if room:
			room.call("set_clock", _met_s)

	if not _coverage_active:
		return

	if _skip_timer > 0.0:
		_skip_timer -= delta
		if _skip_timer <= 0.0:
			_skip_timer = 0.0
			_advance_sequence()
		return

	if _active_clip_id.is_empty():
		return

	_clip_elapsed += delta
	_telem_timer += delta
	if _telem_timer >= 0.5:
		_telem_timer = 0.0
		_push_clip_telemetry(_active_clip_id, _clip_elapsed)
	_push_clip_transcript(_active_clip_id, _clip_elapsed)


func _push_clip_telemetry(cid: String, t: float) -> void:
	if not room:
		return
	var u := clampf(t / 10.0, 0.0, 1.0)
	if cid == "hls_launch":
		var alt := lerpf(0.2, 185.0, u * u)
		var vel := lerpf(42.0, 7790.0, u)
		var prop := lerpf(99.0, 22.0, u)
		var phase := "LIFTOFF" if u < 0.30 else ("MAX-Q" if u < 0.60 else "MECO / STAGE SEP")
		var nxt := "MAX-Q" if u < 0.30 else ("MECO" if u < 0.60 else "LEO INSERTION")
		room.call("set_telemetry", _met_s, "STARSHIP HLS", phase, alt, vel, prop, nxt)
		if u >= 0.65:
			room.call("set_event_banner", "LIFTOFF — MECO / STAGE SEP")
	elif cid == "sls_launch":
		var alt := lerpf(0.1, 162.0, u * u)
		var vel := lerpf(35.0, 7760.0, u)
		var prop := lerpf(99.0, 31.0, u)
		var phase := "SLS LIFTOFF" if u < 0.35 else ("SRB SEP" if u < 0.70 else "CORE STAGE ASCENT")
		var nxt := "SRB SEP" if u < 0.35 else ("CORE MECO" if u < 0.70 else "ORION TLI PREP")
		room.call("set_telemetry", _met_s, "SLS / ORION", phase, alt, vel, prop, nxt)


func _push_clip_transcript(cid: String, t: float) -> void:
	if not room:
		return
	if cid == "hls_launch":
		if _tx_idx == 0 and t >= 3.0:
			_tx_idx = 1
			room.call("push_transcript", "FLIGHT", "Passing Max-Q on Starship HLS. Chamber pressures nominal.")
		elif _tx_idx == 1 and t >= 6.5:
			_tx_idx = 2
			room.call("push_transcript", "SHIP COMPUTER", "Hot-stage separation confirmed. HLS upper stage ignition.")
	elif cid == "sls_launch":
		if _tx_idx == 0 and t >= 2.5:
			_tx_idx = 1
			room.call("push_transcript", "BOOSTER", "SRB burnout and clean separation. Core stage nominal.")
		elif _tx_idx == 1 and t >= 5.5:
			_tx_idx = 2
			room.call("push_transcript", "CAPCOM", "Orion spacecraft is go for orbit insertion.")


func _refresh_panel() -> void:
	if not panel:
		return
	var sig := "%s|%s|%s" % [str(_coverage_active), str(_coverage_done), _active_clip_id]
	if sig == _last_panel_sig:
		return
	_last_panel_sig = sig
	var cov_label := "STOP COVERAGE" if _coverage_active else "RUN COVERAGE"
	var btns := [
		{"id": "coverage_toggle", "label": cov_label, "rect": Rect2(20, 96, 215, 72), "accent": not _coverage_active and not _coverage_done},
		{"id": "proceed_orion", "label": "PROCEED TO ORION", "rect": Rect2(252, 96, 225, 72), "accent": _coverage_done},
		{"id": "mission_select", "label": "MISSION SELECT", "rect": Rect2(494, 96, 206, 72), "accent": false},
	]
	var status_txt := "PLAYING: %s" % _active_clip_id.to_upper() if (_coverage_active and not _active_clip_id.is_empty()) else ("COVERAGE RUNNING" if _coverage_active else ("READY FOR ORION" if _coverage_done else "STANDBY"))
	panel.set_content({
		"dialect": "spacex",
		"title": "MISSION CONTROL",
		"subtitle": "LAUNCH & ORBITAL COVERAGE DIRECTOR",
		"badge": status_txt,
		"buttons": btns,
		"caption": "Run launch coverage, or proceed directly to Orion (Beat 4).",
	})


func _on_panel_btn(bid: String) -> void:
	if bid == "coverage_toggle":
		if _coverage_active:
			stop_coverage()
		else:
			start_coverage()
	elif bid == "proceed_orion":
		proceed_to_orion.emit()
	elif bid == "mission_select":
		menu_requested.emit()
