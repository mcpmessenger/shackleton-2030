# Scripted ship's computer callout engine (PRD §A6B offline/local half).
# Data-driven via res://data/callouts_wave1.json so Wave 2's live frontier model
# can invoke the exact same speak_line() caption + audio routing surface.
class_name ShipComputer
extends Node

const CALLOUTS_PATH := "res://data/callouts_wave1.json"

var ship_state: ShipState
var displays: Array[CrewDisplay] = []
var viewer_node: Node3D

var _callouts_by_trigger: Dictionary = {}
var _fired_triggers: Dictionary = {}
var _queue: Array[Dictionary] = []
var _active := false
var _active_timer: float = 0.0
var _active_display: CrewDisplay

var _chime_player: AudioStreamPlayer3D
var _voice_player: AudioStreamPlayer3D
var _chime_stream: AudioStreamWAV
var _pending_voice_path := ""
var _pending_voice_line := ""
var _pending_use_tts := false
var _chime_delay_timer: float = 0.0


func setup(state: ShipState, crew_displays: Array[CrewDisplay], viewer: Node3D) -> void:
	ship_state = state
	displays = crew_displays
	viewer_node = viewer

	_chime_stream = _build_comms_chime()
	_chime_player = AudioStreamPlayer3D.new()
	_chime_player.name = "ComputerChime"
	_chime_player.stream = _chime_stream
	_chime_player.unit_size = 4.0
	_chime_player.volume_db = -6.0
	add_child(_chime_player)

	_voice_player = AudioStreamPlayer3D.new()
	_voice_player.name = "ComputerVoice"
	_voice_player.unit_size = 5.0
	_voice_player.volume_db = -2.0
	add_child(_voice_player)

	_load_callouts(CALLOUTS_PATH)


func _load_callouts(path: String) -> void:
	_callouts_by_trigger.clear()
	if not FileAccess.file_exists(path):
		push_error("[COMPUTER] Missing callouts file: " + path)
		return
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[COMPUTER] Invalid JSON in callouts file: " + path)
		return
	var entries: Array = parsed.get("callouts", [])
	for item in entries:
		if typeof(item) == TYPE_DICTIONARY and item.has("trigger"):
			_callouts_by_trigger[str(item["trigger"])] = item
	print("[COMPUTER] Loaded %d callouts from %s (mode=%s)" % [
		_callouts_by_trigger.size(), path, str(parsed.get("mode", "local"))
	])


func has_fired(trigger_name: String) -> bool:
	return _fired_triggers.has(trigger_name)


func trigger_event(trigger_name: String, once: bool = true) -> void:
	if once and _fired_triggers.has(trigger_name):
		return
	if not _callouts_by_trigger.has(trigger_name):
		push_warning("[COMPUTER] Unknown trigger: " + trigger_name)
		return
	_fired_triggers[trigger_name] = true
	var entry: Dictionary = _callouts_by_trigger[trigger_name]
	var id := str(entry.get("id", trigger_name))
	var line := str(entry.get("line", ""))
	var caption := str(entry.get("caption", line.to_upper()))
	var audio_path := str(entry.get("audio", ""))
	var dur := float(entry.get("duration_sec", 5.5))
	speak_line(id, trigger_name, line, caption, audio_path, dur)


# Provider-agnostic public surface shared by Wave 1 scripted bank and Wave 2 live model.
func speak_line(
	id: String,
	trigger_name: String,
	line_template: String,
	caption_template: String,
	audio_path: String = "",
	duration_sec: float = 5.5
) -> void:
	var line := ship_state.format_template(line_template) if ship_state else line_template
	var caption := ship_state.format_template(caption_template) if ship_state else caption_template
	_queue.append({
		"id": id,
		"trigger": trigger_name,
		"line": line,
		"caption": caption,
		"audio": audio_path,
		"duration_sec": duration_sec,
	})


func _process(delta: float) -> void:
	if _chime_delay_timer > 0.0:
		_chime_delay_timer -= delta
		if _chime_delay_timer <= 0.0:
			_play_pending_voice()

	if _active:
		_active_timer -= delta
		if _active_timer <= 0.0:
			_active = false
			if _queue.is_empty():
				for d in displays:
					d.set_caption("", "LOCAL MODE · STANDING BY", false)
	if not _active and not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		_dispatch_callout(item)


func _find_nearest_display() -> Dictionary:
	if displays.is_empty():
		return {"display": null, "dist": -1.0, "summary": "none"}
	var origin_pos := viewer_node.global_position if viewer_node else Vector3.ZERO
	var best: CrewDisplay = displays[0]
	var best_dist := origin_pos.distance_to(best.global_position)
	var parts: Array[String] = []
	for d in displays:
		var dist := origin_pos.distance_to(d.global_position)
		parts.append("%s=%.2fm" % [d.display_id, dist])
		if dist < best_dist:
			best_dist = dist
			best = d
	return {
		"display": best,
		"dist": best_dist,
		"summary": ", ".join(parts),
	}


func _dispatch_callout(item: Dictionary) -> void:
	_active = true
	_active_timer = float(item.get("duration_sec", 5.5))

	var pick := _find_nearest_display()
	_active_display = pick["display"]
	var disp_id := _active_display.display_id if _active_display else "none"
	var dist := float(pick["dist"])

	for d in displays:
		if d == _active_display:
			d.set_caption(item["id"], item["caption"], true)
		else:
			d.set_caption("", "ACTIVE ON %s" % disp_id.to_upper(), false)

	if _active_display:
		_chime_player.global_position = _active_display.global_position
		_voice_player.global_position = _active_display.global_position

	_chime_player.play()
	_pending_voice_path = str(item.get("audio", ""))
	_pending_voice_line = str(item.get("line", ""))
	# If this is the live-telemetry idle callout and desktop OS TTS is available, speak live interpolated text.
	# On Android (PICO emulator has no system TTS engine), use the bundled fallback WAV cleanly without init error.
	_pending_use_tts = (
		item["id"] == "w1_idle_systems"
		and OS.get_name() != "Android"
		and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)
		and DisplayServer.tts_get_voices().size() > 0
	)
	_chime_delay_timer = 0.24

	print('[COMPUTER] FIRE id=%s trigger=%s display=%s dist=%.2fm (%s) caption="%s" line="%s"' % [
		item["id"],
		item["trigger"],
		disp_id,
		dist,
		pick["summary"],
		item["caption"],
		item["line"],
	])


func _play_pending_voice() -> void:
	if _pending_use_tts:
		var voices := DisplayServer.tts_get_voices_for_language("en")
		if voices.is_empty():
			voices = DisplayServer.tts_get_voices()
		if not voices.is_empty():
			DisplayServer.tts_speak(_pending_voice_line, voices[0], 90, 1.0, 0.96, 0, true)
			print("[COMPUTER] VOICE tts live line spoken")
			return
	if not _pending_voice_path.is_empty() and ResourceLoader.exists(_pending_voice_path):
		var stream := ResourceLoader.load(_pending_voice_path) as AudioStream
		if stream:
			_voice_player.stream = stream
			_voice_player.play()
			print("[COMPUTER] VOICE wav=%s" % _pending_voice_path)
			return
	print("[COMPUTER] VOICE tone+caption only (missing=%s)" % _pending_voice_path)


func _build_comms_chime() -> AudioStreamWAV:
	# Gentle two-tone aerospace intercom chime (880 Hz -> 1175 Hz, 0.22 s, 22050 Hz mono PCM16)
	var mix_rate := 22050
	var dur := 0.22
	var samples := int(mix_rate * dur)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(mix_rate)
		var freq := 880.0 if t < 0.095 else 1174.66
		var local_t := t if t < 0.095 else (t - 0.095)
		var seg_len := 0.095 if t < 0.095 else (dur - 0.095)
		var env := minf(local_t / 0.008, 1.0) * maxf(0.0, 1.0 - (local_t / seg_len))
		var v := sin(TAU * freq * t) * env * 0.42
		var pcm := clampi(int(v * 32767.0), -32767, 32767)
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
