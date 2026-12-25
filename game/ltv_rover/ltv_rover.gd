class_name LTVRover
extends Node3D
## Unpressurized lunar rover. Visual only: the game moves this node;
## this script animates the wheels, headlights and console display.

const WHEEL_RADIUS: float = 0.4
const MAX_STEER_RAD: float = 0.3839724 # 22 degrees
const STEER_RATE_RAD_S: float = 1.5
const SCREEN_IDLE_COLOR: Color = Color(0.03, 0.07, 0.09)

var throttle_input: float = 0.0
var steer_input: float = 0.0
var speed_mps: float = 0.0

## Material of ConsoleDisplay (unique per rover instance).
var display_material: StandardMaterial3D:
	get:
		var screen := get_node(^"ConsoleDisplay") as MeshInstance3D
		return screen.get_surface_override_material(0) as StandardMaterial3D


## throttle and steer are -1..1; positive steer turns right. Throttle is stored only.
func set_drive(throttle: float, steer: float) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steer_input = clampf(steer, -1.0, 1.0)


## Signed speed: positive is forward (-Z).
func set_speed_mps(v: float) -> void:
	speed_mps = v


func set_headlights(on: bool) -> void:
	(get_node(^"HeadlightL") as SpotLight3D).visible = on
	(get_node(^"HeadlightR") as SpotLight3D).visible = on
	var lenses := get_node(^"HeadlightLenses") as MeshInstance3D
	(lenses.get_surface_override_material(0) as StandardMaterial3D).emission_enabled = on


func set_display_texture(tex: Texture2D) -> void:
	var mat: StandardMaterial3D = display_material
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE if tex != null else SCREEN_IDLE_COLOR


func _process(delta: float) -> void:
	# Forward motion is a negative rotation about +X.
	var spin: float = -speed_mps / WHEEL_RADIUS * delta
	for wheel_name: String in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		var tire := get_node(wheel_name + "/Tire") as Node3D
		tire.rotation.x = wrapf(tire.rotation.x + spin, -PI, PI)
	var yaw: float = -steer_input * MAX_STEER_RAD
	for wheel_name: String in ["WheelFL", "WheelFR"]:
		var pivot := get_node(NodePath(wheel_name)) as Node3D
		pivot.rotation.y = move_toward(pivot.rotation.y, yaw, STEER_RATE_RAD_S * delta)
