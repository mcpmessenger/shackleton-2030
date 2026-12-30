extends Node3D
## Starship HLS exterior wrapper. All positions are in this node's local space.

const LEG_COUNT := 4
const MAX_EXTENSION := 2.5
## Height of the ball-joint centre above the pad contact face (matches the model).
const BALL_HEIGHT := 0.45

var _legs: Array = []


func _ready() -> void:
	_ensure_legs()


## Extends leg i's piston (metres, clamped 0..2.5). The foot moves down the strut axis.
func set_leg_extension(i: int, meters: float) -> void:
	if not _valid(i):
		return
	var leg: Dictionary = _legs[i]
	var offset: Vector3 = leg.axis * clampf(meters, 0.0, MAX_EXTENSION)
	leg.piston.position = leg.piston_rest + offset
	# Translation only, so the pad never tilts.
	leg.foot.position = leg.foot_rest + offset


## Pad contact-face centre at zero extension.
func get_foot_rest_position(i: int) -> Vector3:
	if not _valid(i):
		return Vector3.ZERO
	var leg: Dictionary = _legs[i]
	return _to_package(leg.root) * (leg.foot_rest as Vector3)


## Pad contact-face centre at the current extension.
func get_foot_position(i: int) -> Vector3:
	if not _valid(i):
		return Vector3.ZERO
	var leg: Dictionary = _legs[i]
	return _to_package(leg.root) * (leg.foot.position as Vector3)


## Sets all four extensions. Expects exactly 4 numbers.
func set_all_extensions(values: Array) -> void:
	if values.size() != LEG_COUNT:
		push_error("set_all_extensions: expected %d values, got %d" % [LEG_COUNT, values.size()])
		return
	for i in LEG_COUNT:
		set_leg_extension(i, float(values[i]))


func _valid(i: int) -> bool:
	_ensure_legs()
	if i < 0 or i >= _legs.size():
		push_error("HLS leg index out of range: %d" % i)
		return false
	return true


# Lazy so the API also works on an instance that is not in the tree yet.
func _ensure_legs() -> void:
	if not _legs.is_empty():
		return
	for i in LEG_COUNT:
		var root := find_child("Leg%d_Root" % i, true, false) as Node3D
		if root == null:
			push_error("HLS model is missing Leg%d_Root" % i)
			_legs.clear()
			return
		var piston := root.get_node("Leg%d_Piston" % i) as Node3D
		var foot := root.get_node("Leg%d_Foot" % i) as Node3D
		_legs.append({
			"root": root,
			"piston": piston,
			"foot": foot,
			"piston_rest": piston.position,
			"foot_rest": foot.position,
			# Hip pivot (root origin) to ball joint.
			"axis": (foot.position + Vector3.UP * BALL_HEIGHT).normalized(),
		})


# Transform from a descendant into this node's space (no scene tree needed).
func _to_package(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != self:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
