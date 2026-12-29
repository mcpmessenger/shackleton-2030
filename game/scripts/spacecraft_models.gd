# Procedural Wave 2 exterior spacecraft & celestial body library (SpaceX style, zero logos).
# Strict FACTS.md fences:
# - HLS is WHITE in every scene: no black re-entry tiles, no flaps, no heat shield.
# - Unmarked vehicles across all scenes (zero SpaceX/NASA logos).
# - Earth reuses bundled NASA GIBS VIIRS texture with in-engine terminator (credit: "recent").
class_name SpacecraftModels
extends RefCounted

const EARTH_TEX_PATH := "res://textures/earth_viirs_recent.jpg"
const MOON_NORM_PATH := "res://textures/shackleton_lola_normals.png"


static func _make_mat(col: Color, rough: float = 0.50, metal: float = 0.08, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 24, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _build_ogive_nose(radius: float, height: float, mat: Material, segs: int = 24, rings: int = 7) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for r in range(rings + 1):
		var f := float(r) / float(rings) # 0 = base, 1 = apex
		var y := f * height
		var rad := radius * pow(cos(f * PI * 0.5), 0.72)
		if r == rings:
			rad = 0.05
		for s in range(segs + 1):
			var a := float(s) / float(segs) * TAU
			var ca := cos(a)
			var sa := sin(a)
			verts.append(Vector3(ca * rad, y, sa * rad))
			normals.append(Vector3(ca, 0.35 + 0.55 * f, sa).normalized())
	var stride := segs + 1
	for r in range(rings):
		for s in range(segs):
			var i0 := r * stride + s
			var i1 := i0 + 1
			var i2 := i0 + stride
			var i3 := i2 + 1
			indices.append(i0)
			indices.append(i2)
			indices.append(i1)
			indices.append(i1)
			indices.append(i2)
			indices.append(i3)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# 52.1 m tall x 9.0 m diameter pure WHITE Starship HLS (origin at aft skirt base y=0, nose at y=52.1)
static func build_hls_starship(legs_deployed: bool = false, add_plume: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "HLS_Starship"

	# 0.2.1: white hull = subtle-metal shader with the 1.83 m ring seams in the material
	var hull_col := Color(0.93, 0.94, 0.96)
	var m_white := VisualGrade.make_hull_material(hull_col, 0.36, 0.20, 20.25)
	var m_nose := VisualGrade.make_hull_material(hull_col, 0.36, 0.20, 40.5)
	var m_seam := _make_mat(Color(0.75, 0.78, 0.82), 0.44, 0.25)
	var m_dark := _make_mat(Color(0.09, 0.11, 0.14), 0.38, 0.55)
	var m_solar := _make_mat(Color(0.11, 0.15, 0.22), 0.24, 0.68)
	var m_metal := _make_mat(Color(0.52, 0.56, 0.62), 0.28, 0.86)
	var m_accent := _make_mat(Color(0.28, 0.50, 0.74), 0.34, 0.42)

	# Main cylindrical hull: y=0..40.5 m (diameter 9.0 m -> r=4.5 m)
	_add_cyl(root, 4.5, 4.5, 40.5, Vector3(0.0, 20.25, 0.0), m_white, 28)

	# Smooth white tangent-ogive nosecone: y=40.5..52.1 m (11.6 m)
	var nose := _build_ogive_nose(4.5, 11.6, m_nose, 28, 7)
	nose.position = Vector3(0.0, 40.5, 0.0)
	root.add_child(nose)

	# Forward androgynous docking collar at apex (y=52.1 m)
	_add_cyl(root, 0.92, 1.05, 0.55, Vector3(0.0, 52.05, 0.0), m_dark, 20)
	_add_cyl(root, 0.76, 0.76, 0.18, Vector3(0.0, 52.38, 0.0), m_accent, 20)

	# Subtle 1.83 m ring seams (characteristic Starship construction): 0.2.1 moves them into the
	# hull material (VisualGrade HULL shader) — same stations, 21 fewer draw calls per HLS.

	# Panoramic crew cabin window band (y=39.0..40.5 m) + warm subtle interior glow strip
	var m_win := _make_mat(Color(0.06, 0.09, 0.14), 0.12, 0.40)
	_add_cyl(root, 4.53, 4.53, 1.45, Vector3(0.0, 39.6, 0.0), m_win, 24)
	# 0.2.1: window band is emissive cabin light — barely there in full sun, glowing on the dark side
	var m_win_lit := _make_mat(Color(0.10, 0.12, 0.15), 0.18, 0.0)
	m_win_lit.emission_enabled = true
	m_win_lit.emission = Color(0.86, 0.91, 1.0)
	m_win_lit.emission_energy_multiplier = 1.15
	for i in range(10):
		var ang := deg_to_rad(-68.0 + float(i) * 15.0)
		_add_box(root, Vector3(0.42, 0.95, 0.12), Vector3(sin(ang) * 4.55, 39.6, cos(ang) * 4.55), m_win_lit, Vector3(0.0, rad_to_deg(ang), 0.0))

	# Solar array band below nose / cabin (y=34.0..36.1 m)
	_add_cyl(root, 4.535, 4.535, 2.05, Vector3(0.0, 35.05, 0.0), m_solar, 24)

	# Mid-body dark hot-gas landing thruster ring (y=26.0..27.7 m) with packs of 3 ports
	_add_cyl(root, 4.54, 4.54, 1.65, Vector3(0.0, 26.85, 0.0), m_dark, 24)
	for p in range(6):
		var pa := float(p) * TAU / 6.0
		for off: float in [-0.45, 0.0, 0.45]:
			var ang: float = pa + off * 0.10
			_add_cyl(root, 0.14, 0.22, 0.28, Vector3(sin(ang) * 4.58, 26.85, cos(ang) * 4.58), m_metal, 8, Vector3(90.0, rad_to_deg(ang), 0.0))

	# Exterior crew elevator track spine (+Z side)
	_add_box(root, Vector3(0.55, 31.5, 0.32), Vector3(0.0, 17.5, 4.56), m_seam)
	_add_box(root, Vector3(0.18, 31.5, 0.40), Vector3(0.0, 17.5, 4.62), m_dark)

	# Belly quick-disconnect propellant transfer collar (+X side for belly-to-belly docking)
	_add_cyl(root, 0.95, 1.15, 0.45, Vector3(4.56, 17.2, 0.0), m_dark, 18, Vector3(0.0, 0.0, -90.0))
	_add_cyl(root, 0.65, 0.65, 0.50, Vector3(4.65, 17.2, 0.0), m_accent, 18, Vector3(0.0, 0.0, -90.0))

	# Subtle frost band mesh placeholder (toggled/scaled in Beats 2 & 3 during transfer)
	var m_frost := _make_mat(Color(0.84, 0.93, 1.0), 0.72, 0.0)
	var frost := _add_cyl(root, 4.545, 4.545, 12.0, Vector3(0.0, 12.5, 0.0), m_frost, 24)
	frost.name = "FrostBand"
	frost.visible = false

	# Aft Raptor bay: 3 Sea-Level inner + 3 Vacuum outer bells inside aft skirt
	_add_cyl(root, 4.46, 4.46, 2.2, Vector3(0.0, 1.1, 0.0), m_dark, 24)
	for i in range(3):
		var a_sl := float(i) * TAU / 3.0
		_add_cyl(root, 0.38, 0.65, 2.2, Vector3(cos(a_sl) * 1.15, -0.4, sin(a_sl) * 1.15), m_metal, 12)
		var a_v := a_sl + PI / 3.0
		_add_cyl(root, 0.52, 1.15, 2.8, Vector3(cos(a_v) * 2.65, -0.6, sin(a_v) * 2.65), m_metal, 14)

	# Optional 4 landing legs (deployed for Mission Select / surface reference) + Deck 2 airlock blister (+Z)
	if legs_deployed:
		for i in range(4):
			var la := float(i) * TAU / 4.0 + PI * 0.25
			var dir := Vector3(cos(la), 0.0, sin(la))
			_add_box(root, Vector3(1.1, 5.2, 0.55), dir * 4.9 + Vector3(0.0, 2.0, 0.0), m_dark, Vector3(0.0, -rad_to_deg(la), -22.0))
			_add_cyl(root, 0.55, 0.68, 0.25, dir * 6.45 + Vector3(0.0, -0.5, 0.0), m_metal, 12)
		_build_airlock_blister(root, m_white, m_seam, m_metal, m_dark, m_accent)

	if add_plume:
		# 0.2.1: additive methalox plume glow + nozzle bloom sprite + flickering point light
		var m_plume := VisualGrade.make_plume_material(14.0, Color(0.92, 0.95, 1.0), Color(0.36, 0.52, 0.95), 1.5)
		var plume := _add_cyl(root, 2.8, 0.6, 28.0, Vector3(0.0, -15.5, 0.0), m_plume, 16)
		plume.name = "EnginePlume"
		VisualGrade.dress_plume(plume, 13.2, 9.0, Color(0.80, 0.86, 1.0), 26.0, 2.4)
		plume.visible = false

	return root


static func _build_airlock_blister(root: Node3D, m_white: Material, m_seam: Material, m_metal: Material, m_dark: Material, m_accent: Material) -> void:
	# Encloses Deck 2 airlock cylinder (r=1.30 at z=3.585 -> outer tip z=4.885, +0.385 m past r=4.5 m hull).
	# Deck 2 floor sits at y=33.20..35.65 in HLS_Starship local space (world y=35.0..37.45 with ship at y=1.8).
	var blister := Node3D.new()
	blister.name = "AirlockBlister"
	root.add_child(blister)

	# Hull-contact z = sqrt(4.50^2 - x^2) + 0.03 so the fairing meets the r=4.50 m cylinder cleanly without clipping
	var rings := [
		{"y": 32.05, "pts": [Vector2(-0.62, 4.55), Vector2(-0.52, 4.60), Vector2(-0.34, 4.66), Vector2(0.34, 4.66), Vector2(0.52, 4.60), Vector2(0.62, 4.55)]},
		{"y": 33.15, "pts": [Vector2(-1.55, 4.32), Vector2(-1.42, 4.48), Vector2(-0.92, 5.04), Vector2(0.92, 5.04), Vector2(1.42, 4.48), Vector2(1.55, 4.32)]},
		{"y": 35.70, "pts": [Vector2(-1.55, 4.32), Vector2(-1.42, 4.48), Vector2(-0.92, 5.04), Vector2(0.92, 5.04), Vector2(1.42, 4.48), Vector2(1.55, 4.32)]},
		{"y": 36.75, "pts": [Vector2(-0.72, 4.54), Vector2(-0.56, 4.60), Vector2(-0.38, 4.65), Vector2(0.38, 4.65), Vector2(0.56, 4.60), Vector2(0.72, 4.54)]},
	]
	# Frame the +Z blister face with open central doorway (x=-0.62..+0.62, y=33.20..35.08) so the real AirlockOuterHatch is visible and passable
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_i in range(rings.size() - 1):
		var y0 := float(rings[r_i]["y"])
		var y1 := float(rings[r_i + 1]["y"])
		var p0: Array = rings[r_i]["pts"]
		var p1: Array = rings[r_i + 1]["pts"]
		for k in range(p0.size() - 1):
			# Leave center span (k == 2, x=-0.92..+0.92) open on the middle ring (r_i == 1) for the outer hatch doorway
			if r_i == 1 and k == 2:
				continue
			var a := Vector3(p0[k].x, y0, p0[k].y)
			var b := Vector3(p0[k + 1].x, y0, p0[k + 1].y)
			var c := Vector3(p1[k + 1].x, y1, p1[k + 1].y)
			var d := Vector3(p1[k].x, y1, p1[k].y)
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
	var bot_p: Array = rings[0]["pts"]
	var yb := float(rings[0]["y"])
	for k in range(1, bot_p.size() - 1):
		st.add_vertex(Vector3(bot_p[0].x, yb, bot_p[0].y))
		st.add_vertex(Vector3(bot_p[k + 1].x, yb, bot_p[k + 1].y))
		st.add_vertex(Vector3(bot_p[k].x, yb, bot_p[k].y))
	var top_p: Array = rings[rings.size() - 1]["pts"]
	var yt := float(rings[rings.size() - 1]["y"])
	for k in range(1, top_p.size() - 1):
		st.add_vertex(Vector3(top_p[0].x, yt, top_p[0].y))
		st.add_vertex(Vector3(top_p[k].x, yt, top_p[k].y))
		st.add_vertex(Vector3(top_p[k + 1].x, yt, top_p[k + 1].y))
	st.generate_normals()
	var fairing_mi := MeshInstance3D.new()
	fairing_mi.name = "BlisterFairingShell"
	fairing_mi.mesh = st.commit()
	fairing_mi.material_override = m_white
	blister.add_child(fairing_mi)

	# White side cheeks & top lintel framing the doorway + metal collar trim (outer hatch door visible inside at z=4.52)
	_add_box(blister, Vector3(0.30, 2.55, 0.14), Vector3(-0.77, 34.425, 4.97), m_white)
	_add_box(blister, Vector3(0.30, 2.55, 0.14), Vector3(0.77, 34.425, 4.97), m_white)
	_add_box(blister, Vector3(1.24, 0.62, 0.14), Vector3(0.0, 35.39, 4.97), m_white)
	_add_box(blister, Vector3(0.12, 1.98, 0.16), Vector3(-0.62, 34.14, 4.98), m_metal)
	_add_box(blister, Vector3(0.12, 1.98, 0.16), Vector3(0.62, 34.14, 4.98), m_metal)
	_add_box(blister, Vector3(1.36, 0.12, 0.16), Vector3(0.0, 35.10, 4.98), m_metal)
	_add_box(blister, Vector3(1.36, 0.10, 0.16), Vector3(0.0, 33.18, 4.98), m_dark)
	_add_box(blister, Vector3(1.12, 0.06, 0.06), Vector3(0.0, 35.22, 5.04), m_accent)


# 72.3 m x 9.0 m Super Heavy booster (stainless steel, grid fins, slatted hot-stage interstage, 33 Raptors)
static func build_super_heavy_booster() -> Node3D:
	var root := Node3D.new()
	root.name = "SuperHeavy_Booster"
	var m_steel := VisualGrade.make_hull_material(Color(0.68, 0.71, 0.76), 0.34, 0.70, 35.25)
	var m_dark := _make_mat(Color(0.11, 0.13, 0.16), 0.50, 0.55)
	var m_plume := VisualGrade.make_plume_material(22.0, Color(1.0, 0.86, 0.62), Color(1.0, 0.55, 0.24), 1.6)

	_add_cyl(root, 4.5, 4.5, 70.5, Vector3(0.0, 35.25, 0.0), m_steel, 28)

	# Slatted hot-staging interstage ring (y=70.5..72.3 m)
	_add_cyl(root, 4.54, 4.54, 0.35, Vector3(0.0, 72.15, 0.0), m_dark, 24)
	_add_cyl(root, 4.54, 4.54, 0.35, Vector3(0.0, 70.65, 0.0), m_dark, 24)
	for i in range(16):
		var a := float(i) * TAU / 16.0
		_add_box(root, Vector3(0.28, 1.35, 0.25), Vector3(cos(a) * 4.46, 71.4, sin(a) * 4.46), m_dark, Vector3(0.0, -rad_to_deg(a), 0.0))

	# 4 titanium grid fins near top of booster
	for i in range(4):
		var a := float(i) * TAU / 4.0 + PI * 0.25
		_add_box(root, Vector3(2.4, 0.45, 1.7), Vector3(cos(a) * 5.6, 66.8, sin(a) * 5.6), m_dark, Vector3(0.0, -rad_to_deg(a), 0.0))

	# Base engine skirt + plume node
	_add_cyl(root, 4.45, 4.45, 2.2, Vector3(0.0, 1.1, 0.0), m_dark, 24)
	var plume := _add_cyl(root, 4.2, 1.4, 44.0, Vector3(0.0, -22.0, 0.0), m_plume, 18)
	plume.name = "BoosterPlume"
	VisualGrade.dress_plume(plume, 21.0, 16.0, Color(1.0, 0.78, 0.50), 40.0, 3.0)
	plume.visible = false
	return root


# 58.0 m x 9.0 m Propellant Depot Starship (white cryo hull, MLI sunshield bands, belly QD collar)
static func build_depot_starship() -> Node3D:
	var root := Node3D.new()
	root.name = "Depot_Starship"
	var m_white := VisualGrade.make_hull_material(Color(0.90, 0.92, 0.95), 0.38, 0.20, 23.25)
	var m_nose := VisualGrade.make_hull_material(Color(0.90, 0.92, 0.95), 0.38, 0.20, 46.5)
	var m_mli := _make_mat(Color(0.76, 0.79, 0.84), 0.30, 0.60)
	var m_dark := _make_mat(Color(0.10, 0.13, 0.17), 0.45, 0.40)
	var m_accent := _make_mat(Color(0.28, 0.50, 0.74), 0.38, 0.35)

	_add_cyl(root, 4.5, 4.5, 46.5, Vector3(0.0, 23.25, 0.0), m_white, 28)
	var nose := _build_ogive_nose(4.5, 11.5, m_nose, 28, 7)
	nose.position = Vector3(0.0, 46.5, 0.0)
	root.add_child(nose)

	# Cryo MLI sunshield bands
	for by in [10.0, 22.0, 34.0]:
		_add_cyl(root, 4.55, 4.55, 2.4, Vector3(0.0, by, 0.0), m_mli, 24)

	# Belly quick-disconnect transfer port (+X side) + docking alignment guide rails
	_add_cyl(root, 1.05, 1.25, 0.55, Vector3(4.58, 17.2, 0.0), m_dark, 18, Vector3(0.0, 0.0, -90.0))
	_add_cyl(root, 0.72, 0.72, 0.62, Vector3(4.68, 17.2, 0.0), m_accent, 18, Vector3(0.0, 0.0, -90.0))
	_add_box(root, Vector3(0.32, 8.5, 0.25), Vector3(4.62, 17.2, 1.85), m_dark)
	_add_box(root, Vector3(0.32, 8.5, 0.25), Vector3(4.62, 17.2, -1.85), m_dark)

	# Aft solar wings
	var m_solar := _make_mat(Color(0.11, 0.16, 0.25), 0.25, 0.68)
	_add_box(root, Vector3(0.16, 3.6, 13.0), Vector3(0.0, 4.8, 10.8), m_solar)
	_add_box(root, Vector3(0.16, 3.6, 13.0), Vector3(0.0, 4.8, -10.8), m_solar)
	return root


static func build_tanker_starship() -> Node3D:
	var root := Node3D.new()
	root.name = "Tanker_Starship"
	var m_hull := VisualGrade.make_hull_material(Color(0.76, 0.79, 0.83), 0.38, 0.45, 20.25)
	var m_hull_nose := VisualGrade.make_hull_material(Color(0.76, 0.79, 0.83), 0.38, 0.45, 40.5)
	_add_cyl(root, 4.5, 4.5, 40.5, Vector3(0.0, 20.25, 0.0), m_hull, 20)
	var nose := _build_ogive_nose(4.5, 11.5, m_hull_nose, 20, 5)
	nose.position = Vector3(0.0, 40.5, 0.0)
	root.add_child(nose)
	return root


# 5.0 m dia Orion Crew + Service Module (nose docking ring at +Y y=6.0 m)
static func build_orion_exterior() -> Node3D:
	var root := Node3D.new()
	root.name = "Orion_Spacecraft"
	var m_white := _make_mat(Color(0.90, 0.91, 0.93), 0.38, 0.26)
	var m_metal := _make_mat(Color(0.58, 0.62, 0.68), 0.32, 0.76)
	var m_dark := _make_mat(Color(0.12, 0.15, 0.19), 0.48, 0.40)
	var m_solar := _make_mat(Color(0.10, 0.17, 0.28), 0.24, 0.65)

	# Service module (cylindrical)
	_add_cyl(root, 2.30, 2.30, 2.60, Vector3(0.0, 1.30, 0.0), m_metal, 24)
	_add_cyl(root, 0.65, 1.15, 1.15, Vector3(0.0, -0.55, 0.0), m_dark, 16)
	# Crew module (conical gumdrop)
	_add_cyl(root, 1.05, 2.50, 3.15, Vector3(0.0, 4.18, 0.0), m_white, 24)
	# NASA Docking System forward collar
	_add_cyl(root, 0.88, 0.95, 0.55, Vector3(0.0, 5.95, 0.0), m_dark, 20)
	# 4 X-wing solar arrays
	for i in range(4):
		var a := float(i) * TAU / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		_add_box(root, Vector3(6.8, 0.10, 1.55), dir * 5.6 + Vector3(0.0, 1.45, 0.0), m_solar, Vector3(0.0, -rad_to_deg(a), 0.0))
	return root


static func build_earth_sphere(radius: float, sun_dir: Vector3) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 40
	sphere.rings = 20

	var tex := ResourceLoader.load(EARTH_TEX_PATH) as Texture2D
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D earth_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(-0.78, 0.24, 0.58);
varying vec3 v_world_normal;
varying vec3 v_world_pos;
void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 l = normalize(sun_dir);
	vec3 tex_col = texture(earth_tex, UV).rgb;
	float ndl = dot(n, l);
	float day = smoothstep(-0.20, 0.32, ndl);
	float lit = day * (0.30 + 0.98 * max(ndl, 0.0));
	float dusk = day * (1.0 - smoothstep(0.0, 0.30, ndl));
	float fres = pow(1.0 - max(dot(n, v), 0.0), 3.0);
	vec3 atmo = vec3(0.29, 0.52, 0.75) * fres * (0.15 + 0.85 * day) * 0.75;
	ALBEDO = tex_col * lit * (1.0 + vec3(0.10, 0.02, -0.06) * dusk) + atmo;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("earth_tex", tex)
	mat.set_shader_parameter("sun_dir", sun_dir.normalized())

	var mi := MeshInstance3D.new()
	mi.name = "EarthViirs"
	mi.mesh = sphere
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation_degrees = Vector3(0.0, 198.0, 0.0)
	# 0.2.1: thin fresnel atmosphere shell (muted blue accent family)
	mi.add_child(VisualGrade.make_atmosphere_shell(radius * 1.02, sun_dir, 0.75))
	return mi


static func build_moon_sphere(radius: float, sun_dir: Vector3) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 36
	sphere.rings = 18

	var norm_tex := ResourceLoader.load(MOON_NORM_PATH) as Texture2D
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D lola_map : filter_linear, repeat_enable;
uniform vec3 sun_dir = vec3(-0.78, 0.24, 0.58);
varying vec3 v_world_normal;
void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 l = normalize(sun_dir);
	vec4 m = texture(lola_map, UV * vec2(2.0, 1.0));
	float crater_shade = mix(0.38, 0.95, m.a) * mix(0.42, 1.18, m.b);
	float ndl = max(dot(n, l), 0.0);
	float lit = pow(ndl, 0.78) * 1.22 + 0.010;
	ALBEDO = vec3(0.84, 0.86, 0.90) * crater_shade * lit;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lola_map", norm_tex)
	mat.set_shader_parameter("sun_dir", sun_dir.normalized())

	var mi := MeshInstance3D.new()
	mi.name = "MoonSphere"
	mi.mesh = sphere
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func build_starfield(count: int = 320, min_dist: float = 1600.0, max_dist: float = 2100.0, seed_val: int = 203005) -> MultiMeshInstance3D:
	var dot := BoxMesh.new()
	dot.size = Vector3(2.8, 2.8, 2.8)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	dot.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = dot
	mm.instance_count = count

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for i in range(count):
		var yaw := rng.randf_range(-PI, PI)
		var pitch := rng.randf_range(-0.95, 1.15)
		var dist := rng.randf_range(min_dist, max_dist)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var s := rng.randf_range(0.55, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), dir * dist))
		var b := rng.randf_range(0.50, 1.0)
		mm.set_instance_color(i, Color(b * 0.94, b * 0.96, b))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Starfield"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
