extends CharacterBody3D
## Capsule proxy. Implements the carry contract in the simplest possible way.

const SPEED := 1.6
const GRAVITY := 3.5
const MOUSE := 0.0025

var carried := false
@onready var camera: Camera3D = $Camera
@onready var shape: CollisionShape3D = $Shape


# --- carry contract --------------------------------------------------------
func begin_carry() -> void:
	carried = true
	velocity = Vector3.ZERO
	shape.disabled = true


func carry_to(pos: Vector3) -> void:
	global_position = pos


func end_carry() -> void:
	carried = false
	shape.disabled = false
# ---------------------------------------------------------------------------


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * MOUSE, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if carried:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := basis * Vector3(input.x, 0, input.y)
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
