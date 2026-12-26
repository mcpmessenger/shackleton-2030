# Shackleton 2030 — Hatch Transit Player Proxy (Contract 3).
# Exposes the Node3D "player" group contract (feet-level origin) required by
# res://hatch_transit/hatch_transit.gd while delegating to SurfaceScene's
# SharedCarry / SharedLook rig without ever writing to the camera.
class_name HatchPlayerProxy
extends Node3D

var _scene: Node = null


func setup(scene: Node) -> void:
	_scene = scene


func _ready() -> void:
	add_to_group("player")


func begin_carry() -> void:
	if _scene and _scene.has_method("hatch_begin_carry"):
		_scene.call("hatch_begin_carry")


func carry_to(pos: Vector3) -> void:
	global_position = pos
	if _scene and _scene.has_method("hatch_carry_to"):
		_scene.call("hatch_carry_to", pos)


func end_carry() -> void:
	if _scene and _scene.has_method("hatch_end_carry"):
		_scene.call("hatch_end_carry")


func get_move_input() -> Vector2:
	if _scene and _scene.has_method("hatch_get_move_input"):
		return _scene.call("hatch_get_move_input") as Vector2
	return Vector2.ZERO
