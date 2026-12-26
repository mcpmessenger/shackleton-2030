# Contract 2 — If it's shown, it works (SharedInteract).
# Single interact/prompt registry and display use-anchor registry across all modes.
class_name SharedInteract
extends RefCounted

const MIN_RADIUS_M := 2.4

var _points: Array[Dictionary] = []
var _display_anchors: Dictionary = {}


func clear_points() -> void:
	_points.clear()


func register_point(id: String, label: String, pos: Vector3, radius: float, check_fn: Callable, action_fn: Callable) -> void:
	_points.append({
		"id": id,
		"label": label,
		"pos": pos,
		"radius": maxf(radius, MIN_RADIUS_M),
		"check": check_fn,
		"action": action_fn,
	})


func register_display_anchor(display_id: String, stand_pos: Vector3, look_target: Vector3, area_id: String) -> void:
	_display_anchors[display_id] = {
		"display_id": display_id,
		"stand_pos": stand_pos,
		"look_target": look_target,
		"area_id": area_id,
	}


func get_display_anchor(display_id: String) -> Dictionary:
	return _display_anchors.get(display_id, {})


func resolve_active(player_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 99999.0
	for p in _points:
		var chk: Callable = p["check"]
		if chk.is_valid() and not bool(chk.call()):
			continue
		var d := player_pos.distance_to(p["pos"] as Vector3)
		if d <= float(p["radius"]) and d < best_d:
			best_d = d
			best = {"id": p["id"], "label": p["label"], "dist": d, "action": p["action"]}
	return best


func trigger_active(player_pos: Vector3, via: String = "key") -> bool:
	var act := resolve_active(player_pos)
	if act.is_empty():
		return false
	if via == "chip":
		print("[TRANSIT] CHIP_CLICK action=%s" % str(act["id"]))
	var cb: Callable = act["action"]
	if cb.is_valid():
		cb.call()
		return true
	return false
