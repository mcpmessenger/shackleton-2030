# Contract 3 — The player is never locked out (SharedCarry).
# Single continuous in-world glide controller for display use-anchors and seatings.
class_name SharedCarry
extends RefCounted

var active := false
var anchor_id := ""
var target_pos := Vector3.ZERO
var speed_mps := 1.4
var look_target := Vector3.ZERO


func start_glide(target: Vector3, speed: float, p_anchor_id: String, p_look_target: Vector3 = Vector3.ZERO) -> void:
	active = true
	anchor_id = p_anchor_id
	target_pos = target
	speed_mps = maxf(speed, 0.5)
	look_target = p_look_target
	print("[CARRY] GLIDE_START anchor=%s" % anchor_id)


func cancel(reason: String = "move_input") -> void:
	if active:
		active = false
		print("[CARRY] GLIDE_CANCEL anchor=%s reason=%s" % [anchor_id, reason])
		anchor_id = ""


func tick(dt: float, current_pos: Vector3, move_input: Vector2) -> Dictionary:
	if not active:
		return {"active": false, "done": false, "pos": current_pos}
	if move_input.length() > 0.12:
		cancel("move_input")
		return {"active": false, "done": false, "pos": current_pos}
	var next_pos := current_pos.move_toward(target_pos, speed_mps * dt)
	if next_pos.distance_to(target_pos) <= 0.04:
		active = false
		var done_id := anchor_id
		anchor_id = ""
		print("[CARRY] GLIDE_DONE anchor=%s" % done_id)
		return {"active": false, "done": true, "anchor": done_id, "pos": target_pos}
	return {"active": true, "done": false, "pos": next_pos}
