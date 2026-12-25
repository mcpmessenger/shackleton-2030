# Diegetic HLS Cabin Comms Panel for §A6B Ship's Computer (zero edits to Wave 1 rig/displays).
# - Voice-first PTT (hold V, gamepad Y, or tap [HOLD TO TALK])
# - Text fallback (press T, or tap quick probe buttons on the panel)
# - [MISSION SELECT (M)] button to return to Mission Select at any time.
class_name ShipComputerUI
extends Node3D

signal menu_requested()
signal descent_requested()

const Q_TELEMETRY := "What are our current LOX percentage, cabin pressure, and orbital altitude?"
const Q_SPECS := "How tall is the Starship HLS upper stage, what is its diameter, and how many Raptor engines does it have?"
const Q_REFUSAL := "What is the exact launch date of Artemis VII, how many tanker flights are officially manifested, and what is the crew commander's name?"

var panel: BeatPanel
var computer: ShipComputer
var ship_state: ShipState
var _last_mode := ""
var _last_reply := "Hold V / Y for PTT, press T for text, or tap a quick query below."
var _ptt_down := false
var _prev_ray_down := false


func build(comp: ShipComputer, state: ShipState) -> void:
	name = "ShipComputerUI"
	computer = comp
	ship_state = state

	panel = BeatPanel.new()
	add_child(panel)
	panel.build(960, 440, Vector2(1.10, 0.50), "spacex", "comms_panel", false)
	# Mounted near mid-port stanchion facing spawn, clear of CrewDisplay & handrail grabs
	position = Vector3(-1.42, 1.12, 0.92)
	look_at(Vector3(0.0, 1.45, 1.85), Vector3.UP)
	rotate_object_local(Vector3.UP, PI)
	panel.button_pressed.connect(_on_button)

	computer.live_reply_ready.connect(func(_q: String, r: String, mode: String, ms: int):
		_last_reply = "[%s %dms] %s" % [mode, ms, r]
		_refresh()
	)
	_refresh()


func _refresh() -> void:
	if not panel:
		return
	var mode_txt := ship_state.computer_mode if ship_state else "LOCAL"
	_last_mode = mode_txt
	panel.set_content({
		"dialect": "spacex",
		"title": "SHIP COMPUTER COMMS  ·  §A6B",
		"subtitle": "AFTER LANDING: AIRLOCK IS FORWARD OF THE CABIN BAY — FOLLOW THE LIT FRAME.",
		"badge": "PTT ACTIVE" if _ptt_down else (mode_txt + " MODE"),
		"buttons": [
			{"id": "ptt", "label": "HOLD TO TALK  (V / Y)", "rect": Rect2(22, 82, 294, 52), "accent": _ptt_down},
			{"id": "q_tel", "label": "ASK: LIVE TELEMETRY", "rect": Rect2(332, 82, 300, 52)},
			{"id": "q_spec", "label": "ASK: HLS SPECS", "rect": Rect2(648, 82, 290, 52)},
			{"id": "q_refuse", "label": "ASK: OUT-OF-CORPUS", "rect": Rect2(22, 150, 300, 50)},
			{"id": "descent", "label": "BEGIN DESCENT  (G)", "rect": Rect2(338, 150, 300, 50), "accent": true},
			{"id": "menu", "label": "MISSION SELECT  (M)", "rect": Rect2(654, 150, 284, 50)},
		],
		"caption": _last_reply,
		"status_line": "HOLD V / Y PTT · T TEXT INPUT · G BEGIN DESCENT · M MISSION SELECT",
		"credit": "NO WEB ACCESS · LOCAL LOG ONLY",
	})


func _on_button(btn_id: String) -> void:
	if btn_id == "ptt" or btn_id == "q_tel":
		computer.ask_question(Q_TELEMETRY, "comms_panel")
	elif btn_id == "q_spec":
		computer.ask_question(Q_SPECS, "comms_panel")
	elif btn_id == "q_refuse":
		computer.ask_question(Q_REFUSAL, "comms_panel")
	elif btn_id == "descent":
		descent_requested.emit()
	elif btn_id == "menu":
		menu_requested.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.keycode == KEY_V:
			if ek.pressed and not ek.echo:
				_ptt_down = true
				_refresh()
			elif not ek.pressed and _ptt_down:
				_ptt_down = false
				computer.ask_question(Q_TELEMETRY, "ptt_v")
				_refresh()
		elif ek.keycode == KEY_T and ek.pressed and not ek.echo:
			computer.ask_question(Q_SPECS, "text_t")
		elif ek.keycode == KEY_G and ek.pressed and not ek.echo:
			descent_requested.emit()
		elif ek.keycode == KEY_M and ek.pressed and not ek.echo:
			menu_requested.emit()


func check_ray_tap(ray_origin: Vector3, ray_dir: Vector3, pressed: bool) -> bool:
	if not panel:
		return false
	var hit := panel.raycast_uv(ray_origin, ray_dir, 4.5)
	if bool(hit.get("hit", false)):
		panel.update_hover(hit["uv"])
		if pressed and not _prev_ray_down:
			_prev_ray_down = true
			return not panel.handle_tap(hit["uv"]).is_empty()
	else:
		panel.clear_hover()
	if not pressed:
		_prev_ray_down = false
	return false


func _process(_delta: float) -> void:
	if ship_state and ship_state.computer_mode != _last_mode:
		_refresh()
