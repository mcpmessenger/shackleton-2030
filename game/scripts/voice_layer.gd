# Shackleton 2030 — Push-to-Talk Voice Layer & Command Palette (0.11.0).
# Routes all recognized/selected commands strictly through ActionRegistry.
class_name VoiceLayer
extends RefCounted

const GRAMMAR := [
	{"id": "airlock_cycle", "phrase": "cycle airlock", "keys": ["cycle", "airlock"]},
	{"id": "open_inner_door", "phrase": "open inner door", "keys": ["inner", "door"]},
	{"id": "open_outer_door", "phrase": "open outer door", "keys": ["outer", "door"]},
	{"id": "call_elevator", "phrase": "call elevator", "keys": ["call", "elevator"]},
	{"id": "elev_down", "phrase": "ride down", "keys": ["ride", "down"]},
	{"id": "elev_up", "phrase": "ride up", "keys": ["ride", "up"]},
	{"id": "step_off_elevator", "phrase": "step off", "keys": ["step", "off"]},
	{"id": "stop_move", "phrase": "stop", "keys": ["stop"]},
	{"id": "board_rover", "phrase": "board rover", "keys": ["board", "rover"]},
	{"id": "exit_rover", "phrase": "step down", "keys": ["step", "down"]},
	{"id": "toggle_scanner", "phrase": "scan", "keys": ["scan"]},
	{"id": "drop_marker", "phrase": "drop marker", "keys": ["marker"]},
	{"id": "extract_regolith", "phrase": "extract", "keys": ["extract"]},
	{"id": "load_rover", "phrase": "load rover", "keys": ["load", "rover"]},
	{"id": "unload_rover", "phrase": "unload rover", "keys": ["unload", "rover"]},
	{"id": "freight_up", "phrase": "freight up", "keys": ["freight"]},
	{"id": "deposit_hopper", "phrase": "deposit hopper", "keys": ["hopper"]},
	{"id": "process_batch", "phrase": "process", "keys": ["process"]},
	{"id": "fill_water", "phrase": "fill water", "keys": ["fill", "water"]},
	{"id": "fill_propellant", "phrase": "fill propellant", "keys": ["fill", "propellant"]},
	{"id": "deposit_depot", "phrase": "deposit depot", "keys": ["depot"]},
	{"id": "headlights", "phrase": "lights", "keys": ["light"]},
	{"id": "status_callout", "phrase": "status", "keys": ["status"]},
	{"id": "menu", "phrase": "menu", "keys": ["menu"]},
	{"id": "objectives_callout", "phrase": "objectives", "keys": ["objective"]},
]

var recognizer_available := false
var unavailable_reason := ""
var listening := false
var last_heard := ""
var last_matched := ""
var last_result := ""


func probe_recognizer() -> void:
	if Engine.has_singleton("SpeechRecognizer"):
		recognizer_available = true
		unavailable_reason = ""
		print("[VOICE] READY backend=SpeechRecognizer")
	else:
		recognizer_available = false
		unavailable_reason = "no_android_speech_recognizer_plugin_or_service"
		print("[VOICE] UNAVAILABLE %s" % unavailable_reason)


func begin_ptt() -> void:
	listening = true
	if not recognizer_available:
		last_heard = "(mic unavailable — use palette)"
		print("[VOICE] UNAVAILABLE %s" % unavailable_reason)


func end_ptt(registry: ActionRegistry, heard_override: String = "") -> Dictionary:
	listening = false
	if not heard_override.is_empty():
		return dispatch_phrase(heard_override, registry)
	if not recognizer_available:
		last_result = "VOICE UNAVAILABLE — USE PALETTE"
		return {"ok": false, "reason": last_result}
	return {"ok": false, "reason": "NO SPEECH"}


func match_phrase(text: String) -> Dictionary:
	var low := text.to_lower().strip_edges()
	if low.is_empty():
		return {}
	for g in GRAMMAR:
		var keys: Array = g["keys"]
		var all_ok := true
		for k in keys:
			if low.find(str(k)) == -1:
				all_ok = false
				break
		if all_ok:
			return g
	return {}


func dispatch_phrase(text: String, registry: ActionRegistry) -> Dictionary:
	last_heard = text
	var g := match_phrase(text)
	if g.is_empty():
		last_matched = "NONE"
		last_result = "UNRECOGNIZED: %s" % text
		print("[VOICE] UNMATCHED heard=\"%s\"" % text)
		return {"ok": false, "reason": last_result}
	var aid := str(g["id"])
	last_matched = str(g["phrase"]).to_upper()
	if not registry:
		last_result = "NO REGISTRY"
		return {"ok": false, "reason": last_result}
	var res := registry.execute(aid)
	if bool(res.get("ok", false)):
		last_result = "OK: %s" % last_matched
		print("[VOICE] EXEC heard=\"%s\" action=%s" % [text, aid])
	else:
		last_result = "REFUSED: %s" % str(res.get("reason", "UNAVAILABLE"))
		print("[VOICE] REFUSED heard=\"%s\" action=%s reason=\"%s\"" % [text, aid, str(res.get("reason", ""))])
	return res
