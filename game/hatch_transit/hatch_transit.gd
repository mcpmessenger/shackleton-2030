extends Node3D
## Runs one passage through one hatch. Add as a child of a hatch assembly.
## Moves the player only through begin_carry / carry_to / end_carry and never
## touches a camera.

signal transit_started(from_id: String, to_id: String)
signal transit_completed(to_id: String)
signal cue(name: String)  # "door_servo", "cycle", "seal", "arrive"

enum State { IDLE, PROMPT, OPENING, HOLD, GLIDING, SEALING, ARRIVED, OPEN_IDLE, CLOSING }

@export var from_id := ""
@export var to_id := ""
@export var destination_text := ""
## Glide waypoints for the player origin, in this node's local space,
## entry side first. Needs at least two points.
@export var path_points: Array[Vector3] = []
@export var glide_speed := 0.8          ## m/s, peak speed of the eased glide
@export var hold_seconds := 0.0         ## amber cycle beat before the glide

@export_group("Two-way")
@export var bidirectional := true
@export var return_destination_text := ""

@export_group("Wiring")
@export var hatch_path: NodePath = NodePath("..")
@export var zone_center := Vector3(0, 0.8, 0)   ## trigger box, local space
@export var zone_size := Vector3(1.9, 1.9, 2.4)
@export var interact_action := "interact"
@export var cancel_actions: PackedStringArray = [
	"move_forward", "move_back", "move_left", "move_right"]

var state: State = State.IDLE

var _hatch: Node3D
var _player: Node3D
var _reversed := false
var _route: PackedVector3Array
var _length := 0.0
var _elapsed := 0.0
var _duration := 0.0
var _hold_left := 0.0
var _carrying := false


func _ready() -> void:
	_hatch = get_node_or_null(hatch_path) as Node3D
	if _hatch == null or not _hatch.has_method("set_light_state"):
		push_error("hatch_transit: hatch_path must point at a hatch assembly")
		set_physics_process(false)
		return
	if path_points.size() < 2:
		push_error("hatch_transit: path_points needs at least two points")
		set_physics_process(false)
		return
	if destination_text != "":
		_hatch.destination_text = destination_text
	if return_destination_text != "":
		_hatch.destination_text_back = return_destination_text
	_hatch.door_opened.connect(_on_door_opened)
	_hatch.door_closed.connect(_on_door_closed)


func _exit_tree() -> void:
	_release_player()


## True when pressing interact would start or resume a passage.
func can_activate() -> bool:
	if not (state in [State.PROMPT, State.ARRIVED, State.OPEN_IDLE]):
		return false
	if not _player_in_zone():
		return false
	return bidirectional or state == State.OPEN_IDLE or not _nearer_exit()


## Start (or resume after a cancel) the passage. VR games can call this
## directly from a controller button. Returns false if not possible.
func activate() -> bool:
	if not can_activate():
		return false
	# A resume keeps its direction; a fresh start faces away from the player.
	if state != State.OPEN_IDLE:
		_reversed = bidirectional and _nearer_exit()
	_hatch.set_spill_side(-1 if _reversed else 1)
	_hatch.set_lamp_state("amber")
	transit_started.emit(_source_id(), _target_id())
	if _hatch.get_open_amount() >= 1.0:
		_begin_hold()
	else:
		state = State.OPENING
		_hatch.set_light_state("opening")
		cue.emit("door_servo")
		_hatch.open_door()
	return true


## Abandon whatever is happening. Always leaves the player in free control.
func cancel() -> void:
	if state in [State.OPENING, State.HOLD, State.GLIDING]:
		_release_player()
		state = State.OPEN_IDLE
		_hatch.open_door()
		_hatch.set_light_state("clear")
		_hatch.set_lamp_state("amber")


func _unhandled_input(event: InputEvent) -> void:
	if interact_action != "" and InputMap.has_action(interact_action) \
			and event.is_action_pressed(interact_action) and activate():
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_carrying = false
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			if state != State.IDLE and state != State.CLOSING:
				_start_closing()
			return
	var inside := _player_in_zone()

	match state:
		State.IDLE:
			if inside:
				state = State.PROMPT
				_hatch.set_lamp_state("amber")
		State.PROMPT:
			if not inside:
				_go_idle()
		State.OPENING:
			if not inside:
				_start_closing()
		State.HOLD:
			if not inside:
				_start_closing()
			else:
				_hold_left -= delta
				if _hold_left <= 0.0:
					_begin_glide()
		State.GLIDING:
			_step_glide(delta)
		State.SEALING:
			# Interlock: never close on the player.
			if _hatch.is_in_doorway(_player.global_position):
				if _hatch.get_open_amount() < 1.0:
					_hatch.open_door()
			elif not _hatch.is_door_moving():
				if _hatch.get_open_amount() > 0.0:
					_close_with_sound()
		State.ARRIVED:
			if not inside:
				_go_idle()
		State.OPEN_IDLE:
			if not inside:
				_start_closing()
		State.CLOSING:
			if inside or _hatch.is_in_doorway(_player.global_position):
				state = State.OPEN_IDLE
				_hatch.set_light_state("opening")
				cue.emit("door_servo")
				_hatch.open_door()
				_hatch.set_lamp_state("amber")


func _go_idle() -> void:
	state = State.IDLE
	_hatch.set_light_state("standby")
	_hatch.set_lamp_state("off")


func _start_closing() -> void:
	state = State.CLOSING
	_hatch.set_light_state("standby")
	_hatch.set_lamp_state("off")
	if _hatch.get_open_amount() > 0.0 or _hatch.is_door_moving():
		_close_with_sound()
	else:
		state = State.IDLE


func _close_with_sound() -> void:
	cue.emit("door_servo")
	_hatch.close_door()


func _on_door_opened() -> void:
	match state:
		State.OPENING:
			_begin_hold()
		State.OPEN_IDLE:
			_hatch.set_light_state("clear")


func _on_door_closed() -> void:
	match state:
		State.SEALING:
			cue.emit("seal")
			# If they slipped back before the seal, they have not arrived.
			if is_instance_valid(_player) and _nearer_exit():
				state = State.ARRIVED
				_hatch.set_light_state("clear")
				_hatch.set_lamp_state("green")
				transit_completed.emit(_target_id())
				cue.emit("arrive")
			else:
				_go_idle()
		State.CLOSING:
			cue.emit("seal")
			state = State.IDLE


func _begin_hold() -> void:
	if hold_seconds > 0.0:
		state = State.HOLD
		_hold_left = hold_seconds
		_hatch.set_light_state("cycle")
		cue.emit("cycle")
	else:
		_begin_glide()


func _begin_glide() -> void:
	# Another hatch already has the player: leave the door open and wait.
	if _player.has_meta("hatch_carrier"):
		state = State.OPEN_IDLE
		return
	_route = _build_route(_player.global_position)
	_length = 0.0
	for i in range(1, _route.size()):
		_length += _route[i - 1].distance_to(_route[i])
	# Smoothstep peaks at 1.5x its average, so stretch time to cap the peak.
	_duration = 1.5 * _length / maxf(glide_speed, 0.05)
	_elapsed = 0.0
	state = State.GLIDING
	_hatch.set_light_state("clear")
	_player.set_meta("hatch_carrier", get_instance_id())
	_carrying = true
	_player.begin_carry()


func _step_glide(delta: float) -> void:
	if _movement_requested():
		cancel()
		return
	_elapsed += delta
	var x := 1.0 if _duration <= 0.0 else clampf(_elapsed / _duration, 0.0, 1.0)
	_player.carry_to(_point_at(smoothstep(0.0, 1.0, x) * _length))
	if x >= 1.0:
		_release_player()
		state = State.SEALING
		if not _hatch.is_in_doorway(_player.global_position):
			_close_with_sound()


func _release_player() -> void:
	if _carrying and is_instance_valid(_player):
		_player.remove_meta("hatch_carrier")
		_player.end_carry()
	_carrying = false


func _movement_requested() -> bool:
	for action in cancel_actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	# Optional hook for thumbsticks and other non-InputMap locomotion.
	if _player.has_method("get_move_input"):
		return _player.get_move_input().length() > 0.2
	return false


func _world_path() -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in path_points:
		out.append(to_global(p))
	if _reversed:
		out.reverse()
	return out


## From where the player stands into the path, without doubling back and
## without ever jumping.
func _build_route(start: Vector3) -> PackedVector3Array:
	var path := _world_path()
	var route := PackedVector3Array([start])
	var join := 0
	var best := 0.2  # how close counts as "already on the path"
	for i in range(path.size() - 1):
		var d := start.distance_to(
				Geometry3D.get_closest_point_to_segment(start, path[i], path[i + 1]))
		if d < best:
			best = d
			join = i + 1
	if start.distance_to(path[path.size() - 1]) < 0.75:
		join = path.size() - 1
	route.append_array(path.slice(join))
	return route


func _point_at(distance: float) -> Vector3:
	for i in range(1, _route.size()):
		var seg := _route[i - 1].distance_to(_route[i])
		if distance <= seg and seg > 0.0:
			return _route[i - 1].lerp(_route[i], distance / seg)
		distance -= seg
	return _route[_route.size() - 1]


## Is the player closer to the far end of the current direction of travel?
func _nearer_exit() -> bool:
	var path := _world_path()
	var p := _player.global_position
	if state in [State.PROMPT, State.ARRIVED]:
		# Fresh start: judge against the authored (forward) direction.
		if _reversed:
			path.reverse()
	return p.distance_squared_to(path[path.size() - 1]) < p.distance_squared_to(path[0])


func _player_in_zone() -> bool:
	if not is_instance_valid(_player):
		return false
	var box := AABB(zone_center - zone_size * 0.5, zone_size)
	return box.has_point(to_local(_player.global_position))


func _source_id() -> String:
	return to_id if _reversed else from_id


func _target_id() -> String:
	return from_id if _reversed else to_id
