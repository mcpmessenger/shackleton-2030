extends RefCounted
## Four empty crew couches, single row abreast, facing the panel (-Z).

const Geo := preload("orion_geo.gd")
const SEAT_X := [-1.02, -0.34, 0.34, 1.02] # commander, pilot, player (MS1), specialist (MS2)

func build(parent: Node3D, mats) -> void:
	var g := Geo.new()
	for x in SEAT_X:
		_seat(g, mats, Vector3(x, 0, 0))
	g.commit(parent, "Seats")

func _x(pos: Vector3, rot_x_deg: float = 0.0, rot_z_deg: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(rot_x_deg)) * Basis(Vector3.BACK, deg_to_rad(rot_z_deg)), pos)

func _seat(g, mats, o: Vector3) -> void:
	var shell: Material = mats.m("panel_dark")
	var pad: Material = mats.m("fabric")
	var cush: Material = mats.m("cushion")
	var strap: Material = mats.m("strap")
	var metal: Material = mats.m("metal")
	# pedestal and energy-absorbing struts
	g.rbox(shell, _x(o + Vector3(0, 0.05, -0.10)), Vector3(0.40, 0.06, 0.46), 0.015, 1)
	for sx in [-0.16, 0.16]:
		g.tube(metal, [o + Vector3(sx, 0.07, -0.27), o + Vector3(sx, 0.37, -0.12)], 0.018, 8)
		g.tube(metal, [o + Vector3(sx, 0.07, 0.08), o + Vector3(sx, 0.37, -0.20)], 0.018, 8)
		g.tube(metal, [o + Vector3(sx, 0.07, 0.10), o + Vector3(sx, 0.80, 0.13)], 0.014, 6)
	# pan
	g.rbox(shell, _x(o + Vector3(0, 0.39, -0.18), 6), Vector3(0.50, 0.06, 0.46), 0.025)
	g.rbox(pad, _x(o + Vector3(0, 0.44, -0.19), 6), Vector3(0.40, 0.06, 0.42), 0.028)
	for sx in [-0.225, 0.225]:
		g.rbox(cush, _x(o + Vector3(sx, 0.455, -0.19), 6), Vector3(0.07, 0.09, 0.42), 0.033)
	# back, reclined
	g.rbox(shell, _x(o + Vector3(0, 0.74, 0.085), 10), Vector3(0.50, 0.64, 0.06), 0.028)
	g.rbox(pad, _x(o + Vector3(0, 0.73, 0.04), 10), Vector3(0.38, 0.56, 0.06), 0.028)
	for sx in [-0.215, 0.215]:
		g.rbox(cush, _x(o + Vector3(sx, 0.70, 0.02), 10), Vector3(0.08, 0.50, 0.10), 0.038)
	# headrest with side wings
	g.rbox(shell, _x(o + Vector3(0, 1.17, 0.16), 6), Vector3(0.34, 0.26, 0.05), 0.024)
	g.rbox(cush, _x(o + Vector3(0, 1.16, 0.125), 6), Vector3(0.22, 0.20, 0.05), 0.024)
	for sx in [-0.15, 0.15]:
		g.rbox(pad, _x(o + Vector3(sx, 1.17, 0.085), 6), Vector3(0.05, 0.20, 0.13), 0.022)
	# armrests
	for sx in [-0.285, 0.285]:
		g.rbox(cush, _x(o + Vector3(sx, 0.62, -0.13)), Vector3(0.055, 0.05, 0.36), 0.022)
		g.tube(metal, [o + Vector3(sx, 0.60, 0.00), o + Vector3(sx * 0.86, 0.43, 0.00)], 0.012, 6)
	# calf rest and foot plate
	g.rbox(pad, _x(o + Vector3(0, 0.27, -0.46), 62), Vector3(0.36, 0.05, 0.25), 0.022)
	g.rbox(shell, _x(o + Vector3(0, 0.09, -0.62), 25), Vector3(0.36, 0.025, 0.16), 0.01, 1)
	g.tube(metal, [o + Vector3(0, 0.36, -0.40), o + Vector3(0, 0.08, -0.62)], 0.016, 6)
	# five point harness
	for sx in [-0.085, 0.085]:
		g.tube(strap, [o + Vector3(sx * 1.25, 1.02, 0.045), o + Vector3(sx * 1.1, 0.90, 0.005),
			o + Vector3(sx, 0.70, -0.03), o + Vector3(sx * 0.25, 0.53, -0.085)], 0.014, 4)
	for sx in [-0.21, 0.21]:
		g.tube(strap, [o + Vector3(sx, 0.47, -0.03), o + Vector3(sx * 0.55, 0.505, -0.08), o + Vector3(sx * 0.12, 0.52, -0.095)], 0.015, 4)
	g.tube(strap, [o + Vector3(0, 0.475, -0.28), o + Vector3(0, 0.50, -0.15), o + Vector3(0, 0.52, -0.10)], 0.013, 4)
	g.cyl(metal, _x(o + Vector3(0, 0.522, -0.095), 60), 0.04, 0.04, 0.022, 12)
