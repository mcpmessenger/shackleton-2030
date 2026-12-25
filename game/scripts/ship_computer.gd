# Ship's Computer engine (PRD §A6B):
# - Preserves Wave 1 offline scripted callout bank (res://data/callouts_wave1.json).
# - Adds Wave 2 live frontier-model layer via OpenRouter (openai/gpt-4.1-mini) with:
#   * Strict grounding to live ShipState telemetry + res://data/facts_corpus.md
#   * < 2.5 s latency budget (2.35 s watchdog -> mid-turn local fallback)
#   * Full offline local-mode degradation + spoken notice
#   * Local-only session log (user://computer_session.log); zero keys in repo/APK/logs.
class_name ShipComputer
extends Node

signal live_reply_ready(question: String, reply: String, mode: String, latency_ms: int)

const CALLOUTS_PATH := "res://data/callouts_wave1.json"
const FACTS_PATH := "res://data/facts_corpus.md"
const LOCAL_MODE_WAV := "res://audio/wave2/hls_local_mode.wav"
const MODEL_ID := "openai/gpt-4.1-mini"
const LIVE_TIMEOUT_SEC := 2.35

const SYSTEM_PROMPT_TEMPLATE := """You are the onboard Ship Computer aboard Starship HLS (Shackleton 2030), interfacing directly with autonomous unit OPT-SHK-01 permanently stationed at Shackleton Rim.
VOICE: Calm, concise, terse machine flight-ops register. Maximum 1-2 short spoken sentences. No markdown. No human-operator or Earth-control-link framing.
GROUNDING RULE (ABSOLUTE): Answer ONLY using the LIVE TELEMETRY and FACTS CORPUS provided below.
- Quote exact numeric values from LIVE TELEMETRY when asked about current state.
- Answer vehicle specs strictly from FACTS CORPUS.
- If ANY part asks for information NOT explicitly present (dates, official tanker counts, crew names, external facts), refuse plainly: say "No data on file" and never invent specs, counts, dates, or names.

LIVE TELEMETRY:
%s

FACTS CORPUS:
%s
"""

var ship_state: ShipState
var displays: Array[CrewDisplay] = []
var viewer_node: Node3D

var force_offline := false
var relay_base_url := ""
var facts_corpus := ""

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
var _pending_voice_stream: AudioStream
var _pending_voice_line := ""
var _pending_use_tts := false
var _chime_delay_timer: float = 0.0

var _http_ask: HTTPRequest
var _http_health: HTTPRequest
var _ask_pending := false
var _ask_start_ms: int = 0
var _ask_timer: float = 0.0
var _ask_question := ""
var _ask_snap := {}
var _direct_openrouter := false
var _announced_offline := false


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

	_http_ask = HTTPRequest.new()
	_http_ask.name = "ComputerAskHTTP"
	_http_ask.timeout = LIVE_TIMEOUT_SEC + 0.5
	add_child(_http_ask)
	_http_ask.request_completed.connect(_on_ask_completed)

	_http_health = HTTPRequest.new()
	_http_health.name = "ComputerHealthHTTP"
	_http_health.timeout = 1.6
	add_child(_http_health)
	_http_health.request_completed.connect(_on_health_completed)

	if relay_base_url.is_empty():
		relay_base_url = "http://10.0.2.2:8765" if OS.get_name() == "Android" else "http://127.0.0.1:8765"

	_load_callouts(CALLOUTS_PATH)
	_load_facts_corpus(FACTS_PATH)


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


func _load_facts_corpus(path: String) -> void:
	if FileAccess.file_exists(path):
		facts_corpus = FileAccess.get_file_as_string(path)
		print("[COMPUTER] Loaded FACTS corpus %s (%d bytes)" % [path, facts_corpus.length()])
	else:
		push_warning("[COMPUTER] Missing FACTS corpus: " + path)


func probe_connectivity() -> void:
	if force_offline:
		_set_local_mode("forced_offline", true)
		return
	if not OS.get_environment("OPENROUTER_API_KEY").strip_edges().is_empty():
		if ship_state:
			ship_state.computer_mode = "LIVE"
		print("[COMPUTER] Route=DIRECT_OPENROUTER model=%s" % MODEL_ID)
		return
	var err := _http_health.request(relay_base_url + "/health")
	if err != OK:
		_set_local_mode("health_req_err_%d" % err, true)


func _on_health_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		if ship_state:
			ship_state.computer_mode = "LIVE"
		print("[COMPUTER] Route=RELAY_LIVE url=%s model=%s" % [relay_base_url, MODEL_ID])
	else:
		_set_local_mode("relay_unreachable_%d_%d" % [result, code], true)


func _set_local_mode(reason: String, announce: bool) -> void:
	if ship_state:
		ship_state.computer_mode = "LOCAL"
	print("[COMPUTER] LOCAL_MODE reason=%s" % reason)
	if announce and not _announced_offline:
		_announced_offline = true
		speak_line(
			"local_mode_notice",
			"offline_notice",
			"Local mode active. Serving onboard telemetry and scripted callouts.",
			"LOCAL MODE ACTIVE · SERVING TELEMETRY & SCRIPTED CALLOUTS",
			LOCAL_MODE_WAV,
			5.2
		)


func ask_question(question: String, via: String = "voice") -> void:
	var q := question.strip_edges()
	if q.is_empty():
		return
	var snap := ship_state.get_telemetry_dict() if ship_state else {}
	print('[COMPUTER] ASK via=%s q="%s" snap_lox=%s snap_press=%s snap_alt=%s snap_o2=%s' % [
		via, q,
		str(snap.get("lox_pct", "?")),
		str(snap.get("cabin_pressure_kpa", "?")),
		str(snap.get("altitude_km", "?")),
		str(snap.get("cabin_o2_pct", "?")),
	])

	if force_offline:
		_answer_offline(q, snap, "offline")
		return

	if _ask_pending:
		_http_ask.cancel_request()
		_ask_pending = false

	_ask_pending = true
	_ask_start_ms = Time.get_ticks_msec()
	_ask_timer = 0.0
	_ask_question = q
	_ask_snap = snap

	var env_key := OS.get_environment("OPENROUTER_API_KEY").strip_edges()
	if not env_key.is_empty():
		_direct_openrouter = true
		var sys_prompt := SYSTEM_PROMPT_TEMPLATE % [JSON.stringify(snap), facts_corpus.substr(0, 18000)]
		var body := JSON.stringify({
			"model": MODEL_ID,
			"temperature": 0.0,
			"max_tokens": 90,
			"messages": [
				{"role": "system", "content": sys_prompt},
				{"role": "user", "content": q},
			],
		})
		var headers := PackedStringArray([
			"Authorization: Bearer " + env_key,
			"Content-Type: application/json",
		])
		var err := _http_ask.request("https://openrouter.ai/api/v1/chat/completions", headers, HTTPClient.METHOD_POST, body)
		if err != OK:
			_ask_pending = false
			_answer_offline(q, snap, "http_err_%d" % err)
	else:
		_direct_openrouter = false
		var body := JSON.stringify({
			"question": q,
			"telemetry": snap,
			"facts_text": facts_corpus.substr(0, 18000),
			"want_audio": true,
		})
		var headers := PackedStringArray(["Content-Type: application/json"])
		var err := _http_ask.request(relay_base_url + "/ask", headers, HTTPClient.METHOD_POST, body)
		if err != OK:
			_ask_pending = false
			_answer_offline(q, snap, "relay_err_%d" % err)


func _on_ask_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _ask_pending:
		return
	_ask_pending = false
	var elapsed_ms := Time.get_ticks_msec() - _ask_start_ms
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_answer_offline(_ask_question, _ask_snap, "http_%d_%d" % [result, code])
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_answer_offline(_ask_question, _ask_snap, "bad_json")
		return

	var reply := ""
	var wav_stream: AudioStream = null
	if _direct_openrouter:
		var choices: Array = parsed.get("choices", [])
		if not choices.is_empty():
			reply = str(choices[0]["message"]["content"]).strip_edges()
	else:
		if not bool(parsed.get("ok", false)):
			_answer_offline(_ask_question, _ask_snap, str(parsed.get("reason", "relay_fail")))
			return
		reply = str(parsed.get("reply", "")).strip_edges()
		var wb64 := str(parsed.get("wav_b64", ""))
		if not wb64.is_empty():
			wav_stream = _decode_wav_b64(wb64)

	if reply.is_empty():
		_answer_offline(_ask_question, _ask_snap, "empty_reply")
		return

	if ship_state:
		ship_state.computer_mode = "LIVE"
	print('[COMPUTER] LIVE_REPLY model=%s latency_ms=%d wav=%s q="%s" a="%s"' % [
		MODEL_ID, elapsed_ms, str(wav_stream != null), _ask_question, reply
	])
	_append_session_log("LIVE", _ask_question, reply, elapsed_ms)
	speak_line("live_reply", "live_ask", reply, reply.to_upper(), "", 7.5, wav_stream)
	live_reply_ready.emit(_ask_question, reply, "LIVE", elapsed_ms)


func _answer_offline(q: String, snap: Dictionary, reason: String) -> void:
	if ship_state:
		ship_state.computer_mode = "LOCAL"
	var ql := q.to_lower()
	var reply := "Local mode active. Serving onboard telemetry and scripted callouts."
	if ql.contains("lox") or ql.contains("ch4") or ql.contains("methane") or ql.contains("propellant") or ql.contains("pressure") or ql.contains("altitude") or ql.contains("telemetry") or ql.contains("status"):
		reply = "Local mode active. LOX %s percent, methane %s percent, cabin pressure %s kilopascals, altitude %s kilometers." % [
			str(snap.get("lox_pct", "?")),
			str(snap.get("ch4_pct", "?")),
			str(snap.get("cabin_pressure_kpa", "?")),
			str(snap.get("altitude_km", "?")),
		]
	var elapsed_ms := Time.get_ticks_msec() - _ask_start_ms if _ask_start_ms > 0 else 0
	print('[COMPUTER] LOCAL_FALLBACK reason=%s latency_ms=%d q="%s" a="%s"' % [reason, elapsed_ms, q, reply])
	_append_session_log("LOCAL:" + reason, q, reply, elapsed_ms)
	speak_line("local_reply", "local_ask", reply, reply.to_upper(), LOCAL_MODE_WAV, 6.8)
	live_reply_ready.emit(q, reply, "LOCAL", elapsed_ms)


func _decode_wav_b64(b64: String) -> AudioStreamWAV:
	var raw := Marshalls.base64_to_raw(b64)
	if raw.size() <= 44:
		return null
	# Locate "data" chunk in RIFF/WAV header
	var pos := 12
	var mix_rate := 22050
	while pos + 8 <= raw.size():
		var cid := raw.slice(pos, pos + 4).get_string_from_ascii()
		var csize := raw.decode_u32(pos + 4)
		if cid == "fmt " and pos + 16 <= raw.size():
			mix_rate = raw.decode_u32(pos + 12)
		elif cid == "data":
			var end_p := mini(pos + 8 + csize, raw.size())
			var wav := AudioStreamWAV.new()
			wav.format = AudioStreamWAV.FORMAT_16_BITS
			wav.mix_rate = mix_rate
			wav.stereo = false
			wav.data = raw.slice(pos + 8, end_p)
			return wav
		pos += 8 + csize
	return null


func _append_session_log(mode: String, q: String, a: String, latency_ms: int) -> void:
	var f := FileAccess.open("user://computer_session.log", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open("user://computer_session.log", FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(JSON.stringify({
			"t_ms": Time.get_ticks_msec(),
			"mode": mode,
			"model": MODEL_ID,
			"latency_ms": latency_ms,
			"q": q,
			"a": a,
		}))
		f.close()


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
	duration_sec: float = 5.5,
	preloaded_stream: AudioStream = null
) -> void:
	var line := ship_state.format_template(line_template) if ship_state else line_template
	var caption := ship_state.format_template(caption_template) if ship_state else caption_template
	_queue.append({
		"id": id,
		"trigger": trigger_name,
		"line": line,
		"caption": caption,
		"audio": audio_path,
		"stream": preloaded_stream,
		"duration_sec": duration_sec,
	})


func _process(delta: float) -> void:
	if _ask_pending:
		_ask_timer += delta
		if _ask_timer >= LIVE_TIMEOUT_SEC:
			_ask_pending = false
			_http_ask.cancel_request()
			_answer_offline(_ask_question, _ask_snap, "timeout")

	if _chime_delay_timer > 0.0:
		_chime_delay_timer -= delta
		if _chime_delay_timer <= 0.0:
			_play_pending_voice()

	if _active:
		_active_timer -= delta
		if _active_timer <= 0.0:
			_active = false
			if _queue.is_empty():
				var standby := "LIVE MODE · STANDING BY" if (ship_state and ship_state.computer_mode == "LIVE") else "LOCAL MODE · STANDING BY"
				for d in displays:
					d.set_caption("", standby, false)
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
	_pending_voice_stream = item.get("stream", null)
	_pending_voice_line = str(item.get("line", ""))
	_pending_use_tts = (
		_pending_voice_stream == null
		and (item["id"] == "w1_idle_systems" or item["trigger"] == "live_ask")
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
	if _pending_voice_stream != null:
		_voice_player.stream = _pending_voice_stream
		_voice_player.play()
		print("[COMPUTER] VOICE relay_wav=played")
		return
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
