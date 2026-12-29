# Contract 1 — Look belongs to the player (SharedLook).
# Single look resolver used by float cabin, descent, Deck 1, Deck 2, airlock, elevator, EVA walk, and rover.
class_name SharedLook
extends RefCounted

const LOOK_SENS := 0.0032
const DRAG_THRESHOLD_PX := 6.0
const XR_STICK_DEADZONE := 0.15
const XR_TURN_RATE := 1.5707963
const XR_PITCH_RATE := 1.1344640
const PITCH_MIN := -1.25
const PITCH_MAX := 1.25

var yaw: float = 0.0
var pitch: float = 0.0
var _mouse_dragging := false
var _lmb_down := false
var _lmb_dragged := false
var _lmb_press_pos := Vector2.ZERO
var _last_mouse_pos := Vector2.ZERO
var _lmb_travel_px: float = 0.0


func set_angles(new_yaw: float, new_pitch: float) -> void:
	yaw = wrapf(new_yaw, -PI, PI)
	pitch = clampf(new_pitch, PITCH_MIN, PITCH_MAX)


func is_lmb_drag() -> bool:
	return _lmb_dragged


func get_lmb_travel_px() -> float:
	return maxf(_lmb_travel_px, _last_mouse_pos.distance_to(_lmb_press_pos))


func is_dragging() -> bool:
	return _mouse_dragging or _lmb_dragged


func release_lock() -> void:
	_mouse_dragging = false
	_lmb_down = false
	_lmb_dragged = false
	_lmb_travel_px = 0.0


func handle_mouse_event(event: InputEvent, pointer_locked: bool = false) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_mouse_dragging = mb.pressed
			_last_mouse_pos = mb.position
			return true
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _lmb_down:
					_lmb_down = true
					_lmb_dragged = false
					_lmb_travel_px = 0.0
					_lmb_press_pos = mb.position
				_last_mouse_pos = mb.position
			else:
				_lmb_down = false
				_lmb_travel_px += mb.position.distance_to(_last_mouse_pos)
				_last_mouse_pos = mb.position
				if not _lmb_dragged and get_lmb_travel_px() > DRAG_THRESHOLD_PX:
					_lmb_dragged = true
			return false
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index != 0:
			return false
		if st.pressed:
			if not _lmb_down:
				_lmb_down = true
				_lmb_dragged = false
				_lmb_travel_px = 0.0
				_lmb_press_pos = st.position
			_last_mouse_pos = st.position
		else:
			_lmb_down = false
			_lmb_travel_px += st.position.distance_to(_last_mouse_pos)
			_last_mouse_pos = st.position
			if not _lmb_dragged and get_lmb_travel_px() > DRAG_THRESHOLD_PX:
				_lmb_dragged = true
		return false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if pointer_locked:
			yaw = wrapf(yaw - mm.relative.x * LOOK_SENS, -PI, PI)
			pitch = clampf(pitch - mm.relative.y * LOOK_SENS, PITCH_MIN, PITCH_MAX)
			return true
		elif _mouse_dragging:
			var d := mm.position - _last_mouse_pos
			_last_mouse_pos = mm.position
			yaw = wrapf(yaw - d.x * LOOK_SENS, -PI, PI)
			pitch = clampf(pitch - d.y * LOOK_SENS, PITCH_MIN, PITCH_MAX)
			return true
		elif _lmb_down or (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _lmb_down:
				_lmb_down = true
				_lmb_travel_px = 0.0
				_lmb_press_pos = mm.position - mm.relative
				_last_mouse_pos = mm.position - mm.relative
			var dl := mm.position - _last_mouse_pos
			if dl.length_squared() < 0.0001 and mm.relative.length_squared() > 0.0001:
				dl = mm.relative
			_lmb_travel_px += maxf(dl.length(), mm.relative.length())
			_last_mouse_pos = mm.position
			if not _lmb_dragged:
				if get_lmb_travel_px() <= DRAG_THRESHOLD_PX:
					return false
				_lmb_dragged = true
				return true
			yaw = wrapf(yaw - dl.x * LOOK_SENS, -PI, PI)
			pitch = clampf(pitch - dl.y * LOOK_SENS, PITCH_MIN, PITCH_MAX)
			return true
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index != 0:
			return false
		if not _lmb_down:
			_lmb_down = true
			_lmb_travel_px = 0.0
			_lmb_press_pos = sd.position - sd.relative
			_last_mouse_pos = sd.position - sd.relative
		var ds := sd.position - _last_mouse_pos
		if ds.length_squared() < 0.0001 and sd.relative.length_squared() > 0.0001:
			ds = sd.relative
		_lmb_travel_px += maxf(ds.length(), sd.relative.length())
		_last_mouse_pos = sd.position
		if not _lmb_dragged:
			if get_lmb_travel_px() <= DRAG_THRESHOLD_PX:
				return false
			_lmb_dragged = true
			return true
		yaw = wrapf(yaw - ds.x * LOOK_SENS, -PI, PI)
		pitch = clampf(pitch - ds.y * LOOK_SENS, PITCH_MIN, PITCH_MAX)
		return true
	return false


func tick_controllers(dt: float, xr_right: XRController3D) -> void:
	if xr_right != null:
		var r_stick := xr_right.get_vector2(&"primary")
		if absf(r_stick.x) > XR_STICK_DEADZONE:
			yaw = wrapf(yaw - r_stick.x * XR_TURN_RATE * dt, -PI, PI)
		if absf(r_stick.y) > XR_STICK_DEADZONE:
			pitch = clampf(pitch + r_stick.y * XR_PITCH_RATE * dt, PITCH_MIN, PITCH_MAX)

	for joy in Input.get_connected_joypads():
		var rx := Input.get_joy_axis(joy, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(joy, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.16:
			yaw = wrapf(yaw - rx * 1.4 * dt, -PI, PI)
		if absf(ry) > 0.16:
			pitch = clampf(pitch - ry * 1.1 * dt, PITCH_MIN, PITCH_MAX)


func get_basis(base_yaw: float = 0.0) -> Basis:
	return Basis(Vector3.UP, base_yaw + yaw) * Basis(Vector3.RIGHT, pitch)
