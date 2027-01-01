class_name HopperDrone
extends Node3D
## MNH-1 lunar hopper drone ("MICRO-NOVA CLASS · AFTER IM'S GRACE").
## Node origin = vehicle CG, LEG_LENGTH above the footpads. See README.md.

signal prospect_ping(world_pos: Vector3, ice: float)
signal landed(hardness: float)
signal took_off()
signal propellant_low()
signal flameout()

const GRAVITY := 1.62
const MAIN_ACCEL := 4.4
const RCS_ACCEL := 0.5
const SPOOL_TIME := 0.25
const MAX_TILT := deg_to_rad(28.0)
const LEG_LENGTH := 0.44
const LEG_COMPRESSION := 0.06
const TANK := 100.0
const HOVER_BURN := 2.0
const REFILL_RATE := 20.0
const REFILL_RADIUS := 6.0
const LOW_LEVEL := 25.0
const SOFT_SPEED := 2.5
const CRASH_SPEED := 5.0
const CEILING := 60.0
const PING_HEIGHT := 3.0
const PING_INTERVAL := 1.5
const CRASH_TIP := deg_to_rad(25.0)
const FEET := [Vector3(-0.4, -LEG_LENGTH, -0.4), Vector3(0.4, -LEG_LENGTH, -0.4),
	Vector3(-0.4, -LEG_LENGTH, 0.4), Vector3(0.4, -LEG_LENGTH, 0.4)]

## Feel tuning (not part of the contract).
@export var tilt_rate_deg := 45.0
@export var max_rise_speed := 4.0
@export var max_sink_speed := 3.2
@export var max_horizontal_speed := 12.0
@export var yaw_speed_deg := 60.0

var _ice_sampler := Callable()
var _terrain_sampler := Callable()
var _refill_points: Array[Vector3] = []

var _move := Vector2.ZERO
var _vertical := 0.0
var _yaw_rate := 0.0

var _deployed := false
var _grounded := true
var _crashed := false
var _engine_on := false
var _flamed_out := false
var _low_sent := false
var _propellant := TANK
var _throttle := 0.0
var _velocity := Vector3.ZERO
var _tilt := Vector2.ZERO  # local (x, z) lean, radians
var _compression := 0.0
var _wobble := 0.0
var _crash_angle := 0.0
var _crash_axis := Vector3.RIGHT
var _ping_clock := 0.0
var _ping_age := 99.0

@onready var _tilt_node: Node3D = $Tilt
@onready var _model: Node3D = $Tilt/Model
@onready var _plume: Node3D = $Tilt/Plume
@onready var _light: OmniLight3D = $Tilt/EngineLight
@onready var _rcs: Node3D = $Tilt/RCS
@onready var _anchor: Node3D = $CameraAnchor
@onready var _dust: GPUParticles3D = $Dust
@onready var _ping_fx: Node3D = $PingFX
@onready var _ping_cone: MeshInstance3D = $PingFX/Cone
@onready var _ping_ring: MeshInstance3D = $PingFX/Ring

var _legs: Array[Node3D] = []
var _leg_rest: Array[Vector3] = []


func _ready() -> void:
	process_physics_priority = 10  # run after the node that calls set_input()
	for leg_name in ["LegFL", "LegFR", "LegRL", "LegRR"]:
		var leg := _model.find_child(leg_name, true, false) as Node3D
		if leg:
			_legs.append(leg)
			_leg_rest.append(leg.position)
	stow()


# ---------------------------------------------------------------- contract ---

func deploy(at: Vector3) -> void:
	_reset()
	_deployed = true
	visible = true
	rotation = Vector3(0.0, rotation.y, 0.0)
	global_position = Vector3(at.x, _ground_y(at) + LEG_LENGTH, at.z)
	_update_visuals(0.0)


func stow() -> void:
	_reset()
	_deployed = false
	visible = false


func set_ice_sampler(c: Callable) -> void:
	_ice_sampler = c


func set_terrain_sampler(c: Callable) -> void:
	_terrain_sampler = c


func set_refill_points(points: Array[Vector3]) -> void:
	_refill_points = points.duplicate()


func set_input(move: Vector2, vertical: float, yaw_rate: float) -> void:
	_move = move.limit_length(1.0)
	_vertical = clampf(vertical, -1.0, 1.0)
	_yaw_rate = clampf(yaw_rate, -1.0, 1.0)


func ignite() -> void:
	if _deployed and not _crashed and _propellant > 0.0:
		_engine_on = true


func cut_engine() -> void:
	_engine_on = false


func get_propellant() -> float:
	return _propellant


func is_airborne() -> bool:
	return _deployed and not _grounded


func is_crashed() -> bool:
	return _crashed


func get_camera_anchor() -> Node3D:
	return _anchor if _anchor else get_node("CameraAnchor")


# ------------------------------------------------- extras (safe to ignore) ---

func is_engine_on() -> bool:
	return _engine_on


func get_velocity() -> Vector3:
	return _velocity


func get_altitude() -> float:
	## Height of the footpads above the terrain.
	return global_position.y - LEG_LENGTH - _ground_y(global_position)


# -------------------------------------------------------------- simulation ---

func _reset() -> void:
	_move = Vector2.ZERO
	_vertical = 0.0
	_yaw_rate = 0.0
	_grounded = true
	_crashed = false
	_engine_on = false
	_flamed_out = false
	_low_sent = false
	_propellant = TANK
	_throttle = 0.0
	_velocity = Vector3.ZERO
	_tilt = Vector2.ZERO
	_compression = 0.0
	_wobble = 0.0
	_crash_angle = 0.0
	_ping_clock = 0.0
	_ping_age = 99.0
	if is_node_ready():
		_dust.emitting = false
		_ping_fx.visible = false
		for p: GPUParticles3D in _rcs.get_children():
			p.emitting = false
		_update_visuals(0.0)


func _ground_y(at: Vector3) -> float:
	return float(_terrain_sampler.call(at)) if _terrain_sampler.is_valid() else 0.0


func _physics_process(delta: float) -> void:
	if not _deployed:
		return
	if _crashed:
		global_position.y = _ground_y(global_position) + LEG_LENGTH
		_update_visuals(delta)
		return

	var ground := _ground_y(global_position)
	var altitude := global_position.y - LEG_LENGTH - ground
	_update_throttle(delta, altitude)
	_burn(delta)
	_update_tilt(delta)

	var yaw := Basis(Vector3.UP, global_rotation.y)
	var thrust := yaw * _up_local() * (_throttle * MAIN_ACCEL)

	if _grounded:
		_velocity = Vector3.ZERO
		if _engine_on and _vertical > 0.05 and thrust.y > GRAVITY:
			_grounded = false
			_compression = 0.0
			_wobble = 0.0
			took_off.emit()
			_burst_dust(ground, 0.4)
		else:
			global_position.y = ground + LEG_LENGTH
			_refill(delta)
	if not _grounded:
		_fly(delta, thrust, yaw, ground)

	_prospect(delta)
	_update_visuals(delta)


func _update_throttle(delta: float, altitude: float) -> void:
	var target := 0.0
	if _engine_on and not (_grounded and _vertical <= 0.05):
		# vertical input commands climb rate; 0 holds height. Horizontal speed
		# is never damped, so releasing the stick coasts in an arc.
		var vy := _vertical * (max_rise_speed if _vertical > 0.0 else max_sink_speed)
		vy = minf(vy, (CEILING - altitude) * 0.5)
		var accel := (vy - _velocity.y) * 4.0 + GRAVITY
		target = clampf(accel / (MAIN_ACCEL * _up_local().y), 0.0, 1.0)
		if altitude > CEILING:
			target *= clampf(1.0 - (altitude - CEILING) / 5.0, 0.0, 1.0)
	_throttle = move_toward(_throttle, target, delta / SPOOL_TIME)


func _burn(delta: float) -> void:
	if _throttle <= 0.0:
		return
	var before := _propellant
	# HOVER_BURN units/s at hover throttle, linear in throttle.
	_propellant = maxf(0.0, _propellant - HOVER_BURN * _throttle / (GRAVITY / MAIN_ACCEL) * delta)
	if not _low_sent and before > LOW_LEVEL and _propellant <= LOW_LEVEL:
		_low_sent = true
		propellant_low.emit()
	if _propellant <= 0.0:
		_engine_on = false
		_throttle = 0.0
		if not _grounded:
			_flamed_out = true
			flameout.emit()


func _update_tilt(delta: float) -> void:
	var want := Vector2.ZERO
	if _engine_on and not _grounded:
		want = _move * MAX_TILT
	_tilt = _tilt.move_toward(want, deg_to_rad(tilt_rate_deg) * delta)


func _up_local() -> Vector3:
	var angle := _tilt.length()
	if angle < 0.0001:
		return Vector3.UP
	var dir := _tilt / angle
	return Vector3(dir.x * sin(angle), cos(angle), dir.y * sin(angle))


func _fly(delta: float, thrust: Vector3, yaw: Basis, ground: float) -> void:
	rotate_y(deg_to_rad(yaw_speed_deg) * _yaw_rate * delta)
	var accel := thrust + Vector3.DOWN * GRAVITY
	if _propellant > 0.0:
		accel += yaw * Vector3(_move.x, 0.0, _move.y) * RCS_ACCEL
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	if flat.length() >= max_horizontal_speed:
		var along := accel.dot(flat.normalized())
		if along > 0.0:
			accel -= flat.normalized() * along
	_velocity += accel * delta
	global_position += _velocity * delta

	var new_ground := _ground_y(global_position)
	if global_position.y - LEG_LENGTH > new_ground:
		return
	global_position.y = new_ground + LEG_LENGTH
	# Closing speed against the surface, so flying into a slope counts.
	var closing := (new_ground - ground) / delta - _velocity.y
	if closing <= 0.3 and _vertical > 0.05 and thrust.y > GRAVITY:
		_velocity.y = maxf(_velocity.y, 0.0)  # skim, still flying
		return
	_touch_down(maxf(closing, 0.0), new_ground)


func _touch_down(speed: float, ground: float) -> void:
	var hardness := clampf((speed - SOFT_SPEED) / (CRASH_SPEED - SOFT_SPEED), 0.0, 1.0)
	var hard := speed > SOFT_SPEED
	if _flamed_out:
		hard = true
		hardness = maxf(hardness, 0.25)
	_grounded = true
	var drift := Vector3(_velocity.x, 0.0, _velocity.z)
	_velocity = Vector3.ZERO
	_compression = LEG_COMPRESSION
	_tilt = Vector2.ZERO
	if speed > CRASH_SPEED:
		_crashed = true
		_engine_on = false
		_throttle = 0.0
		hardness = 1.0
		# Tip toward the direction of travel (forward if falling straight).
		var local := global_basis.inverse() * drift
		local = local.normalized() if local.length() > 0.2 else Vector3.FORWARD
		_crash_axis = Vector3.UP.cross(local).normalized()
	elif hard:
		_wobble = 1.0
	_burst_dust(ground, 1.0 if hard else 0.5)
	landed.emit(hardness)


func _refill(delta: float) -> void:
	for p in _refill_points:
		if Vector2(p.x - global_position.x, p.z - global_position.z).length() <= REFILL_RADIUS:
			_propellant = minf(TANK, _propellant + REFILL_RATE * delta)
			if _propellant > 0.0:
				_flamed_out = false
			if _propellant > LOW_LEVEL + 1.0:
				_low_sent = false
			return


func _prospect(delta: float) -> void:
	if _crashed or (not _grounded and get_altitude() >= PING_HEIGHT):
		_ping_clock = 0.0
		return
	_ping_clock += delta
	if _ping_clock < PING_INTERVAL - 0.0001:
		return
	_ping_clock = 0.0
	var at := Vector3(global_position.x, _ground_y(global_position), global_position.z)
	var ice := 0.0
	if _ice_sampler.is_valid():
		ice = clampf(float(_ice_sampler.call(at)), 0.0, 1.0)
	_ping_age = 0.0
	_ping_fx.global_position = at
	prospect_ping.emit(at, ice)


# ----------------------------------------------------------------------- FX ---

func _burst_dust(ground: float, strength: float) -> void:
	_dust.global_position = Vector3(global_position.x, ground + 0.03, global_position.z)
	_dust.amount_ratio = strength
	var mat := _dust.process_material as ParticleProcessMaterial
	mat.initial_velocity_min = 0.6 + strength
	mat.initial_velocity_max = 1.4 + 2.2 * strength
	_dust.restart()


func _update_visuals(delta: float) -> void:
	var lean := Basis(Quaternion(Vector3.UP, _up_local()))
	var offset := Vector3.ZERO
	if _wobble > 0.0:
		_wobble = maxf(0.0, _wobble - delta)
		var t := (1.0 - _wobble) * TAU * 3.0
		lean = Basis.from_euler(Vector3(sin(t), 0.0, cos(t * 1.3)) * deg_to_rad(5.0) * _wobble) * lean
	if _crashed:
		_crash_angle = move_toward(_crash_angle, CRASH_TIP, delta * deg_to_rad(90.0))
		lean = Basis(_crash_axis, _crash_angle)
	if _wobble > 0.0 or _crashed:
		# Lift so the lowest footpad stays on the ground.
		var lowest := 0.0
		for foot: Vector3 in FEET:
			lowest = minf(lowest, (lean * foot).y)
		offset.y = -LEG_LENGTH - lowest
	_tilt_node.transform = Transform3D(lean, offset)

	# Body sinks while the legs move up by the same amount: feet stay planted.
	_model.position.y = -_compression
	for i in _legs.size():
		_legs[i].position = _leg_rest[i] + Vector3.UP * _compression

	var burning := _throttle > 0.01
	_plume.visible = burning
	var flicker := randf_range(0.9, 1.1)
	_plume.scale = Vector3(0.6 + 0.4 * _throttle, maxf(_throttle * flicker, 0.01), 0.6 + 0.4 * _throttle)
	_light.visible = burning
	_light.light_energy = 2.5 * _throttle * flicker

	# Nozzles fire opposite to the push they give.
	var live := is_airborne() and _propellant > 0.0
	(_rcs.get_node("Right") as GPUParticles3D).emitting = live and (_move.x < -0.1 or _yaw_rate > 0.1)
	(_rcs.get_node("Left") as GPUParticles3D).emitting = live and (_move.x > 0.1 or _yaw_rate < -0.1)
	(_rcs.get_node("Back") as GPUParticles3D).emitting = live and _move.y < -0.1
	(_rcs.get_node("Front") as GPUParticles3D).emitting = live and _move.y > 0.1

	_ping_age += delta
	_ping_fx.visible = _ping_age < 0.8 and _deployed
	if _ping_fx.visible:
		var k := _ping_age / 0.8
		var h := maxf(global_position.y - 0.2 - _ping_fx.global_position.y, 0.1)
		_ping_cone.global_position = Vector3(global_position.x, _ping_fx.global_position.y + h * 0.5, global_position.z)
		_ping_cone.scale = Vector3(1.0, h, 1.0)
		_ping_cone.transparency = k
		_ping_ring.scale = Vector3.ONE * lerpf(0.2, 2.2, k)
		_ping_ring.transparency = k
