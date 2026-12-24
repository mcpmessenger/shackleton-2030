extends RefCounted
## Tiny mesh builder: accumulates triangles per material, commits one MeshInstance3D
## per material (keeps draw calls low). Winding is derived from the supplied normals.

var _buckets: Dictionary = {}

func _bucket(mat: Material) -> Dictionary:
	if not _buckets.has(mat):
		_buckets[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array()}
	return _buckets[mat]

func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-14:
		return
	var k := _bucket(mat)
	var v: PackedVector3Array = k["v"]
	var n: PackedVector3Array = k["n"]
	if cr.dot(na + nb + nc) > 0.0: # Godot front faces are clockwise
		v.append(a); v.append(c); v.append(b)
		n.append(na); n.append(nc); n.append(nb)
	else:
		v.append(a); v.append(b); v.append(c)
		n.append(na); n.append(nb); n.append(nc)
	k["v"] = v
	k["n"] = n

func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	tri(mat, a, b, c, n, n, n)
	tri(mat, a, c, d, n, n, n)

func quad_n(mat: Material, p: Array, n: Array) -> void:
	tri(mat, p[0], p[1], p[2], n[0], n[1], n[2])
	tri(mat, p[0], p[2], p[3], n[0], n[2], n[3])

## Box with rounded edges. r = corner radius, seg = subdivisions per corner.
func rbox(mat: Material, xf: Transform3D, size: Vector3, r: float = 0.0, seg: int = 2) -> void:
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.999)
	var inner := h - Vector3(r, r, r)
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		var cu := _cuts(h[u], inner[u], r, seg)
		var cw := _cuts(h[w], inner[w], r, seg)
		for s in [-1.0, 1.0]:
			for i in cu.size() - 1:
				for j in cw.size() - 1:
					var pts: Array = []
					var nrm: Array = []
					for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
						var p := Vector3.ZERO
						p[axis] = s * h[axis]
						p[u] = cu[c[0]]
						p[w] = cw[c[1]]
						var nn := Vector3.ZERO
						nn[axis] = s
						if r > 0.0:
							var q := p.clamp(-inner, inner)
							nn = (p - q).normalized()
							p = q + nn * r
						pts.append(xf * p)
						nrm.append(xf.basis * nn)
					quad_n(mat, pts, nrm)

func _cuts(h: float, inner: float, r: float, seg: int) -> Array:
	if r <= 0.0:
		return [-h, h]
	var out: Array = []
	for i in seg + 1:
		out.append(-h + r * float(i) / seg)
	for i in seg + 1:
		out.append(inner + r * float(i) / seg)
	return out

## Cylinder / cone frustum along local Y, centred on the transform.
func cyl(mat: Material, xf: Transform3D, r0: float, r1: float, height: float, segs: int = 12, caps: bool = true) -> void:
	var h := height * 0.5
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p := [xf * (d0 * r0 + Vector3(0, -h, 0)), xf * (d1 * r0 + Vector3(0, -h, 0)),
			xf * (d1 * r1 + Vector3(0, h, 0)), xf * (d0 * r1 + Vector3(0, h, 0))]
		var n0 := (xf.basis * d0).normalized()
		var n1 := (xf.basis * d1).normalized()
		quad_n(mat, p, [n0, n1, n1, n0])
		if caps:
			var up := (xf.basis * Vector3.UP).normalized()
			tri(mat, xf * Vector3(0, h, 0), p[3], p[2], up, up, up)
			tri(mat, xf * Vector3(0, -h, 0), p[0], p[1], -up, -up, -up)

## Round tube following a polyline.
func tube(mat: Material, pts: Array, radius: float, sides: int = 6, closed: bool = false) -> void:
	var count := pts.size()
	if count < 2:
		return
	var rings: Array = []
	for i in count:
		var prev: Vector3 = pts[(i - 1 + count) % count] if (closed or i > 0) else pts[i]
		var next: Vector3 = pts[(i + 1) % count] if (closed or i < count - 1) else pts[i]
		var t := (next - prev).normalized()
		var ref := Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT
		var u := t.cross(ref).normalized()
		var w := t.cross(u).normalized()
		var ring: Array = []
		for s in sides:
			var a := TAU * s / sides
			ring.append(u * cos(a) + w * sin(a))
		rings.append(ring)
	var last := count if closed else count - 1
	for i in last:
		var j := (i + 1) % count
		for s in sides:
			var s1 := (s + 1) % sides
			var n := [rings[i][s], rings[i][s1], rings[j][s1], rings[j][s]]
			quad_n(mat, [pts[i] + n[0] * radius, pts[i] + n[1] * radius,
				pts[j] + n[2] * radius, pts[j] + n[3] * radius], n)

## Flat ring in the local XY plane, facing local +Z.
func ring(mat: Material, xf: Transform3D, r_in: float, r_out: float, segs: int = 32) -> void:
	var n := (xf.basis * Vector3.BACK).normalized()
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := Vector3(cos(a0), sin(a0), 0)
		var d1 := Vector3(cos(a1), sin(a1), 0)
		quad(mat, xf * (d0 * r_in), xf * (d1 * r_in), xf * (d1 * r_out), xf * (d0 * r_out), n)

func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for mat in _buckets:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _buckets[mat]["v"]
		arr[Mesh.ARRAY_NORMAL] = _buckets[mat]["n"]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(m.get_surface_count() - 1, mat)
	return m

func commit(parent: Node, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh()
	parent.add_child(mi)
	return mi
