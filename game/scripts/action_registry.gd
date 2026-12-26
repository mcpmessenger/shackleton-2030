# Shackleton 2030 — One Action Layer (ActionRegistry, 0.11.0).
# Every player action (hatches, airlock, elevator, rover, scanner, marker,
# extract, lights, menu, respawn, dev phase-step) is registered once here.
class_name ActionRegistry
extends RefCounted

var _actions: Dictionary = {}
var _order: Array[String] = []


func clear() -> void:
	_actions.clear()
	_order.clear()


func register_action(
	id: String,
	label: String,
	available_cb: Callable,
	refusal_cb: Callable,
	run_cb: Callable,
	dev_only: bool = false
) -> void:
	# S-02: Dev/phase-step actions are only registered in debug builds.
	if dev_only and not OS.is_debug_build():
		return
	if not _actions.has(id):
		_order.append(id)
	_actions[id] = {
		"id": id,
		"label": label,
		"available": available_cb,
		"refusal": refusal_cb,
		"run": run_cb,
		"dev_only": dev_only,
	}


func has_action(id: String) -> bool:
	return _actions.has(id)


func get_ids() -> Array[String]:
	return _order.duplicate()


func get_label(id: String) -> String:
	if not _actions.has(id):
		return id.to_upper()
	return str(_actions[id]["label"])


func is_available(id: String) -> bool:
	if not _actions.has(id):
		return false
	var cb: Callable = _actions[id]["available"]
	return bool(cb.call()) if cb.is_valid() else false


func get_refusal(id: String) -> String:
	if not _actions.has(id):
		return "UNAVAILABLE"
	var cb: Callable = _actions[id]["refusal"]
	return str(cb.call()) if cb.is_valid() else "UNAVAILABLE"


func execute(id: String) -> Dictionary:
	if not _actions.has(id):
		if id.begins_with("test_") and not OS.is_debug_build():
			print("[TEST] BLOCKED action=%s reason=release_build" % id)
			return {"ok": false, "reason": "DEV ONLY"}
		print("[ACTION] REFUSED id=%s reason=not_registered" % id)
		return {"ok": false, "reason": "UNAVAILABLE"}
	var entry: Dictionary = _actions[id]
	var avail_cb: Callable = entry["available"]
	if avail_cb.is_valid() and not bool(avail_cb.call()):
		var ref_cb: Callable = entry["refusal"]
		var msg := str(ref_cb.call()) if ref_cb.is_valid() else "UNAVAILABLE"
		print("[ACTION] REFUSED id=%s reason=\"%s\"" % [id, msg])
		return {"ok": false, "reason": msg}
	var run_cb: Callable = entry["run"]
	if run_cb.is_valid():
		run_cb.call()
	return {"ok": true, "reason": ""}
