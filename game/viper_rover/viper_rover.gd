class_name ViperRover
extends Node3D
## NASA VIPER ice-prospecting rover, built entirely from code.
## Origin: ground centre under the chassis. Forward: -Z. Units: metres.
## Visual only: no physics, no input, no autonomous behaviour.

const WHEEL_RADIUS := 0.25
const WHEEL_WIDTH := 0.26
const WHEEL_X := 0.72
const WHEEL_Z := 0.60
const DRILL_Z := 0.40
const DRILL_LENGTH := 1.0
const DRILL_STOWED_Y := 0.30    ## tip height when raised
const DRILL_DEPLOYED_Y := 0.0   ## tip height when lowered
const DRILL_TRAVEL_TIME := 1.0  ## seconds
const DRILL_SPIN_RATE := 12.0   ## rad/s

var _headlights_on := true
var _drill_active := false
var _drill_t := 0.0             ## 0 = raised, 1 = lowered
var _mast_pan_deg := 0.0
var _wheel_speed := 0.0         ## m/s, + = forward (-Z)

var _mats := {}
var _rig: Node3D
var _mast_head: Node3D
var _drill: Node3D
var _lenses: MeshInstance3D
var _wheels: Array[Node3D] = []
var _lamps: Array[SpotLight3D] = []


func _ready() -> void:
	_ensure_built()


func _process(delta: float) -> void:
	if not is_zero_approx(_wheel_speed):
		var step := -_wheel_speed / WHEEL_RADIUS * delta
		for w in _wheels:
			w.rotation.x = fposmod(w.rotation.x + step, TAU)
	var target := 1.0 if _drill_active else 0.0
	if _drill_t != target:
		_drill_t = move_toward(_drill_t, target, delta / DRILL_TRAVEL_TIME)
		_apply_drill_height()
	if _drill_active:
		_drill.rotation.y = fposmod(_drill.rotation.y + DRILL_SPIN_RATE * delta, TAU)


# --- Public interface -------------------------------------------------------

func set_headlights(on: bool) -> void:
	_headlights_on = on
	_ensure_built()
	_apply_headlights()


func set_drill_active(on: bool) -> void:
	_drill_active = on
	_ensure_built()


func set_mast_pan(degrees: float) -> void:
	_mast_pan_deg = degrees
	_ensure_built()
	_mast_head.rotation_degrees.y = degrees


func set_wheel_spin(speed: float) -> void:
	_wheel_speed = speed
	_ensure_built()


# --- State ------------------------------------------------------------------

func _apply_headlights() -> void:
	for l in _lamps:
		l.visible = _headlights_on
	_lenses.material_override = _mats["lamp_on" if _headlights_on else "lamp_off"]


func _apply_drill_height() -> void:
	_drill.position.y = lerpf(DRILL_STOWED_Y, DRILL_DEPLOYED_Y, smoothstep(0.0, 1.0, _drill_t))


# --- Construction -----------------------------------------------------------

func _ensure_built() -> void:
	if is_instance_valid(_rig):
		return
	# A duplicate() of a built rover carries a copied Rig; replace it.
	var old := get_node_or_null(^"Rig")
	if old:
		remove_child(old)
		old.queue_free()
	_wheels.clear()
	_lamps.clear()
	_make_materials()
	_rig = _node(self, "Rig", Vector3.ZERO)
	_build_chassis()
	_build_solar_panels()
	_build_top_equipment()
	_build_drill()
	_build_mast()
	_build_wheel_module("FL", -1.0, -1.0)
	_build_wheel_module("FR", 1.0, -1.0)
	_build_wheel_module("RL", -1.0, 1.0)
	_build_wheel_module("RR", 1.0, 1.0)
	_mast_head.rotation_degrees.y = _mast_pan_deg
	_apply_drill_height()
	_apply_headlights()


func _make_materials() -> void:
	var colors := {
		"white": Color(0.82, 0.83, 0.85),
		"grey": Color(0.46, 0.48, 0.52),
		"dark": Color(0.10, 0.11, 0.12),
		"gold": Color(0.83, 0.62, 0.18),
		"solar": Color(0.07, 0.11, 0.42),
		"silver": Color(0.66, 0.69, 0.74),
		"lamp_off": Color(0.25, 0.27, 0.30),
		"lamp_on": Color(0.95, 0.97, 1.0),
	}
	for key: String in colors:
		var m := StandardMaterial3D.new()
		m.resource_name = key
		m.albedo_color = colors[key]
		m.roughness = 0.85
		m.metallic = 0.0
		if key == "gold":
			m.roughness = 0.45
			m.metallic = 0.35
		if key == "silver":
			m.roughness = 0.45
			m.metallic = 0.45
		if key == "lamp_on":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m


func _build_chassis() -> void:
	var g := {}
	_box(g, "grey", Vector3(0, 0.97, 0), Vector3(1.50, 0.90, 1.42))  # core
	_box(g, "silver", Vector3(0, 0.44, 0.02), Vector3(0.62, 0.17, 1.10))  # belly
	_box(g, "silver", Vector3(0, 0.43, -0.58), Vector3(0.36, 0.19, 0.14))
	for x in [-0.26, 0.26]:  # belly hazard lamps
		_box(g, "white", Vector3(x, 0.47, -0.66), Vector3(0.09, 0.05, 0.04))
	_foil_front(g)
	# Frame around the front insulation and the top edges.
	for y in [0.52, 1.43]:
		_box(g, "white", Vector3(0, y, -0.73), Vector3(1.56, 0.035, 0.04))
		_box(g, "white", Vector3(0, y, 0.73), Vector3(1.56, 0.035, 0.04))
	for x in [-0.765, 0.765]:
		_box(g, "white", Vector3(x, 0.97, -0.73), Vector3(0.035, 0.92, 0.04))
		_box(g, "white", Vector3(x, 0.97, 0.73), Vector3(0.035, 0.92, 0.04))
	_box(g, "silver", Vector3(0, 1.43, 0), Vector3(1.48, 0.03, 1.42))  # top deck
	# Slanted foil-wrapped box hanging over the front edge.
	var tilt := Basis(Vector3.BACK, deg_to_rad(-42.0))
	_foil_prism(g, "silver", [Vector2(-0.21, -0.075), Vector2(0.21, -0.075), Vector2(0.21, 0.075), Vector2(-0.21, 0.075)],
			Vector3(-0.15, 1.32, -0.81), 0.13, 0.014, 31, tilt)
	_mesh(_rig, "Chassis", g)


## Crinkled silver insulation on the front face (deterministic).
func _foil_front(g: Dictionary) -> void:
	const NX := 9
	const NY := 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 1914
	var pts: Array[Vector3] = []
	for j in NY + 1:
		for i in NX + 1:
			var edge := i == 0 or i == NX or j == 0 or j == NY
			var p := Vector3(lerpf(-0.75, 0.75, float(i) / NX), lerpf(0.52, 1.43, float(j) / NY), -0.722)
			if not edge:
				p += Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.045, 0.045), -rng.randf_range(0.0, 0.022))
			pts.append(p)
	for j in NY:
		for i in NX:
			var a := pts[j * (NX + 1) + i]
			var b := pts[j * (NX + 1) + i + 1]
			var c := pts[(j + 1) * (NX + 1) + i + 1]
			var d := pts[(j + 1) * (NX + 1) + i]
			# Seen from -Z, +X is to the left. Alternate diagonals.
			if (i + j) % 2 == 0:
				_tri(g, "silver", b, a, d)
				_tri(g, "silver", b, d, c)
			else:
				_tri(g, "silver", b, a, c)
				_tri(g, "silver", a, d, c)


## Three vertical arrays: left, right and rear.
func _build_solar_panels() -> void:
	var g := {}
	for x in [-0.785, 0.785]:
		_box(g, "solar", Vector3(x, 0.965, 0), Vector3(0.03, 0.95, 1.44), Basis.IDENTITY)
		for y in [0.485, 1.445]:
			_box(g, "silver", Vector3(x, y, 0), Vector3(0.036, 0.018, 1.45))
		for z in [-0.722, 0.722]:
			_box(g, "silver", Vector3(x, 0.965, z), Vector3(0.036, 0.97, 0.018))
	_box(g, "solar", Vector3(0, 0.965, 0.755), Vector3(1.50, 0.95, 0.03))
	for y in [0.485, 1.445]:
		_box(g, "silver", Vector3(0, y, 0.755), Vector3(1.52, 0.018, 0.036))
	# Two round ports high on the +X array.
	var side := Basis(Vector3.BACK, -PI / 2.0)
	for z in [-0.20, 0.08]:
		_cyl(g, "grey", Vector3(0.805, 1.27, z), 0.055, 0.055, 0.012, 10, side)
	_mesh(_rig, "SolarPanels", g)


## Deck instruments: radiators, foil-wrapped dome with checker target, tray.
func _build_top_equipment() -> void:
	var g := {}
	for x in [-0.37, 0.37]:  # four radiators
		for z in [-0.34, 0.34]:
			_box(g, "white", Vector3(x, 1.453, z), Vector3(0.66, 0.016, 0.62), Basis.IDENTITY, false)
	var dome: Array[Vector2] = [Vector2(-0.23, 0), Vector2(0.27, 0), Vector2(0.23, 0.17), Vector2(0.18, 0.33),
		Vector2(0.11, 0.42), Vector2(0.01, 0.46), Vector2(-0.10, 0.43), Vector2(-0.18, 0.34), Vector2(-0.22, 0.20)]
	var o := Vector3(0.42, 1.46, -0.18)
	_foil_prism(g, "silver", dome, o, 0.28, 0.02, 7)
	# Checkerboard target, low on the inboard half of the dome face.
	var t := o + Vector3(-0.055, 0.17, -0.168)
	_box(g, "white", t, Vector3(0.22, 0.28, 0.012))
	const CELL := 0.022
	for ix in 7:
		for iy in 10:
			if (ix + iy) % 2 == 0:
				var c := t + Vector3((ix - 3) * CELL, (iy - 4.5) * CELL, -0.008)
				var h := CELL * 0.5
				_quad(g, "dark", c + Vector3(h, -h, 0), c + Vector3(-h, -h, 0), c + Vector3(-h, h, 0), c + Vector3(h, h, 0))
	# Low open tray behind the mast foot.
	for z in [-0.50, -0.30]:
		_box(g, "white", Vector3(0.12, 1.485, z), Vector3(0.20, 0.05, 0.02))
	for x in [0.02, 0.22]:
		_box(g, "white", Vector3(x, 1.485, -0.40), Vector3(0.02, 0.05, 0.20))
	_mesh(_rig, "TopEquipment", g)


func _build_drill() -> void:
	# Static guide cheeks under the belly, open front and back.
	var g := {}
	for x in [-0.12, 0.12]:
		_box(g, "white", Vector3(x, 0.355, DRILL_Z), Vector3(0.05, 0.17, 0.18))
		_box(g, "gold", Vector3(x, 0.265, DRILL_Z), Vector3(0.055, 0.02, 0.19))
	_mesh(_rig, "DrillHousing", g)

	# Moving drill string; node origin is at the bit tip.
	_drill = _node(_rig, "DrillString", Vector3(0, DRILL_STOWED_Y, DRILL_Z))
	var d := {}
	_cyl(d, "dark", Vector3(0, 0.04, 0), 0.0, 0.045, 0.08, 8)  # bit
	_cyl(d, "grey", Vector3(0, 0.51, 0), 0.022, 0.022, 0.86, 8)  # rod
	_cyl(d, "dark", Vector3(0, DRILL_LENGTH - 0.03, 0), 0.05, 0.05, 0.06, 8)  # chuck
	_helix(d, "white", 0.07, 0.60, 0.022, 0.055, 6.0, 72)
	_mesh(_drill, "DrillMesh", d)


func _build_mast() -> void:
	var g := {}
	const MZ := -0.56
	_box(g, "silver", Vector3(0, 1.47, MZ), Vector3(0.18, 0.05, 0.18))
	# Foil-wrapped post, swelling into the gimbal joint at the top.
	_tube(g, "silver", [Vector3(0.0, 1.44, MZ), Vector3(0.012, 1.58, MZ), Vector3(-0.004, 1.70, MZ),
		Vector3(0.0, 1.77, MZ), Vector3(0.0, 1.83, MZ)], [0.075, 0.062, 0.058, 0.095, 0.07], 8, 0.012, 11)
	# Dark diagonal strut from the deck beside the dome.
	_rod(g, "dark", Vector3(0.24, 1.45, MZ - 0.06), Vector3(0.04, 1.76, MZ), 0.012, 5)
	_mesh(_rig, "MastPost", g)

	_mast_head = _node(_rig, "MastHead", Vector3(0, 1.83, MZ))
	var h := {}
	var face_front := Basis(Vector3.RIGHT, -PI / 2.0)
	# Camera and light gimbal: a wrapped crossbar.
	_tube(h, "silver", [Vector3(-0.32, 0.12, 0), Vector3(-0.19, 0.135, 0), Vector3(-0.07, 0.11, 0),
		Vector3(0.07, 0.115, 0), Vector3(0.19, 0.14, 0), Vector3(0.32, 0.12, 0)],
		[0.04, 0.05, 0.062, 0.062, 0.05, 0.04], 8, 0.01, 23)
	_cyl(h, "silver", Vector3(0, 0.05, 0), 0.065, 0.06, 0.10, 8)
	for x in [-0.22, 0.22]:  # navigation cameras in white clamp rings
		_cyl(h, "dark", Vector3(x, 0.12, -0.055), 0.058, 0.058, 0.07, 10, face_front)
		_ring(h, "white", Vector3(x, 0.12, -0.10), 0.082, 0.056, 0.035, 10)
		for y in [0.036, 0.204]:
			_box(h, "white", Vector3(x, y, -0.10), Vector3(0.055, 0.025, 0.035))
	for x in [-0.39, 0.39]:  # square LED lamps with dark frames
		_box(h, "dark", Vector3(x, 0.12, -0.025), Vector3(0.15, 0.14, 0.09))
		for d in [-0.019, 0.019]:
			_box(h, "grey", Vector3(x + d, 0.12, -0.085), Vector3(0.004, 0.11, 0.004))
			_box(h, "grey", Vector3(x, 0.12 + d, -0.085), Vector3(0.12, 0.004, 0.004))
	# High-gain antenna: faceted wrapped housing on its own short neck.
	_cyl(h, "silver", Vector3(-0.04, 0.215, 0.01), 0.06, 0.055, 0.09, 8)
	var head: Array[Vector2] = [Vector2(-0.21, 0.26), Vector2(-0.10, 0.235), Vector2(0.12, 0.26),
		Vector2(0.13, 0.42), Vector2(0.07, 0.54), Vector2(0.0, 0.575), Vector2(-0.07, 0.55), Vector2(-0.21, 0.37)]
	_foil_prism(h, "silver", head, Vector3(-0.04, 0, 0), 0.20, 0.012, 5)
	# Dark gimbal wrapping and the gold unit beside it.
	var wedge: Array[Vector2] = [Vector2(-0.07, -0.06), Vector2(0.06, -0.12), Vector2(0.07, 0.09),
		Vector2(-0.02, 0.10), Vector2(-0.13, 0.07)]
	_foil_prism(h, "grey", wedge, Vector3(0.145, 0.41, 0.05), 0.16, 0.022, 13)
	_box(h, "gold", Vector3(0.14, 0.49, 0.02), Vector3(0.12, 0.13, 0.09), Basis(Vector3.UP, 0.35))
	_box(h, "gold", Vector3(0.17, 0.33, 0.06), Vector3(0.05, 0.10, 0.07))
	_cyl(h, "grey", Vector3(0.0, 0.595, 0.02), 0.014, 0.014, 0.15, 6)  # low-gain antenna
	_cyl(h, "white", Vector3(0.0, 0.66, 0.02), 0.011, 0.011, 0.02, 6)
	_mesh(_mast_head, "MastHeadMesh", h)

	var lens := {}
	for x in [-0.39, 0.39]:
		_box(lens, "lamp_on", Vector3(x, 0.12, -0.076), Vector3(0.12, 0.11, 0.012))
	_lenses = _mesh(_mast_head, "HeadlightLenses", lens)

	for i in 2:
		var lamp := SpotLight3D.new()
		lamp.name = "HeadlightL" if i == 0 else "HeadlightR"
		lamp.position = Vector3(-0.39 if i == 0 else 0.39, 0.12, -0.10)
		lamp.rotation_degrees = Vector3(-20.0, 7.0 if i == 0 else -7.0, 0.0)
		lamp.light_color = Color(0.82, 0.89, 1.0)
		lamp.light_energy = 5.0
		lamp.spot_range = 16.0
		lamp.spot_angle = 36.0
		lamp.shadow_enabled = false
		_mast_head.add_child(lamp)
		_lamps.append(lamp)


func _build_wheel_module(tag: String, sx: float, sz: float) -> void:
	var knuckle := _node(_rig, "Knuckle_" + tag, Vector3(sx * WHEEL_X, WHEEL_RADIUS, sz * WHEEL_Z))
	var inboard := -sx
	var lay := Basis(Vector3.BACK, PI / 2.0)  # cylinder axis along X
	var k := {}
	# Foil-wrapped leg from the belly down to the hub motor.
	_cyl(k, "silver", Vector3(inboard * 0.22, 0.14, 0), 0.085, 0.07, 0.30, 7)
	_box(k, "silver", Vector3(inboard * 0.33, 0.22, 0), Vector3(0.22, 0.12, 0.16))
	_cyl(k, "silver", Vector3(inboard * 0.16, 0, 0), 0.09, 0.09, 0.12, 8, lay)
	_mesh(knuckle, "KnuckleMesh", k)

	var wheel := _node(knuckle, "Wheel_" + tag, Vector3.ZERO)
	_wheels.append(wheel)
	var w := {}
	_drum(w, "grey", 0.228, 0.195, WHEEL_WIDTH, 16, "gold")
	for i in 16:  # tread blocks; one face sits exactly at WHEEL_RADIUS
		var rot := Basis(Vector3.RIGHT, TAU * i / 16.0)
		_box(w, "silver", rot * Vector3(0, WHEEL_RADIUS - 0.015, 0), Vector3(WHEEL_WIDTH * 0.92, 0.03, 0.045), rot, false)
	for i in 3:  # six spokes
		var rot := Basis(Vector3.RIGHT, PI * i / 3.0)
		_box(w, "grey", Vector3(sx * 0.05, 0, 0), Vector3(0.016, 0.40, 0.018), rot)
	_cyl(w, "dark", Vector3(sx * 0.04, 0, 0), 0.07, 0.07, 0.10, 8, lay)
	_mesh(wheel, "WheelMesh", w)


# --- Geometry helpers -------------------------------------------------------
# Points are given counter-clockwise as seen from outside; normals are per
# face, so everything renders flat shaded.

func _node(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


func _tri(g: Dictionary, mat: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if not g.has(mat):
		g[mat] = [PackedVector3Array(), PackedVector3Array()]
	for v: Vector3 in [a, c, b]:  # Godot front faces are clockwise
		g[mat][0].append(v)
		g[mat][1].append(n)


func _quad(g: Dictionary, mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(g, mat, a, b, c)
	_tri(g, mat, a, c, d)


## Box of size s centred at c. bottom=false omits the hidden -Y face.
func _box(g: Dictionary, mat: String, c: Vector3, s: Vector3, b := Basis.IDENTITY, bottom := true) -> void:
	var h := s * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		p.append(c + b * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	_quad(g, mat, p[4], p[5], p[7], p[6])  # +Z
	_quad(g, mat, p[1], p[0], p[2], p[3])  # -Z
	_quad(g, mat, p[5], p[1], p[3], p[7])  # +X
	_quad(g, mat, p[0], p[4], p[6], p[2])  # -X
	_quad(g, mat, p[6], p[7], p[3], p[2])  # +Y
	if bottom:
		_quad(g, mat, p[0], p[1], p[5], p[4])  # -Y


## Cylinder / cone along the basis Y axis, centred at c. r0 bottom, r1 top.
func _cyl(g: Dictionary, mat: String, c: Vector3, r0: float, r1: float, height: float,
		sides: int, b := Basis.IDENTITY, caps := true, inside_out := false) -> void:
	var lo := c - b.y * height * 0.5
	var hi := c + b.y * height * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var u := b.x * cos(a0) + b.z * sin(a0)
		var v := b.x * cos(a1) + b.z * sin(a1)
		var q := [lo + u * r0, hi + u * r1, hi + v * r1, lo + v * r0]
		if inside_out:
			q.reverse()
		if r0 <= 0.0:  # pointed bottom
			_tri(g, mat, lo, hi + u * r1, hi + v * r1)
		else:
			_quad(g, mat, q[0], q[1], q[2], q[3])
		if caps:
			if r1 > 0.0:
				_tri(g, mat, hi, hi + v * r1, hi + u * r1)
			if r0 > 0.0:
				_tri(g, mat, lo, lo + u * r0, lo + v * r0)


## Open wheel drum along X: outer band, inner band and both rim faces.
func _drum(g: Dictionary, mat: String, ro: float, ri: float, width: float, sides: int, rim: String) -> void:
	var x := Vector3(width * 0.5, 0, 0)
	for i in sides:
		# Offset by half a step so flat facets sit under the tread blocks.
		var a0 := TAU * (i - 0.5) / sides
		var a1 := TAU * (i + 0.5) / sides
		var u := Vector3(0, cos(a0), sin(a0))
		var v := Vector3(0, cos(a1), sin(a1))
		_quad(g, mat, -x + u * ro, -x + v * ro, x + v * ro, x + u * ro)  # outer
		_quad(g, mat, -x + u * ri, x + u * ri, x + v * ri, -x + v * ri)  # inner
		_quad(g, rim, x + u * ri, x + u * ro, x + v * ro, x + v * ri)    # +X rim
		_quad(g, rim, -x + u * ri, -x + v * ri, -x + v * ro, -x + u * ro)  # -X rim


## Two-sided auger flight around the Y axis.
func _helix(g: Dictionary, mat: String, y0: float, length: float, ri: float, ro: float,
		turns: float, steps: int) -> void:
	for i in steps:
		var t0 := float(i) / steps
		var t1 := float(i + 1) / steps
		var u := Vector3(cos(TAU * turns * t0), 0, sin(TAU * turns * t0))
		var v := Vector3(cos(TAU * turns * t1), 0, sin(TAU * turns * t1))
		var h0 := Vector3(0, y0 + length * t0, 0)
		var h1 := Vector3(0, y0 + length * t1, 0)
		_quad(g, mat, h0 + u * ri, h0 + u * ro, h1 + v * ro, h1 + v * ri)
		_quad(g, mat, h0 + u * ri, h1 + v * ri, h1 + v * ro, h0 + u * ro)


## Extruded outline (counter-clockwise seen from +Z) with every face pushed
## into a shallow, irregular fan so it reads as wrapped foil. Deterministic.
func _foil_prism(g: Dictionary, mat: String, outline: Array[Vector2], c: Vector3, depth: float,
		crinkle: float, seed_value: int, b := Basis.IDENTITY) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var front: Array[Vector3] = []
	var back: Array[Vector3] = []
	for q in outline:
		front.append(c + b * Vector3(q.x, q.y, -depth * 0.5))
		back.append(c + b * Vector3(q.x, q.y, depth * 0.5))
	var faces := []
	var reversed_front := front.duplicate()
	reversed_front.reverse()
	faces.append(reversed_front)
	faces.append(back)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		faces.append([front[i], front[j], back[j], back[i]])
	for face: Array in faces:
		var mid := Vector3.ZERO
		for v: Vector3 in face:
			mid += v
		mid /= face.size()
		var normal: Vector3 = (face[0] - mid).cross(face[1] - mid).normalized()
		mid += normal * rng.randf_range(0.3, 1.0) * crinkle
		for i in face.size():
			_tri(g, mat, mid, face[i], face[(i + 1) % face.size()])


## Irregular tube through a list of points, for wrapped struts.
func _tube(g: Dictionary, mat: String, path: Array, radii: Array, sides: int,
		jitter: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Basis(Quaternion(Vector3.UP, (path[-1] - path[0]).normalized()))
	var rings := []
	for k in path.size():
		var ring: Array[Vector3] = []
		for i in sides:
			var a := TAU * i / sides
			ring.append(path[k] + (b.x * cos(a) + b.z * sin(a)) * (radii[k] + rng.randf_range(-jitter, jitter)))
		rings.append(ring)
	for k in path.size() - 1:
		for i in sides:
			var j := (i + 1) % sides
			_quad(g, mat, rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j])
	for i in sides:  # end caps
		var j := (i + 1) % sides
		_tri(g, mat, path[0], rings[0][i], rings[0][j])
		_tri(g, mat, path[-1], rings[-1][j], rings[-1][i])


func _rod(g: Dictionary, mat: String, from: Vector3, to: Vector3, radius: float, sides: int) -> void:
	_cyl(g, mat, (from + to) * 0.5, radius, radius, from.distance_to(to), sides,
			Basis(Quaternion(Vector3.UP, (to - from).normalized())))


## Flat ring facing -Z.
func _ring(g: Dictionary, mat: String, c: Vector3, ro: float, ri: float, depth: float, sides: int) -> void:
	var z := Vector3(0, 0, depth * 0.5)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var u := Vector3(cos(a0), sin(a0), 0)
		var v := Vector3(cos(a1), sin(a1), 0)
		_quad(g, mat, c - z + u * ro, c - z + u * ri, c - z + v * ri, c - z + v * ro)  # front
		_quad(g, mat, c - z + u * ro, c - z + v * ro, c + z + v * ro, c + z + u * ro)  # outer
		_quad(g, mat, c - z + u * ri, c + z + u * ri, c + z + v * ri, c - z + v * ri)  # inner


## One MeshInstance3D per part, one surface per material used.
func _mesh(parent: Node3D, node_name: String, g: Dictionary) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for key: String in g:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g[key][0]
		arr[Mesh.ARRAY_NORMAL] = g[key][1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[key])
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	parent.add_child(mi)
	return mi
