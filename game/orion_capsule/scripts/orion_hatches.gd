extends RefCounted
## Forward docking hatch (with 0.3 m collar) and side hatch, both on animated hinges.

const Geo := preload("orion_geo.gd")
const Shell := preload("orion_shell.gd")
const COLLAR_DEPTH := 0.30

var mats

func build(parent: Node3D, materials) -> Dictionary:
	mats = materials
	_collar(parent)
	return {"forward": _forward(parent), "side": _side(parent)}

func _collar(parent: Node3D) -> void:
	var g := Geo.new()
	var r := Shell.HATCH_RADIUS
	var y := Shell.HATCH_AXIS_Y
	var z0 := Shell.Z_NOSE
	var z1 := z0 - COLLAR_DEPTH
	var segs := 64
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := Vector3(cos(a0), sin(a0), 0)
		var d1 := Vector3(cos(a1), sin(a1), 0)
		var c0 := Vector3(0, y, z0)
		var c1 := Vector3(0, y, z1)
		g.quad_n(mats.m("metal"), [c0 + d0 * r, c0 + d1 * r, c1 + d1 * r, c1 + d0 * r], [-d0, -d1, -d1, -d0])
	g.ring(mats.m("panel"), Transform3D(Basis.IDENTITY, Vector3(0, y, z1)), r, r + 0.09, 64) # mating flange
	for dz in [0.06, 0.24]:
		var pts: Array = []
		for i in 64:
			var a := TAU * i / 64
			pts.append(Vector3(cos(a) * (r + 0.009), y + sin(a) * (r + 0.009), z0 - dz))
		g.tube(mats.m("black"), pts, 0.008, 5, true)
	for i in 16:
		var a := TAU * (i + 0.5) / 16
		var p := Vector3(cos(a) * 0.55, y + sin(a) * 0.55, z0 + 0.018)
		g.rbox(mats.m("metal"), Transform3D(Basis(Vector3.BACK, a), p), Vector3(0.07, 0.035, 0.03), 0.008, 1)
	g.commit(parent, "HatchForwardCollar")

func _wheel(g, xf: Transform3D, radius: float) -> void:
	var pts: Array = []
	for i in 32:
		var a := TAU * i / 32
		pts.append(xf * Vector3(cos(a) * radius, sin(a) * radius, 0.05))
	g.tube(mats.m("metal"), pts, 0.016, 8, true)
	for i in 4:
		var a := TAU * i / 4 + PI / 4
		var end := Vector3(cos(a) * radius, sin(a) * radius, 0.05)
		g.tube(mats.m("metal"), [xf * Vector3(0, 0, 0.04), xf * end], 0.01, 6)
		g.tube(mats.m("blue"), [xf * (end * Vector3(0.62, 0.62, 1)), xf * (end * Vector3(0.86, 0.86, 1))], 0.015, 6)
	g.cyl(mats.m("black"), xf * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, 0.025)), 0.04, 0.035, 0.05, 14)

## Door disc in its own frame: local +Z faces the cabin.
func _door(door: Node3D, offset: Transform3D, radius: float, with_window: bool) -> void:
	var g := Geo.new()
	var face := Basis(Vector3.RIGHT, PI / 2)
	var hole := 0.085 if with_window else 0.0
	var front := offset * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02))
	var back := offset * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.02))
	g.ring(mats.m("panel"), front, hole, radius, 56)
	g.ring(mats.m("panel_dark"), back, hole, radius, 56)
	g.cyl(mats.m("panel_dark"), offset * Transform3D(face, Vector3.ZERO), radius, radius, 0.04, 56, false)
	var rim: Array = []
	for i in 48:
		var a := TAU * i / 48
		rim.append(front * Vector3(cos(a) * (radius - 0.035), sin(a) * (radius - 0.035), 0.006))
	g.tube(mats.m("metal"), rim, 0.012, 6, true)
	for i in 8:
		var a := TAU * (i + 0.5) / 8
		var p := Vector3(cos(a) * radius * 0.74, sin(a) * radius * 0.74, 0.018)
		g.rbox(mats.m("black"), front * Transform3D(Basis(Vector3.BACK, a), p), Vector3(0.09, 0.045, 0.028), 0.01, 1)
	var back_rim: Array = []
	for i in 48:
		var a := TAU * i / 48
		back_rim.append(back * Vector3(cos(a) * (radius - 0.06), sin(a) * (radius - 0.06), 0.004))
	g.tube(mats.m("metal"), back_rim, 0.014, 6, true)
	if not with_window:
		for i in 3:
			var turn := Basis(Vector3.BACK, PI * i / 3.0)
			g.rbox(mats.m("panel"), back * Transform3D(turn, Vector3(0, 0, 0.012)), Vector3((radius - 0.07) * 2.0, 0.035, 0.022), 0.008, 1)
		g.cyl(mats.m("black"), back * Transform3D(face, Vector3(0, 0, 0.03)), 0.07, 0.06, 0.03, 20)
	var wheel_at := front
	if with_window:
		var wpts: Array = []
		for i in 24:
			var a := TAU * i / 24
			wpts.append(front * Vector3(cos(a) * hole, sin(a) * hole, 0.004))
		g.tube(mats.m("black"), wpts, 0.014, 6, true)
		g.ring(mats.window_glass(), offset, 0.0, hole, 24)
		g.cyl(mats.m("black"), offset * Transform3D(face, Vector3.ZERO), hole, hole, 0.04, 24, false)
		wheel_at = front * Transform3D(Basis.IDENTITY, Vector3(0, -0.20, 0))
	_wheel(g, wheel_at, 0.13 if with_window else 0.19)
	g.commit(door, "Door")

func _forward(parent: Node3D) -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "HatchForwardHinge"
	hinge.position = Vector3(-0.50, Shell.HATCH_AXIS_Y, Shell.Z_NOSE + 0.045)
	parent.add_child(hinge)
	_door(hinge, Transform3D(Basis.IDENTITY, Vector3(0.50, 0, 0)), 0.48, false)
	var g := Geo.new()
	for y in [-0.14, 0.14]:
		g.cyl(mats.m("metal"), Transform3D(Basis.IDENTITY, hinge.position + Vector3(-0.01, y, 0.01)), 0.022, 0.022, 0.08, 10)
	g.commit(parent, "HatchForwardHingeMount")
	return hinge

func _side(parent: Node3D) -> Node3D:
	var f := Shell.hole_frame("SideHatch") # basis.z points outward
	var into := Basis(Vector3.UP, PI / 2) # door +Z faces +X (into the cabin)
	var r: float = Shell.HOLES["SideHatch"][2]
	var centre := Vector3(f.origin.x - 0.045, f.origin.y, f.origin.z)
	var hinge := Node3D.new()
	hinge.name = "HatchSideHinge"
	hinge.position = centre + Vector3(0, 0, r + 0.02)
	parent.add_child(hinge)
	_door(hinge, Transform3D(into, centre - hinge.position), r + 0.025, true)
	return hinge
