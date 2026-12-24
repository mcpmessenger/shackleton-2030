extends Node3D
## One physical control. Local frame: +Z out of the panel, +Y up.
## Kinds: toggle, push, breaker, momentary, ptt, rotary, guard, arm.

signal activated(control: Node)

var id := ""
var kind := "push"
var on := false
var index := 0 # rotary detent
var mover: Node3D
var lamp: MeshInstance3D
var lamp_on: Material
var lamp_off: Material
var hit := AABB(Vector3(-0.022, -0.022, 0.0), Vector3(0.044, 0.044, 0.04))
var guard: Node = null # set on the "arm" switch

const ROTARY_DEG := [60.0, 0.0, -60.0]

func is_blocked() -> bool:
	return guard != null and not guard.on

## Returns false if the control could not move (switch still under its guard).
func press() -> bool:
	if is_blocked():
		return false
	match kind:
		"toggle", "push", "breaker", "guard", "arm":
			on = not on
		"ptt":
			if on:
				return false
			on = true
		"rotary":
			index = (index + 1) % ROTARY_DEG.size()
	refresh(true)
	activated.emit(self)
	return true

func release() -> void:
	if kind == "ptt" and on:
		on = false
		refresh(true)

func set_on(value: bool, animate: bool = true) -> void:
	on = value
	refresh(animate)

func refresh(animate: bool) -> void:
	if lamp:
		lamp.material_override = lamp_on if on else lamp_off
		# a lamp riding on a cap stays drawn; a fixed one is backed by static geometry
		lamp.visible = on or lamp.get_parent() != self
	if mover == null:
		return
	var prop := "position:z"
	var target := 0.0
	match kind:
		"toggle", "arm":
			prop = "rotation:x"
			target = deg_to_rad(-26.0 if on else 26.0)
		"guard":
			prop = "rotation:x"
			target = deg_to_rad(-115.0 if on else 0.0)
		"rotary":
			prop = "rotation:z"
			target = deg_to_rad(ROTARY_DEG[index])
		"breaker":
			target = 0.0 if on else 0.009
		"push":
			target = -0.004 if on else 0.0
		"ptt":
			target = -0.007 if on else 0.0
	if not animate or not is_inside_tree():
		mover.set_indexed(prop, target)
		return
	var tw := create_tween()
	if kind == "momentary" or kind == "push":
		tw.tween_property(mover, "position:z", -0.008, 0.05)
		tw.tween_property(mover, "position:z", target, 0.10)
	else:
		tw.tween_property(mover, prop, target, 0.18 if kind == "guard" else 0.08)

## Distance along a world-space ray to this control's hit box, or -1.
func ray_distance(from: Vector3, dir: Vector3) -> float:
	var inv := global_transform.affine_inverse()
	var box := hit
	if kind == "guard" and on: # flipped open: hit box sits above the switch
		box = AABB(Vector3(-0.028, 0.035, 0.0), Vector3(0.056, 0.055, 0.075))
	var local_from := inv * from
	var p: Variant = box.intersects_ray(local_from, inv.basis * dir)
	if p == null:
		return -1.0
	return global_transform.basis.get_scale().x * local_from.distance_to(p)
