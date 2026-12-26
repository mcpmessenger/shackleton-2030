@tool
extends Node3D
## Visual/physical half of a hatch: door, light strip, lamp, labels, spill light.
## Baked into hatch_wall.tscn / hatch_floor.tscn by tools/build_hatch.gd.

signal door_opened
signal door_closed

enum Variant_ { WALL, FLOOR }

const TRAVEL_TIME := 1.2          ## seconds for full door travel
const SETTLE_START := 0.85        ## fraction of travel time where the stop is hit
const SETTLE_DEPTH := 0.015       ## rebound, as a fraction of travel
const UNSEAT_DEPTH := 0.04        ## floor hatch drops this far before sliding
const PLAYER_RADIUS := 0.25
const SPOT_ENERGY := 3.0

const COLORS := {
	"standby": Color(1.0, 0.52, 0.06),
	"opening": Color(0.92, 0.96, 1.0),
	"clear": Color(0.15, 1.0, 0.35),
	"cycle": Color(1.0, 0.52, 0.06),
}
const ALIASES := {"amber": "standby", "white": "opening", "green": "clear"}

@export var variant: Variant_ = Variant_.WALL
## Shown on the side the forward passage starts from (wall: +Z, floor: top).
@export var destination_text := "DESTINATION":
	set(v):
		destination_text = v
		_refresh_labels()
## Shown on the other side (wall: -Z, floor: underside).
@export var destination_text_back := "RETURN":
	set(v):
		destination_text_back = v
		_refresh_labels()

var light_state := "standby"
var lamp_state := "off"

var _open := 0.0
var _from := 0.0
var _to := 0.0
var _t := 0.0
var _duration := 0.0
var _moving := false
var _pulse := 0.0
var _strip_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _door: Node3D
var _door_shape: CollisionShape3D
var _spot: SpotLight3D


func _ready() -> void:
	_refresh_labels()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_door = $Door
	_door_shape = $Door/Body/Shape
	_spot = $Spill
	# Own copies, so one hatch changing colour never recolours the others.
	var strip := $LightStrip as MeshInstance3D
	_strip_mat = strip.mesh.surface_get_material(0).duplicate()
	strip.material_override = _strip_mat
	var lamp := $Lamp as MeshInstance3D
	_lamp_mat = lamp.mesh.surface_get_material(0).duplicate()
	lamp.material_override = _lamp_mat
	_spot.visible = false
	set_spill_side(1)
	set_light_state("standby")
	set_lamp_state("off")


## The single entry point for the frame strip: "standby" (amber), "opening"
## (white), "clear" (green), "cycle" (pulsing amber). "amber", "white" and
## "green" are accepted as aliases.
func set_light_state(state: String) -> void:
	var s: String = ALIASES.get(state, state)
	if not COLORS.has(s):
		push_warning("hatch: unknown light state '%s'" % state)
		return
	light_state = s
	_pulse = 0.0
	_apply_strip(1.0)


## Status lamp: "off", "amber" or "green".
func set_lamp_state(state: String) -> void:
	lamp_state = state
	if _lamp_mat == null:
		return
	var c := Color(0.12, 0.08, 0.03)
	var e := 0.0
	if state == "amber":
		c = COLORS["standby"]
		e = 2.2
	elif state == "green":
		c = COLORS["clear"]
		e = 2.2
	_lamp_mat.albedo_color = c
	_lamp_mat.emission = c
	_lamp_mat.emission_energy_multiplier = e


## Aim the spill light through the opening toward the side the player is on.
## side = 1: toward +Z (wall) / upward (floor). side = -1: the other way.
func set_spill_side(side: int) -> void:
	if _spot == null:
		return
	if variant == Variant_.WALL:
		_spot.position = Vector3(0, 1.55, -0.2 * side)
		_spot.basis = Basis.looking_at(Vector3(0, -0.6, side).normalized())
	else:
		_spot.position = Vector3(-0.3, -0.3 if side > 0 else 0.3, 0)
		_spot.basis = Basis.looking_at(Vector3(0.25, side, 0).normalized(), Vector3.BACK)


func open_door() -> void:
	_start_move(1.0)


func close_door() -> void:
	_start_move(0.0)


func get_open_amount() -> float:
	return _open


func is_door_moving() -> bool:
	return _moving


## True if a player whose origin (feet) is at world_pos is in the door's way.
func is_in_doorway(world_pos: Vector3) -> bool:
	var p := to_local(world_pos)
	if variant == Variant_.WALL:
		return absf(p.x) < 0.475 + PLAYER_RADIUS and absf(p.z) < 0.12 + PLAYER_RADIUS \
				and p.y > -1.0 and p.y < 1.6
	return absf(p.x) < 0.425 + PLAYER_RADIUS and absf(p.z) < 0.425 + PLAYER_RADIUS \
			and p.y > -1.85 and p.y < -0.02


func _start_move(target: float) -> void:
	if _moving and is_equal_approx(_to, target):
		return
	_from = _open
	_to = target
	_t = 0.0
	_duration = maxf(TRAVEL_TIME * absf(_to - _from), 0.3)
	_moving = true
	if target > 0.0:
		_door_shape.disabled = true


static func _travel_curve(x: float) -> float:
	if x < SETTLE_START:
		return smoothstep(0.0, 1.0, x / SETTLE_START)
	return 1.0 - SETTLE_DEPTH * sin(PI * (x - SETTLE_START) / (1.0 - SETTLE_START))


func _physics_process(delta: float) -> void:
	if light_state == "cycle":
		_pulse += delta
		_apply_strip(0.25 + 0.75 * (0.5 + 0.5 * cos(_pulse * TAU)))
	if not _moving:
		return
	_t += delta
	var x := clampf(_t / _duration, 0.0, 1.0)
	_open = lerpf(_from, _to, _travel_curve(x))
	_place_door()
	if x >= 1.0:
		_open = _to
		_moving = false
		_place_door()
		if _to >= 1.0:
			door_opened.emit()
		else:
			_door_shape.disabled = false
			door_closed.emit()


func _place_door() -> void:
	if variant == Variant_.WALL:
		_door.position = Vector3(0.975 * _open, 0, 0)
	else:
		var drop := UNSEAT_DEPTH * smoothstep(0.0, 0.18, _open)
		var slide := 0.885 * clampf((_open - 0.12) / 0.88, 0.0, 1.0)
		_door.position = Vector3(slide, -drop, 0)
	_spot.visible = _open > 0.01
	_spot.light_energy = SPOT_ENERGY * clampf(_open, 0.0, 1.0)


func _apply_strip(level: float) -> void:
	if _strip_mat == null:
		return
	var c: Color = COLORS[light_state]
	_strip_mat.albedo_color = c * level
	_strip_mat.emission = c
	_strip_mat.emission_energy_multiplier = 1.8 * level


func _refresh_labels() -> void:
	var front := get_node_or_null("LabelFront") as Label3D
	var back := get_node_or_null("LabelBack") as Label3D
	if front:
		front.text = destination_text
	if back:
		back.text = destination_text_back
