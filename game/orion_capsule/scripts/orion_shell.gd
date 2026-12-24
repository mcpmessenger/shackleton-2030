extends RefCounted
## Pressure vessel: a rounded, superelliptical cone along the Z axis, with real holes
## for the windows and side hatch. Also structure, handrails, stowage and cable runs.

const Geo := preload("orion_geo.gd")

# Cross-section stations, forward to aft: z, half width, half height, centre height, exponent
const STATIONS := [
	[-2.00, 0.66, 0.66, 1.50, 2.0],
	[-1.45, 1.15, 0.95, 1.22, 2.4],
	[-0.85, 1.68, 1.22, 0.98, 2.8],
	[0.00, 1.90, 1.30, 0.92, 3.0],
	[0.90, 1.95, 1.32, 0.92, 3.0],
	[1.35, 1.75, 1.20, 0.92, 3.0],
]
const Z_NOSE := -2.00
const Z_AFT := 1.35
const HATCH_AXIS_Y := 1.50
const HATCH_RADIUS := 0.44 # 0.88 m clear opening

# name: [z, cross-section angle deg, radius, sleeve depth]
const HOLES := {
	"WindowPortFore": [-0.40, 150.0, 0.15, 0.09],
	"WindowPortAft": [1.05, 150.0, 0.14, 0.09],
	"WindowStbdFore": [-0.40, 30.0, 0.15, 0.09],
	"WindowStbdAft": [0.60, 30.0, 0.15, 0.09],
	"WindowRendezvousPort": [-1.30, 125.0, 0.125, 0.035],
	"WindowRendezvousStbd": [-1.30, 55.0, 0.125, 0.035],
	"SideHatch": [0.40, 177.0, 0.43, 0.10],
}

static func station(z: float) -> Array:
	z = clampf(z, Z_NOSE, Z_AFT)
	for i in STATIONS.size() - 1:
		var a: Array = STATIONS[i]
		var b: Array = STATIONS[i + 1]
		if z <= b[0]:
			var t := inverse_lerp(a[0], b[0], z)
			return [lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t), lerpf(a[4], b[4], t)]
	var l: Array = STATIONS[-1]
	return [l[1], l[2], l[3], l[4]]

## Point on the wall at (z, angle). inset > 0 moves toward the cabin centre.
static func point(z: float, deg: float, inset: float = 0.0) -> Vector3:
	var s := station(z)
	var c := cos(deg_to_rad(deg))
	var sn := sin(deg_to_rad(deg))
	var e: float = 2.0 / s[3]
	var x: float = (s[0] - inset) * signf(c) * pow(absf(c), e)
	var y: float = s[2] + (s[1] - inset) * signf(sn) * pow(absf(sn), e)
	return Vector3(x, maxf(y, 0.0), z)

## Radially project an arbitrary point onto the wall at its own z.
static func project(p: Vector3) -> Vector3:
	var s := station(p.z)
	var dx: float = p.x / s[0]
	var dy: float = (p.y - s[2]) / s[1]
	var k := pow(pow(absf(dx), s[3]) + pow(absf(dy), s[3]), 1.0 / s[3])
	if k < 1e-4:
		return p
	return Vector3(dx / k * s[0], maxf(s[2] + dy / k * s[1], 0.0), p.z)

## Outward surface normal.
static func normal(z: float, deg: float) -> Vector3:
	var dz := point(minf(z + 0.02, Z_AFT), deg) - point(maxf(z - 0.02, Z_NOSE), deg)
	var dt := point(z, deg + 1.0) - point(z, deg - 1.0)
	var n := dt.cross(dz).normalized()
	var p := point(z, deg)
	if n.dot(p - Vector3(0, station(z)[2], z)) < 0.0:
		n = -n
	return n

## Frame of a hole: origin on the wall, basis.z = outward normal.
static func hole_frame(hole: String) -> Transform3D:
	var h: Array = HOLES[hole]
	var n := normal(h[0], h[1])
	var x := Vector3.UP.cross(n)
	if x.length() < 0.2:
		x = Vector3.RIGHT
	x = x.normalized()
	return Transform3D(Basis(x, n.cross(x).normalized(), n), point(h[0], h[1]))

static func in_hole(p: Vector3, margin: float = 0.0) -> String:
	for key in HOLES:
		var f := hole_frame(key)
		var l := f.affine_inverse() * p
		if absf(l.z) < 0.35 and Vector2(l.x, l.y).length() < HOLES[key][2] + margin:
			return key
	return ""

var mats

func build(parent: Node3D, materials) -> void:
	mats = materials
	_shell(parent)
	_windows(parent)
	_structure(parent)
	_handrails(parent)
	_stowage(parent)

func _shell(parent: Node3D) -> void:
	var g := Geo.new()
	var frames := {}
	for key in HOLES:
		frames[key] = hole_frame(key)
	var nt := 128
	var nz := 88
	var grid: Array = []
	var inside: Array = []
	for i in nz + 1:
		var z := lerpf(Z_NOSE, Z_AFT, float(i) / nz)
		var row: Array = []
		var irow: Array = []
		for j in nt:
			var p := point(z, 360.0 * j / nt)
			var hit := ""
			for key in HOLES:
				var f: Transform3D = frames[key]
				var l := f.affine_inverse() * p
				var d := Vector2(l.x, l.y)
				var r: float = HOLES[key][2]
				if absf(l.z) < 0.35 and d.length() < r:
					hit = key
					var e := d.normalized() * r if d.length() > 0.001 else Vector2(r, 0)
					p = project(f * Vector3(e.x, e.y, l.z))
			row.append(p)
			irow.append(hit)
		grid.append(row)
		inside.append(irow)
	var shell: Material = mats.m("shell")
	var floor_mat: Material = mats.m("floor")
	for i in nz:
		for j in nt:
			var j1 := (j + 1) % nt
			var idx := [[i, j], [i, j1], [i + 1, j1], [i + 1, j]]
			var all_in := true
			var pts: Array = []
			var nrm: Array = []
			var on_floor := true
			for c in idx:
				var p: Vector3 = grid[c[0]][c[1]]
				all_in = all_in and inside[c[0]][c[1]] != ""
				on_floor = on_floor and p.y < 0.001
				pts.append(p)
			if all_in:
				continue
			for c in idx:
				var z := lerpf(Z_NOSE, Z_AFT, float(c[0]) / nz)
				nrm.append(Vector3.UP if grid[c[0]][c[1]].y < 0.001 else -normal(z, 360.0 * c[1] / nt))
			g.quad_n(floor_mat if on_floor else shell, pts, nrm)
	# Aft bulkhead
	var centre := Vector3(0, station(Z_AFT)[2], Z_AFT)
	for j in nt:
		g.tri(mats.m("shell"), centre, point(Z_AFT, 360.0 * j / nt), point(Z_AFT, 360.0 * (j + 1) / nt),
			Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD)
	# Nose bulkhead (surround of the forward hatch)
	var nose := Transform3D(Basis.IDENTITY, Vector3(0, HATCH_AXIS_Y, Z_NOSE))
	g.ring(mats.m("panel"), nose, HATCH_RADIUS, 0.662, 96)
	# Floor deck: a clean-edged strip laid just above the clipped lower wall.
	var deck: Array = []
	for i in 65:
		var z := lerpf(-1.25, Z_AFT, i / 64.0)
		var st := station(z)
		var k: float = st[2] / st[1]
		var half: float = 0.0 if k >= 1.0 else st[0] * pow(1.0 - pow(k, st[3]), 1.0 / st[3])
		deck.append([half, z])
	for i in 64:
		if deck[i][0] + deck[i + 1][0] <= 0.0:
			continue
		g.quad(floor_mat, Vector3(-deck[i][0], 0.002, deck[i][1]), Vector3(deck[i][0], 0.002, deck[i][1]),
			Vector3(deck[i + 1][0], 0.002, deck[i + 1][1]), Vector3(-deck[i + 1][0], 0.002, deck[i + 1][1]), Vector3.UP)
	var mi := g.commit(parent, "Shell")
	# Blocks an outside sun from leaking through the single-sided wall.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

func _windows(parent: Node3D) -> void:
	var g := Geo.new()
	for key in HOLES:
		var f := hole_frame(key)
		var r: float = HOLES[key][2]
		var depth: float = HOLES[key][3]
		var segs := 40
		var inner: Array = []
		var rim: Array = []
		var lip: Array = []
		var outer: Array = []
		for i in segs:
			var a := TAU * i / segs
			var d := Vector3(cos(a), sin(a), 0)
			var on_wall := project(f * (d * (r + 0.07)))
			var into := -f.basis.z
			inner.append(on_wall + into * 0.006)
			rim.append(project(f * (d * r)) + into * 0.022)
			lip.append(project(f * (d * r)))
			outer.append(f * (d * (r * 1.12) + Vector3(0, 0, depth)))
		var frame_mat: Material = mats.m("panel")
		for i in segs:
			var j := (i + 1) % segs
			var a := TAU * (i + 0.5) / segs
			var radial := f.basis * Vector3(cos(a), sin(a), 0)
			g.quad(frame_mat, inner[i], inner[j], rim[j], rim[i], -f.basis.z)
			g.quad(mats.m("black"), rim[i], rim[j], lip[j], lip[i], -radial)
			g.quad(mats.m("black"), lip[i], lip[j], outer[j], outer[i], -radial)
		for i in 12:
			var a := TAU * i / 12
			var bp := project(f * (Vector3(cos(a), sin(a), 0) * (r + 0.045))) - f.basis.z * 0.012
			g.rbox(mats.m("metal"), Transform3D(f.basis, bp), Vector3(0.014, 0.014, 0.01), 0.004, 1)
		if key != "SideHatch":
			var glass := Geo.new()
			var gx := Transform3D(f.basis, f.origin + f.basis.z * depth * 0.8)
			glass.ring(mats.window_glass(), gx, 0.0, r * 1.1, 32)
			var gm := glass.commit(parent, key)
			gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.commit(parent, "WindowFrames")

## A polyline along the wall, split wherever it would cross a window or the side hatch.
func _wall_run(g, mat: Material, samples: Array, radius: float, sides: int) -> void:
	var run: Array = []
	for p in samples:
		if in_hole(p, 0.11) != "" or p.y < 0.03:
			g.tube(mat, run, radius, sides)
			run = []
		else:
			run.append(p)
	g.tube(mat, run, radius, sides)

func _structure(parent: Node3D) -> void:
	var g := Geo.new()
	for z in [-1.55, -0.95, 0.20, 0.95, 1.30]:
		var pts: Array = []
		for i in 73:
			pts.append(point(z, -90.0 + 5.0 * i, 0.018))
		_wall_run(g, mats.m("rib"), pts, 0.016, 5)
	for deg in [8.0, 52.0, 72.0, 108.0, 128.0, 172.0]:
		var pts: Array = []
		for i in 45:
			pts.append(point(lerpf(-1.9, 1.33, i / 44.0), deg, 0.012))
		_wall_run(g, mats.m("rib"), pts, 0.011, 4)
	# Cable runs
	for run in [[66.0, 0.0], [70.5, 0.004], [114.0, 0.0], [12.0, 0.0], [16.0, 0.0], [166.0, 0.0]]:
		var pts: Array = []
		for i in 61:
			var z := lerpf(-1.75, 1.3, i / 60.0)
			pts.append(point(z, run[0] + sin(z * 7.0) * 0.6, 0.038 + run[1]))
		_wall_run(g, mats.m("cable"), pts, 0.007, 4)
		for i in range(4, 61, 9):
			if in_hole(pts[i], 0.12) == "":
				g.rbox(mats.m("metal"), Transform3D(Basis.IDENTITY, pts[i]), Vector3(0.03, 0.03, 0.018), 0.006, 1)
	# Floor deck seams and seat tracks
	for x in [-1.19, -0.85, -0.51, -0.17, 0.17, 0.51, 0.85, 1.19]:
		g.rbox(mats.m("metal"), Transform3D(Basis.IDENTITY, Vector3(x, 0.006, 0.05)), Vector3(0.03, 0.012, 1.7))
	for z in [-0.75, 0.55, 0.95]:
		g.rbox(mats.m("black"), Transform3D(Basis.IDENTITY, Vector3(0, 0.003, z)), Vector3(2.7, 0.004, 0.012))
	g.commit(parent, "Structure")

func _handrails(parent: Node3D) -> void:
	var g := Geo.new()
	var rails := {
		"RailOverheadPort": [point(-0.75, 112, 0.11), point(0.95, 112, 0.11)],
		"RailOverheadStbd": [point(-0.75, 68, 0.11), point(0.95, 68, 0.11)],
		"RailForwardPort": [point(-1.75, 168, 0.11), point(-1.10, 164, 0.11)],
		"RailForwardStbd": [point(-1.75, 12, 0.11), point(-1.10, 16, 0.11)],
		"RailAft": [Vector3(-0.6, 1.72, Z_AFT - 0.1), Vector3(0.6, 1.72, Z_AFT - 0.1)],
	}
	for key in rails:
		var a: Vector3 = rails[key][0]
		var b: Vector3 = rails[key][1]
		var dir := (b - a).normalized()
		g.tube(mats.m("metal"), [a, a.lerp(b, 0.5), b], 0.017, 10)
		for t in [0.04, 0.5, 0.96]:
			var p := a.lerp(b, t)
			var foot := project(p) if key != "RailAft" else Vector3(p.x, p.y, Z_AFT)
			g.tube(mats.m("metal"), [p, foot], 0.011, 6)
		for t in [0.11, 0.89]:
			var p := a.lerp(b, t)
			g.tube(mats.m("blue"), [p - dir * 0.035, p + dir * 0.035], 0.023, 10)
		var area := Area3D.new()
		area.name = key
		area.add_to_group("orion_grabbable", true)
		area.add_to_group("grabbable", true)
		var y := dir
		var x := y.cross(Vector3.BACK if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		area.transform = Transform3D(Basis(x, y, x.cross(y)), a.lerp(b, 0.5))
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.04
		cap.height = a.distance_to(b)
		shape.shape = cap
		area.add_child(shape)
		parent.add_child(area)
	g.commit(parent, "Handrails")

func _bag(g, xf: Transform3D, size: Vector3) -> void:
	g.rbox(mats.m("bag"), xf, size, 0.055, 2)
	var h := size * 0.5 + Vector3(0.004, 0.004, 0.004)
	var net: Material = mats.m("net")
	# netting over the cabin-facing (+Z local) side
	for i in range(-2, 3):
		var x := i * size.x * 0.17
		g.tube(net, [xf * Vector3(x, -h.y, 0), xf * Vector3(x, -h.y * 0.7, h.z), xf * Vector3(x, h.y * 0.7, h.z), xf * Vector3(x, h.y, 0)], 0.004, 3)
	for i in range(-1, 2):
		var y := i * size.y * 0.25
		g.tube(net, [xf * Vector3(-h.x, y, 0), xf * Vector3(-h.x * 0.75, y, h.z), xf * Vector3(h.x * 0.75, y, h.z), xf * Vector3(h.x, y, 0)], 0.004, 3)

func _stowage(parent: Node3D) -> void:
	var g := Geo.new()
	var aft := Basis(Vector3.UP, PI)
	for col in [-1.02, -0.34, 0.34, 1.02]:
		_bag(g, Transform3D(aft, Vector3(col, 0.30, Z_AFT - 0.17)), Vector3(0.6, 0.46, 0.3))
		_bag(g, Transform3D(aft, Vector3(col, 0.80, Z_AFT - 0.14)), Vector3(0.6, 0.44, 0.24))
	for col in [-0.62, 0.0, 0.62]:
		_bag(g, Transform3D(aft, Vector3(col, 1.33, Z_AFT - 0.11)), Vector3(0.52, 0.34, 0.18))
	_bag(g, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(1.63, 0.34, 0.15)), Vector3(0.62, 0.5, 0.28))
	_bag(g, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(1.65, 0.34, 0.85)), Vector3(0.62, 0.5, 0.28))
	_bag(g, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-1.63, 0.32, -0.30)), Vector3(0.42, 0.46, 0.26))
	# Equipment lockers on the right wall
	for z in [-0.05, 0.33]:
		var xf := Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(1.74, 0.92, z))
		g.rbox(mats.m("panel"), xf, Vector3(0.34, 0.42, 0.22), 0.02, 1)
		g.rbox(mats.m("black"), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0.115)), Vector3(0.12, 0.022, 0.012), 0.005, 1)
		for c in [Vector2(-0.14, 0.18), Vector2(0.14, 0.18), Vector2(-0.14, -0.18), Vector2(0.14, -0.18)]:
			g.rbox(mats.m("metal"), xf * Transform3D(Basis.IDENTITY, Vector3(c.x, c.y, 0.112)), Vector3(0.018, 0.018, 0.008), 0.004, 1)
	g.commit(parent, "Stowage")
