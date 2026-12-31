class_name HlsShellKit
extends RefCounted

## Procedural official-HLS round geometry builders for Part 5 (0.14.0):
## - Round 4.22m deck discs (with optional rectangular shaft cutout)
## - Curved hull-arc wall segments & 13 m3 cylindrical airlock vessel
## - Rounded-corner-rectangle hatch flange frames & hinged door leaves


static func make_round_disc(radius: float, height: float, segs: int, mat: Material) -> Dictionary:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tris := segs * 4
	return {"mesh": mi, "tris": tris}


static func make_round_disc_with_hole(radius: float, height: float, segs: int, hx: float, hz_min: float, hz_max: float, mat: Material) -> Dictionary:
	# Builds a circular slab of radius `radius` centered at (0, 0) with a rectangular cutout
	# [-hx..hx] x [hz_min..hz_max] by projecting rays from the hole center (0, hz_mid).
	var hz_mid := 0.5 * (hz_min + hz_max)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	var y_top := 0.0
	var y_bot := -height

	var outer_pts: Array[Vector2] = []
	var inner_pts: Array[Vector2] = []
	for i in range(segs):
		var a := float(i) / float(segs) * TAU
		var dir := Vector2(cos(a), sin(a))
		# Ray from (0, hz_mid) to circle r = radius: |O + t*dir|^2 = R^2
		var ox := 0.0
		var oz := hz_mid
		var b_coef := 2.0 * (ox * dir.x + oz * dir.y)
		var c_coef := ox * ox + oz * oz - radius * radius
		var disc := maxf(0.0, b_coef * b_coef - 4.0 * c_coef)
		var t_out := (-b_coef + sqrt(disc)) * 0.5
		outer_pts.append(Vector2(ox + t_out * dir.x, oz + t_out * dir.y))

		# Ray from (0, hz_mid) to inner rectangle [-hx..hx] x [hz_min..hz_max]
		var tx := INF if absf(dir.x) < 1e-5 else (hx / absf(dir.x))
		var half_z := 0.5 * (hz_max - hz_min)
		var tz := INF if absf(dir.y) < 1e-5 else (half_z / absf(dir.y))
		var t_in := minf(tx, tz)
		inner_pts.append(Vector2(ox + t_in * dir.x, oz + t_in * dir.y))

	for i in range(segs):
		var j := (i + 1) % segs
		var o0 := outer_pts[i]
		var o1 := outer_pts[j]
		var n0 := inner_pts[i]
		var n1 := inner_pts[j]

		# Top face (normal +Y)
		var base := verts.size()
		verts.append(Vector3(n0.x, y_top, n0.y))
		verts.append(Vector3(o0.x, y_top, o0.y))
		verts.append(Vector3(o1.x, y_top, o1.y))
		verts.append(Vector3(n1.x, y_top, n1.y))
		for _k in range(4):
			norms.append(Vector3.UP)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

		# Bottom face (normal -Y)
		base = verts.size()
		verts.append(Vector3(n0.x, y_bot, n0.y))
		verts.append(Vector3(n1.x, y_bot, n1.y))
		verts.append(Vector3(o1.x, y_bot, o1.y))
		verts.append(Vector3(o0.x, y_bot, o0.y))
		for _k in range(4):
			norms.append(Vector3.DOWN)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

		# Outer rim
		var onorm := Vector3(o0.x + o1.x, 0.0, o0.y + o1.y).normalized()
		base = verts.size()
		verts.append(Vector3(o0.x, y_top, o0.y))
		verts.append(Vector3(o0.x, y_bot, o0.y))
		verts.append(Vector3(o1.x, y_bot, o1.y))
		verts.append(Vector3(o1.x, y_top, o1.y))
		for _k in range(4):
			norms.append(onorm)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

		# Inner shaft rim
		var inorm := Vector3(-(n0.x + n1.x), 0.0, -(n0.y + n1.y - 2.0 * hz_mid)).normalized()
		base = verts.size()
		verts.append(Vector3(n0.x, y_top, n0.y))
		verts.append(Vector3(n1.x, y_top, n1.y))
		verts.append(Vector3(n1.x, y_bot, n1.y))
		verts.append(Vector3(n0.x, y_bot, n0.y))
		for _k in range(4):
			norms.append(inorm)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"mesh": mi, "tris": indices.size() / 3}


static func make_arc_wall(radius: float, height: float, thickness: float, ang_start_deg: float, ang_end_deg: float, segs: int, mat: Material) -> Dictionary:
	# Curved cylindrical wall arc around Y axis; angle 0 = +Z, +90 = +X.
	var r_in := radius
	var r_out := radius + thickness
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	var a0 := deg_to_rad(ang_start_deg)
	var a1 := deg_to_rad(ang_end_deg)
	for i in range(segs):
		var u0 := lerpf(a0, a1, float(i) / float(segs))
		var u1 := lerpf(a0, a1, float(i + 1) / float(segs))
		var d0 := Vector2(sin(u0), cos(u0))
		var d1 := Vector2(sin(u1), cos(u1))
		var in_n := Vector3(-(d0.x + d1.x), 0.0, -(d0.y + d1.y)).normalized()
		var out_n := -in_n

		# Inner face
		var base := verts.size()
		verts.append(Vector3(d0.x * r_in, 0.0, d0.y * r_in))
		verts.append(Vector3(d1.x * r_in, 0.0, d1.y * r_in))
		verts.append(Vector3(d1.x * r_in, height, d1.y * r_in))
		verts.append(Vector3(d0.x * r_in, height, d0.y * r_in))
		for _k in range(4):
			norms.append(in_n)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

		# Outer face
		base = verts.size()
		verts.append(Vector3(d0.x * r_out, 0.0, d0.y * r_out))
		verts.append(Vector3(d0.x * r_out, height, d0.y * r_out))
		verts.append(Vector3(d1.x * r_out, height, d1.y * r_out))
		verts.append(Vector3(d1.x * r_out, 0.0, d1.y * r_out))
		for _k in range(4):
			norms.append(out_n)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

		# Top cap
		base = verts.size()
		verts.append(Vector3(d0.x * r_in, height, d0.y * r_in))
		verts.append(Vector3(d1.x * r_in, height, d1.y * r_in))
		verts.append(Vector3(d1.x * r_out, height, d1.y * r_out))
		verts.append(Vector3(d0.x * r_out, height, d0.y * r_out))
		for _k in range(4):
			norms.append(Vector3.UP)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	if absf(ang_end_deg - ang_start_deg) < 359.9:
		var sgn := 1.0 if a1 >= a0 else -1.0
		var d_s := Vector2(sin(a0), cos(a0))
		var n_s := Vector3(-d_s.y, 0.0, d_s.x) * sgn
		var b_s := verts.size()
		verts.append(Vector3(d_s.x * r_in, 0.0, d_s.y * r_in))
		verts.append(Vector3(d_s.x * r_in, height, d_s.y * r_in))
		verts.append(Vector3(d_s.x * r_out, height, d_s.y * r_out))
		verts.append(Vector3(d_s.x * r_out, 0.0, d_s.y * r_out))
		for _k in range(4):
			norms.append(n_s)
		if sgn > 0.0:
			indices.append_array([b_s, b_s + 2, b_s + 1, b_s, b_s + 3, b_s + 2])
		else:
			indices.append_array([b_s, b_s + 1, b_s + 2, b_s, b_s + 2, b_s + 3])

		var d_e := Vector2(sin(a1), cos(a1))
		var n_e := Vector3(d_e.y, 0.0, -d_e.x) * sgn
		var b_e := verts.size()
		verts.append(Vector3(d_e.x * r_in, 0.0, d_e.y * r_in))
		verts.append(Vector3(d_e.x * r_in, height, d_e.y * r_in))
		verts.append(Vector3(d_e.x * r_out, height, d_e.y * r_out))
		verts.append(Vector3(d_e.x * r_out, 0.0, d_e.y * r_out))
		for _k in range(4):
			norms.append(n_e)
		if sgn > 0.0:
			indices.append_array([b_e, b_e + 1, b_e + 2, b_e, b_e + 2, b_e + 3])
		else:
			indices.append_array([b_e, b_e + 2, b_e + 1, b_e, b_e + 3, b_e + 2])

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"mesh": mi, "tris": indices.size() / 3}


static func make_rounded_rect_hatch(w: float, h: float, corner_r: float, depth: float, flange_mat: Material, door_mat: Material) -> Dictionary:
	# Builds a rounded-corner-rectangle bolted flange frame + hinged rounded-corner-rectangle door leaf.
	var root := Node3D.new()
	var cr := minf(corner_r, minf(w, h) * 0.35)
	var hw := w * 0.5
	var hh := h * 0.5
	var rim := 0.08
	var tris := 0

	# Build rounded-rect perimeter points (counter-clockwise in XY)
	var inner_pts: Array[Vector2] = []
	var outer_pts: Array[Vector2] = []
	var c_segs := 4
	var corners := [
		[Vector2(hw - cr, hh - cr), 0.0],
		[Vector2(-hw + cr, hh - cr), PI * 0.5],
		[Vector2(-hw + cr, -hh + cr), PI],
		[Vector2(hw - cr, -hh + cr), PI * 1.5],
	]
	for c in corners:
		var ctr: Vector2 = c[0]
		var a0: float = c[1]
		for si in range(c_segs + 1):
			var a := a0 + (float(si) / float(c_segs)) * (PI * 0.5)
			var dir := Vector2(cos(a), sin(a))
			inner_pts.append(ctr + dir * cr)
			outer_pts.append(ctr + dir * (cr + rim))

	# Flange frame ArrayMesh
	var f_verts := PackedVector3Array()
	var f_norms := PackedVector3Array()
	var f_idx := PackedInt32Array()
	var n_pts := inner_pts.size()
	var hz := depth * 0.5
	for i in range(n_pts):
		var j := (i + 1) % n_pts
		var i0 := inner_pts[i]
		var i1 := inner_pts[j]
		var o0 := outer_pts[i]
		var o1 := outer_pts[j]
		for z_face in [hz, -hz]:
			var fn := Vector3(0.0, 0.0, 1.0 if z_face > 0.0 else -1.0)
			var base := f_verts.size()
			if z_face > 0.0:
				f_verts.append(Vector3(i0.x, i0.y, z_face))
				f_verts.append(Vector3(o0.x, o0.y, z_face))
				f_verts.append(Vector3(o1.x, o1.y, z_face))
				f_verts.append(Vector3(i1.x, i1.y, z_face))
			else:
				f_verts.append(Vector3(i0.x, i0.y, z_face))
				f_verts.append(Vector3(i1.x, i1.y, z_face))
				f_verts.append(Vector3(o1.x, o1.y, z_face))
				f_verts.append(Vector3(o0.x, o0.y, z_face))
			for _k in range(4):
				f_norms.append(fn)
			f_idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		# Inner opening rim
		var in_n := Vector3(-(i0.x + i1.x), -(i0.y + i1.y), 0.0).normalized()
		var b2 := f_verts.size()
		f_verts.append(Vector3(i0.x, i0.y, hz))
		f_verts.append(Vector3(i1.x, i1.y, hz))
		f_verts.append(Vector3(i1.x, i1.y, -hz))
		f_verts.append(Vector3(i0.x, i0.y, -hz))
		for _k in range(4):
			f_norms.append(in_n)
		f_idx.append_array([b2, b2 + 1, b2 + 2, b2, b2 + 2, b2 + 3])

	var farr := []
	farr.resize(Mesh.ARRAY_MAX)
	farr[Mesh.ARRAY_VERTEX] = f_verts
	farr[Mesh.ARRAY_NORMAL] = f_norms
	farr[Mesh.ARRAY_INDEX] = f_idx
	var fam := ArrayMesh.new()
	fam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, farr)
	var fmi := MeshInstance3D.new()
	fmi.name = "RoundedHatchFlange"
	fmi.mesh = fam
	fmi.material_override = flange_mat
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fmi)
	tris += f_idx.size() / 3

	# Hinged rounded-corner-rectangle door leaf
	var pivot := Node3D.new()
	pivot.name = "RoundedHatchDoorPivot"
	pivot.position = Vector3(-hw, 0.0, 0.0)
	root.add_child(pivot)

	var d_verts := PackedVector3Array()
	var d_norms := PackedVector3Array()
	var d_idx := PackedInt32Array()
	var dz := depth * 0.35
	for i in range(n_pts):
		var j := (i + 1) % n_pts
		var p0 := inner_pts[i] + Vector2(hw, 0.0)
		var p1 := inner_pts[j] + Vector2(hw, 0.0)
		var ctr_pt := Vector2(hw, 0.0)
		for z_face in [dz, -dz]:
			var dn := Vector3(0.0, 0.0, 1.0 if z_face > 0.0 else -1.0)
			var base := d_verts.size()
			d_verts.append(Vector3(ctr_pt.x, ctr_pt.y, z_face))
			if z_face > 0.0:
				d_verts.append(Vector3(p0.x, p0.y, z_face))
				d_verts.append(Vector3(p1.x, p1.y, z_face))
			else:
				d_verts.append(Vector3(p1.x, p1.y, z_face))
				d_verts.append(Vector3(p0.x, p0.y, z_face))
			for _k in range(3):
				d_norms.append(dn)
			d_idx.append_array([base, base + 1, base + 2])

	var darr := []
	darr.resize(Mesh.ARRAY_MAX)
	darr[Mesh.ARRAY_VERTEX] = d_verts
	darr[Mesh.ARRAY_NORMAL] = d_norms
	darr[Mesh.ARRAY_INDEX] = d_idx
	var dam := ArrayMesh.new()
	dam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, darr)
	var dmi := MeshInstance3D.new()
	dmi.name = "RoundedHatchDoorLeaf"
	dmi.mesh = dam
	dmi.material_override = door_mat
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(dmi)
	tris += d_idx.size() / 3

	return {"root": root, "door_pivot": pivot, "tris": tris}
