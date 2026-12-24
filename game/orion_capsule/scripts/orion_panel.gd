extends RefCounted
## Wraparound forward panel: slabs, display bezels, labels and all physical controls.

const Geo := preload("orion_geo.gd")
const Control3D := preload("orion_control.gd")

const SLAB_FRONT := 0.04
const DISPLAY_SIZE := Vector2(0.40, 0.30)
const DISPLAY_Y := 0.055

var mats
var capsule: Node3D
var statics
var root: Node3D
var facets := {} # name -> Transform3D

func _facet_frames() -> void:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-12.0))
	var c := Vector3(0, 0.78, -0.86)
	facets["center"] = Transform3D(tilt, c)
	for s in [-1.0, 1.0]:
		var side := "left" if s < 0 else "right"
		var a := deg_to_rad(22.0)
		var along := Vector3(s * cos(a), 0, sin(a))
		var hinge := c + Vector3(s * 0.39, 0, 0)
		facets[side] = Transform3D(Basis(Vector3.UP, -s * a) * tilt, hinge + along * 0.33)
		var b := deg_to_rad(40.0)
		var wing_along := Vector3(s * cos(b), 0, sin(b))
		facets[side + "_wing"] = Transform3D(Basis(Vector3.UP, -s * b) * tilt, hinge + along * 0.66 + wing_along * 0.15)

func build(parent: Node3D, materials, owner_capsule: Node3D) -> void:
	mats = materials
	capsule = owner_capsule
	root = Node3D.new()
	root.name = "Panel"
	parent.add_child(root)
	statics = Geo.new()
	_facet_frames()
	_slabs()
	_center()
	_side("left")
	_side("right")
	_wing("left_wing", "A")
	_wing("right_wing", "B")
	statics.commit(root, "PanelStatic")

func _at(facet: String, x: float, y: float, z: float = SLAB_FRONT) -> Transform3D:
	return facets[facet] * Transform3D(Basis.IDENTITY, Vector3(x, y, z))

func _slabs() -> void:
	var widths := {"center": 0.79, "left": 0.67, "right": 0.67, "left_wing": 0.31, "right_wing": 0.31}
	for key in widths:
		var w: float = widths[key]
		statics.rbox(mats.m("panel"), _at(key, 0, 0, 0), Vector3(w, 0.62, 0.08), 0.012, 1)
		statics.rbox(mats.m("black"), _at(key, 0, 0.32, 0.035), Vector3(w, 0.022, 0.11), 0.009, 1) # glare lip
		statics.rbox(mats.m("panel_dark"), _at(key, 0, -0.32, -0.005), Vector3(w, 0.025, 0.09), 0.008, 1)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				statics.cyl(mats.m("metal"), _at(key, sx * (w * 0.5 - 0.02), sy * 0.285) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), 0.006, 0.006, 0.004, 8)
	for key in ["left", "right", "center"]:
		var p: Vector3 = facets[key] * Vector3(0, -0.30, -0.04)
		statics.tube(mats.m("metal"), [p, Vector3(p.x, 0.0, p.z - 0.04)], 0.025, 8)
	statics.tube(mats.m("cable"), [facets["left_wing"] * Vector3(0, -0.30, -0.06), facets["left"] * Vector3(0, -0.33, -0.06),
		facets["center"] * Vector3(0, -0.34, -0.06), facets["right"] * Vector3(0, -0.33, -0.06), facets["right_wing"] * Vector3(0, -0.30, -0.06)], 0.014, 6)

func _bezel(facet: String) -> void:
	var t := 0.014
	var w := DISPLAY_SIZE.x
	var h := DISPLAY_SIZE.y
	statics.rbox(mats.m("black"), _at(facet, 0, DISPLAY_Y, SLAB_FRONT), Vector3(w + 0.004, h + 0.004, 0.004))
	for s in [-1.0, 1.0]:
		statics.rbox(mats.m("black"), _at(facet, 0, DISPLAY_Y + s * (h + t) * 0.5, SLAB_FRONT + 0.006), Vector3(w + 2 * t, t, 0.016), 0.004, 1)
		statics.rbox(mats.m("black"), _at(facet, s * (w + t) * 0.5, DISPLAY_Y, SLAB_FRONT + 0.006), Vector3(t, h, 0.016), 0.004, 1)

func label(text: String, xf: Transform3D, size: float = 0.0105, color := Color(0.05, 0.06, 0.07)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = size / 34.0 # size = approximate cap height in metres
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.line_spacing = -8.0
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0015))
	root.add_child(l)
	return l

## Creates a control node, its moving part and its lamp.
func control(id: String, kind: String, xf: Transform3D, lamp_color := "lamp_green", start_on := false):
	var c := Control3D.new()
	c.name = id
	c.id = id
	c.kind = kind
	c.transform = xf
	c.lamp_off = mats.m("lamp_off")
	c.lamp_on = mats.m(lamp_color)
	root.add_child(c)
	var g := Geo.new()
	var x_axis := Basis(Vector3.RIGHT, PI / 2) # cylinder Y -> panel normal
	var mover := Node3D.new()
	mover.name = "Mover"
	c.add_child(mover)
	match kind:
		"toggle", "arm":
			statics.cyl(mats.m("metal"), xf * Transform3D(x_axis, Vector3(0, 0, 0.003)), 0.011, 0.011, 0.006, 10)
			for s in [-0.019, 0.019]: # black switch guards
				statics.rbox(mats.m("black"), xf * Transform3D(Basis.IDENTITY, Vector3(s, 0, 0.012)), Vector3(0.005, 0.046, 0.024), 0.002, 1)
			var lever_mat := "red" if kind == "arm" else "metal"
			g.cyl(mats.m(lever_mat), Transform3D(x_axis, Vector3(0, 0, 0.018)), 0.0045, 0.0062, 0.030, 8)
			c.hit = AABB(Vector3(-0.024, -0.024, 0), Vector3(0.048, 0.048, 0.045))
			if kind == "toggle":
				_lamp(c, Vector3(0.031, 0.012, 0.003), Vector3(0.008, 0.008, 0.005))
		"push", "momentary", "ptt":
			var big := 1.5 if kind == "ptt" else 1.0
			statics.rbox(mats.m("black"), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.003)), Vector3(0.042 * big, 0.034 * big, 0.006), 0.003, 1)
			g.rbox(mats.m("cap_off"), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.013)), Vector3(0.032 * big, 0.025 * big, 0.016), 0.004, 1)
			c.hit = AABB(Vector3(-0.024, -0.02, 0) * big, Vector3(0.048, 0.04, 0.035) * big)
			_lamp(c, Vector3(0, 0.005 * big, 0.022), Vector3(0.022 * big, 0.006, 0.002), mover)
		"breaker":
			statics.cyl(mats.m("metal"), xf * Transform3D(x_axis, Vector3(0, 0, 0.003)), 0.013, 0.013, 0.006, 10)
			g.cyl(mats.m("black"), Transform3D(x_axis, Vector3(0, 0, 0.012)), 0.0095, 0.0085, 0.016, 10)
			g.cyl(mats.m("cap_white"), Transform3D(x_axis, Vector3(0, 0, 0.0055)), 0.0075, 0.0075, 0.007, 10)
			c.hit = AABB(Vector3(-0.018, -0.018, 0), Vector3(0.036, 0.036, 0.035))
			_lamp(c, Vector3(0.022, 0, 0.003), Vector3(0.006, 0.006, 0.004))
		"rotary":
			statics.cyl(mats.m("black"), xf * Transform3D(x_axis, Vector3(0, 0, 0.003)), 0.028, 0.028, 0.006, 20)
			g.cyl(mats.m("metal"), Transform3D(x_axis, Vector3(0, 0, 0.018)), 0.02, 0.017, 0.026, 18)
			g.rbox(mats.m("black"), Transform3D(Basis.IDENTITY, Vector3(0, 0.008, 0.032)), Vector3(0.005, 0.022, 0.004))
			c.hit = AABB(Vector3(-0.03, -0.03, 0), Vector3(0.06, 0.06, 0.045))
		"guard":
			mover.position = Vector3(0, 0.03, 0.001) # hinge along the top edge
			var red: Material = mats.m("red")
			g.rbox(red, Transform3D(Basis.IDENTITY, Vector3(0, -0.032, 0.052)), Vector3(0.05, 0.066, 0.004), 0.0015, 1)
			for s in [-0.0235, 0.0235]:
				g.rbox(red, Transform3D(Basis.IDENTITY, Vector3(s, -0.032, 0.027)), Vector3(0.003, 0.066, 0.052))
			g.rbox(mats.m("metal"), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.004)), Vector3(0.056, 0.008, 0.008), 0.003, 1)
			c.hit = AABB(Vector3(-0.028, -0.036, 0.0), Vector3(0.056, 0.07, 0.058))
	g.commit(mover, "Mesh").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.mover = mover
	c.on = start_on
	c.refresh(false)
	var area := Area3D.new()
	area.name = "Hit"
	area.collision_layer = capsule.control_collision_layer
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("control_id", id)
	area.add_to_group("orion_control", true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = c.hit.size
	shape.shape = box
	shape.position = c.hit.get_center()
	area.add_child(shape)
	c.add_child(area)
	capsule.register_control(c)
	return c

func _lamp(c, pos: Vector3, size: Vector3, parent: Node3D = null) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Lamp"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else c).add_child(mi)
	if parent == null:
		statics.rbox(mats.m("lamp_off"), c.transform * Transform3D(Basis.IDENTITY, pos), size * 0.9)
	c.lamp = mi

func _labelled(id: String, kind: String, facet: String, x: float, y: float, text: String,
		drop: float = 0.031, lamp_color := "lamp_green", start_on := false) -> void:
	control(id, kind, _at(facet, x, y), lamp_color, start_on)
	label(text, _at(facet, x, y - drop), 0.0095)

func _top_row(facet: String, prefix: String, names: Array, states: Array) -> void:
	for i in names.size():
		control("%s_%s" % [prefix, names[i][0]], "toggle", _at(facet, (i - 2) * 0.092, 0.248), "lamp_green", states[i])
		label(names[i][1], _at(facet, (i - 2) * 0.092, 0.286), 0.0095)

func _column(facet: String, x: float, ids: Array) -> void:
	for i in ids.size():
		_labelled(ids[i][0], "push", facet, x, 0.13 - i * 0.11, ids[i][1], 0.033, ids[i][2])

func _center() -> void:
	_bezel("center")
	label("MDU 2", _at("center", -0.165, -0.125), 0.009)
	_top_row("center", "gnc", [["imu", "IMU"], ["star", "STAR TRK"], ["rcs_a", "RCS A"], ["rcs_b", "RCS B"], ["auto", "AUTO SEQ"]], [true, true, false, false, true])
	_column("center", -0.30, [["mstr_alarm_ack", "ALARM\nACK", "lamp_amber"], ["event_timer", "EVENT\nTIMER", "lamp_green"]])
	_column("center", 0.30, [["cabin_fan", "CABIN\nFAN", "lamp_green"], ["suit_loop", "SUIT\nLOOP", "lamp_blue"]])
	_labelled("page_center", "momentary", "center", 0.0, -0.135, "PAGE", 0.028, "lamp_blue")
	var y := -0.228
	_labelled("cabin_light", "rotary", "center", -0.315, y, "CABIN LT\nWARM  WHT  LOW", 0.052)
	_labelled("feed_select", "momentary", "center", -0.190, y, "CAM SEL", 0.033, "lamp_blue")
	_labelled("hatch_fwd", "momentary", "center", -0.070, y, "FWD HATCH", 0.033, "lamp_amber")
	_labelled("hatch_side", "momentary", "center", 0.050, y, "SIDE HATCH", 0.033, "lamp_amber")
	_labelled("comms_ptt", "ptt", "center", 0.170, y, "COMM PTT", 0.040, "lamp_green")
	# Ceremonial launch abort switch under a flip cover: visual state only.
	var sw = control("las_arm", "arm", _at("center", 0.305, y), "lamp_red")
	var gd = control("las_guard", "guard", _at("center", 0.305, y), "lamp_red")
	sw.guard = gd
	for s in [-0.038, 0.038]:
		statics.rbox(mats.m("red"), _at("center", 0.305 + s, y, SLAB_FRONT + 0.001), Vector3(0.006, 0.09, 0.002))
	label("LAUNCH ABORT", _at("center", 0.305, y + 0.062), 0.0095, Color(0.55, 0.0, 0.0))

func _side(side: String) -> void:
	_bezel(side)
	var left := side == "left"
	label("MDU 1" if left else "MDU 3", _at(side, -0.165, -0.125), 0.009)
	_labelled("page_" + side, "momentary", side, 0.0, -0.135, "PAGE", 0.028, "lamp_blue")
	if left:
		_top_row(side, "pwr", [["bus_a", "BUS A"], ["bus_b", "BUS B"], ["batt_1", "BATT 1"], ["batt_2", "BATT 2"], ["array", "ARRAY"]], [true, true, true, true, false])
		_column(side, -0.270, [["flt_ctl_mode", "FLT\nMODE", "lamp_green"], ["att_hold", "ATT\nHOLD", "lamp_green"]])
		_column(side, 0.270, [["nav_update", "NAV\nUPDT", "lamp_blue"], ["met_sync", "MET\nSYNC", "lamp_blue"]])
	else:
		_top_row(side, "ecls", [["o2", "O2"], ["n2", "N2"], ["h2o", "H2O"], ["htr", "HEATER"], ["scrub", "CO2"]], [true, true, true, false, true])
		_column(side, -0.270, [["vent_isol", "VENT\nISOL", "lamp_amber"], ["press_eq", "PRESS\nEQ", "lamp_blue"]])
		_column(side, 0.270, [["dock_light", "DOCK\nLT", "lamp_green"], ["dock_target", "TGT\nLT", "lamp_green"]])
	var names: Array = ["SM SEP", "CHUTE", "FCS", "PYRO A", "PYRO B"] if left else ["PUMP 1", "PUMP 2", "RAD", "WASTE", "SMOKE"]
	for i in 5:
		var id := "%s_sw_%d" % [side, i + 1]
		control(id, "toggle", _at(side, (i - 2) * 0.092, -0.225), "lamp_green", i == 2)
		label(names[i], _at(side, (i - 2) * 0.092, -0.267), 0.0095)

func _wing(facet: String, bank: String) -> void:
	label("CB PNL " + bank, _at(facet, 0, 0.268), 0.012)
	var names_a := ["GNC 1", "GNC 2", "MDU 1", "MDU 2", "COMM A", "COMM B", "CAM 1", "CAM 2", "LT FWD", "LT AFT", "FAN 1", "FAN 2"]
	var names_b := ["ECLS 1", "ECLS 2", "MDU 3", "PCU", "HTR A", "HTR B", "PUMP A", "PUMP B", "DOCK", "HATCH", "RCS H", "AUX"]
	var names: Array = names_a if bank == "A" else names_b
	for row in 4:
		var y := 0.195 - row * 0.130
		statics.rbox(mats.m("black"), _at(facet, 0, y - 0.052, SLAB_FRONT), Vector3(0.27, 0.003, 0.003))
		for col in 3:
			var n := row * 3 + col
			var x := (col - 1) * 0.090 - 0.008
			control("cb_%s_%02d" % [bank.to_lower(), n + 1], "breaker", _at(facet, x, y), "lamp_green", n % 5 != 4)
			label(names[n], _at(facet, x, y - 0.031), 0.0085)
