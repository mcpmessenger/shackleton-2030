# Procedural one-deck HLS crew cabin placeholder (Wave 1, ANCHORS.md visual language).
# White matte-satin structural surfaces, hard clean lighting, zero logos or markings.
# True scale: 1 unit = 1 metre. Radius 3.90 m (7.8 m usable diameter inside 9 m hull),
# ceiling height 4.20 m — deliberately vast after the 9 m^3 Orion capsule.
class_name CabinBuilder
extends Node3D

const CABIN_RADIUS := 3.90
const CABIN_HEIGHT := 4.20
const SEGMENTS := 24
const WINDOW_Y_LOW := 1.15
const WINDOW_Y_HIGH := 2.85
const WINDOW_HALF_DEG := 45.0   # 6 forward bays spanning -45..+45 deg around -Z
const WALL_THICKNESS := 0.24

var registry: HandrailRegistry
var seat_keepouts: Array[Dictionary] = []
var fixture_colliders: Array[Dictionary] = []
var seat_anchors: Dictionary = {}
var window_center_world := Vector3(0.0, 2.00, -CABIN_RADIUS)
var belt_tri_count: int = 0

var _belt_root: Node3D = null
var _belt_left: MeshInstance3D = null
var _belt_right: MeshInstance3D = null
var _belt_lap: MeshInstance3D = null
var _buckle_node: Node3D = null
var _buckle_latch_mat: StandardMaterial3D = null
var _belt_roots: Dictionary = {}
var _buckle_nodes: Dictionary = {}
var _belt_parts: Dictionary = {}
var _floor_hatch_pivot: Node3D = null
var _floor_hatch_open := false
var shaft_collar_height: float = 2.40
var floor_hatch_label_text: String = "DECK 1 BERTHS"
var use_exterior_viewport_wall: bool = false
var _cabin_shader_mats: Array[ShaderMaterial] = []

# Shared materials (placeholder PBR tuned for GL Compatibility / ANGLE)
var _mat_white: Material
var _mat_white_soft: Material
var _mat_seam: StandardMaterial3D
var _mat_dark_trim: StandardMaterial3D
var _mat_deck: Material
var _mat_seat_pad: StandardMaterial3D
var _mat_rail: StandardMaterial3D
var _mat_rail_hover: StandardMaterial3D
var _mat_accent: StandardMaterial3D
var _mat_light_strip: StandardMaterial3D
var _mat_metal: StandardMaterial3D


func build(handrail_registry: HandrailRegistry) -> void:
	registry = handrail_registry
	registry.cabin_radius = CABIN_RADIUS
	registry.cabin_height = CABIN_HEIGHT
	registry.hatch_z_surface = 3.55

	_init_materials()
	_build_hull_and_window()
	_build_deck_and_ceiling()
	_build_handrails()
	_build_stowage_lockers()
	_build_crew_seats()
	_build_orion_hatch()
	_build_lighting()
	_disable_shadows_recursive(self)


# Visual Pass (0.2.1): the window sun casts one shadow map. Hull, window bay and the
# fixtures it should rake across (rails, lockers, seats, hatch) cast; the deck/ceiling
# inlays and light strips do not (they only receive), which keeps the caster pass small.
const SHADOW_CASTER_GROUPS := ["HullShell", "PanoramicWindowBay", "Handrails", "StowageLockers", "CrewSeats", "OrionDockingHatch"]


func _disable_shadows_recursive(node: Node, casting: bool = false) -> void:
	for child in node.get_children():
		var child_casting := casting or SHADOW_CASTER_GROUPS.has(String(child.name))
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if not child_casting or mi.material_override == _mat_light_strip or mi.name == "RoofCap" or mi.name == "DeckSlab":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_disable_shadows_recursive(child, child_casting)


# Visual Pass (0.2.1): off-white cabin surface with gentle roughness variation and
# cheap baked-gradient AO (soft darkening at panel seams, 1.83 m ring seams and the
# wall/deck/ceiling corners). World-space only — no textures, no post chain.
const CABIN_SURFACE_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.92, 0.935, 0.955);
uniform float rough = 0.56;
uniform float metal = 0.04;
uniform float cabin_radius = 3.90;
uniform float cabin_height = 4.20;
uniform float cabin_y_offset = 0.0;
uniform sampler2D surface_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float has_surface_tex = 0.0;
uniform float tex_scale = 0.55;

varying vec3 v_wp;

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(v_wp.xz);
	float wall_w = smoothstep(3.55, 3.85, r);
	float ao = 1.0;
	// wall/deck/ceiling corner occlusion (distance to the nearest interior corner edge)
	float local_y = v_wp.y - cabin_y_offset;
	float dv = min(local_y, cabin_height - local_y);
	float dc = length(vec2(max(cabin_radius - r, 0.0), max(dv, 0.0)));
	ao *= mix(0.70, 1.0, smoothstep(0.0, 0.75, dc));
	// 1.83 m stacked-ring seams
	float dr = min(abs(v_wp.y - 1.83), abs(v_wp.y - 3.66));
	ao *= mix(1.0, mix(0.82, 1.0, smoothstep(0.0, 0.20, dr)), wall_w);
	// vertical panel seams every 15 deg
	float stp = 6.2831853 / 24.0;
	float fa = fract(atan(v_wp.x, -v_wp.z) / stp);
	float ds = min(fa, 1.0 - fa) * stp * r;
	ao *= mix(1.0, mix(0.86, 1.0, smoothstep(0.0, 0.14, ds)), wall_w);
	// gentle panel-scale roughness / tone variation
	float n = noise2(v_wp.xz * 1.6 + vec2(local_y * 1.1, -local_y * 0.7));
	float n2 = noise2(vec2(v_wp.z, local_y) * 4.3 + v_wp.x);
	vec3 tex_col = vec3(1.0);
	if (has_surface_tex > 0.5) {
		vec2 uv_floor = v_wp.xz * tex_scale;
		vec2 uv_wall = vec2(atan(v_wp.x, -v_wp.z) * 2.5, local_y * tex_scale);
		tex_col = mix(texture(surface_tex, uv_floor).rgb, texture(surface_tex, uv_wall).rgb, wall_w);
	}
	ALBEDO = base_color * ao * (0.985 + 0.03 * n) * mix(vec3(1.0), tex_col, 0.72);
	ROUGHNESS = clamp(rough + (n - 0.5) * 0.18 + (n2 - 0.5) * 0.06, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = 0.42;
}
"""


var _cabin_surface_shader: Shader


func _make_cabin_surface(col: Color, rough: float, metal: float, tex_path: String = "", tex_scale_val: float = 0.55) -> ShaderMaterial:
	if _cabin_surface_shader == null:
		_cabin_surface_shader = Shader.new()
		_cabin_surface_shader.code = CABIN_SURFACE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _cabin_surface_shader
	m.set_shader_parameter("base_color", Color(col.r, col.g, col.b))
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("cabin_radius", CABIN_RADIUS)
	m.set_shader_parameter("cabin_height", CABIN_HEIGHT)
	m.set_shader_parameter("cabin_y_offset", 0.0)
	m.set_shader_parameter("tex_scale", tex_scale_val)
	if not tex_path.is_empty():
		var stex := ResourceLoader.load(tex_path) as Texture2D
		if stex != null:
			m.set_shader_parameter("surface_tex", stex)
			m.set_shader_parameter("has_surface_tex", 1.0)
	_cabin_shader_mats.append(m)
	return m


func _init_materials() -> void:
	_mat_white = _make_cabin_surface(Color(0.94, 0.915, 0.885), 0.58, 0.04, "res://assets/textures/interior_wall_albedo.png", 0.48)
	_mat_white_soft = _make_cabin_surface(Color(0.87, 0.85, 0.83), 0.64, 0.06, "res://assets/textures/interior_wall_albedo.png", 0.48)

	_mat_seam = StandardMaterial3D.new()
	_mat_seam.albedo_color = Color(0.66, 0.70, 0.75)
	_mat_seam.roughness = 0.52
	_mat_seam.metallic = 0.25

	_mat_dark_trim = StandardMaterial3D.new()
	_mat_dark_trim.albedo_color = Color(0.11, 0.13, 0.16)
	_mat_dark_trim.roughness = 0.40   # graphite with a slight metallic edge (0.2.1)
	_mat_dark_trim.metallic = 0.58
	_mat_dark_trim.metallic_specular = 0.6

	_mat_deck = _make_cabin_surface(Color(0.81, 0.83, 0.86), 0.62, 0.14, "res://assets/textures/floor_tread_albedo.png", 0.72)

	_mat_seat_pad = StandardMaterial3D.new()
	_mat_seat_pad.albedo_color = Color(0.16, 0.18, 0.22)
	_mat_seat_pad.roughness = 0.86
	_mat_seat_pad.metallic = 0.0

	_mat_rail = StandardMaterial3D.new()
	_mat_rail.albedo_color = Color(0.78, 0.82, 0.87)
	_mat_rail.roughness = 0.32
	_mat_rail.metallic = 0.50   # 0.2.1: keeps body in shadow now the omni fills are gone

	_mat_rail_hover = StandardMaterial3D.new()
	_mat_rail_hover.albedo_color = Color(0.66, 0.82, 0.96)
	_mat_rail_hover.roughness = 0.25
	_mat_rail_hover.metallic = 0.60
	_mat_rail_hover.emission_enabled = true
	_mat_rail_hover.emission = Color(0.30, 0.56, 0.84)
	_mat_rail_hover.emission_energy_multiplier = 0.95

	_mat_accent = StandardMaterial3D.new()
	_mat_accent.albedo_color = Color(0.29, 0.52, 0.75)
	_mat_accent.roughness = 0.40
	_mat_accent.metallic = 0.35

	_mat_light_strip = StandardMaterial3D.new()
	_mat_light_strip.albedo_color = Color(0.97, 0.985, 1.0)
	_mat_light_strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_metal = StandardMaterial3D.new()
	_mat_metal.albedo_color = Color(0.56, 0.60, 0.66)
	_mat_metal.roughness = 0.34
	_mat_metal.metallic = 0.82


func _add_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = ""
) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not node_name.is_empty():
		mi.name = node_name
	parent.add_child(mi)
	return mi


func _add_cyl(
	parent: Node3D,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	radial_segments: int = 20,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = ""
) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = radial_segments
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not node_name.is_empty():
		mi.name = node_name
	parent.add_child(mi)
	return mi


func _build_hull_and_window() -> void:
	var hull := Node3D.new()
	hull.name = "HullShell"
	add_child(hull)

	var win_bay := Node3D.new()
	win_bay.name = "PanoramicWindowBay"
	add_child(win_bay)

	var step_rad := TAU / float(SEGMENTS)
	var half_span := step_rad * 0.5
	var panel_w := 2.0 * (CABIN_RADIUS + WALL_THICKNESS * 0.5) * tan(half_span) + 0.04
	var mid_r := CABIN_RADIUS + WALL_THICKNESS * 0.5

	for i in range(SEGMENTS):
		# Angle 0 points along -Z; positive angle sweeps toward +X.
		var ang := (float(i) + 0.5) * step_rad - PI
		var ang_deg := rad_to_deg(ang)
		var is_window := (not use_exterior_viewport_wall) and absf(ang_deg) < WINDOW_HALF_DEG - 0.1
		var is_pkg_viewport := use_exterior_viewport_wall and absf(ang_deg) > 140.0
		var nx := sin(ang)
		var nz := -cos(ang)
		var rot := Vector3(0.0, -ang_deg, 0.0)

		if is_pkg_viewport:
			# Package ViewportInner owns y=0.70..2.60 relative to FLOAT_CABIN_Y (41.50..43.40); keep only skirt + header
			_add_box(hull, Vector3(panel_w, 0.72, WALL_THICKNESS), Vector3(nx * mid_r, 0.36, nz * mid_r), _mat_white, rot)
			var hdr_h := CABIN_HEIGHT - 2.60
			_add_box(hull, Vector3(panel_w, hdr_h, WALL_THICKNESS), Vector3(nx * mid_r, 2.60 + hdr_h * 0.5, nz * mid_r), _mat_white, rot)
			if absf(ang_deg) < 150.0:
				# Seal 4.1-deg outer gap between +/-40.9 deg ViewportInner edge and +/-45 deg segment boundary
				var edge_ang := deg_to_rad(signf(ang_deg) * 137.2)
				_add_box(hull, Vector3(0.42, 1.92, WALL_THICKNESS), Vector3(sin(edge_ang) * mid_r, 1.66, -cos(edge_ang) * mid_r), _mat_white, Vector3(0.0, -rad_to_deg(edge_ang), 0.0))
		elif is_window:
			# Lower wall skirt (below panoramic sill)
			var low_h := WINDOW_Y_LOW
			_add_box(
				hull,
				Vector3(panel_w, low_h, WALL_THICKNESS),
				Vector3(nx * mid_r, low_h * 0.5, nz * mid_r),
				_mat_white, rot
			)
			# Upper wall header (above panoramic window)
			var high_h := CABIN_HEIGHT - WINDOW_Y_HIGH
			_add_box(
				hull,
				Vector3(panel_w, high_h, WALL_THICKNESS),
				Vector3(nx * mid_r, WINDOW_Y_HIGH + high_h * 0.5, nz * mid_r),
				_mat_white, rot
			)
			# Deep pressure-vessel bevel sills/headers around opening
			var frame_r := CABIN_RADIUS + 0.16
			_add_box(
				win_bay,
				Vector3(panel_w + 0.02, 0.11, 0.38),
				Vector3(nx * frame_r, WINDOW_Y_LOW + 0.045, nz * frame_r),
				_mat_white_soft, rot
			)
			_add_box(
				win_bay,
				Vector3(panel_w + 0.02, 0.11, 0.38),
				Vector3(nx * frame_r, WINDOW_Y_HIGH - 0.045, nz * frame_r),
				_mat_white_soft, rot
			)
			# Crisp dark inner gasket strips framing clear glass (no haze!)
			var g_r := CABIN_RADIUS + 0.10
			_add_box(
				win_bay,
				Vector3(panel_w + 0.01, 0.035, 0.06),
				Vector3(nx * g_r, WINDOW_Y_LOW + 0.105, nz * g_r),
				_mat_dark_trim, rot
			)
			_add_box(
				win_bay,
				Vector3(panel_w + 0.01, 0.035, 0.06),
				Vector3(nx * g_r, WINDOW_Y_HIGH - 0.105, nz * g_r),
				_mat_dark_trim, rot
			)
		else:
			# Full-height solid curved hull wall panel
			_add_box(
				hull,
				Vector3(panel_w, CABIN_HEIGHT, WALL_THICKNESS),
				Vector3(nx * mid_r, CABIN_HEIGHT * 0.5, nz * mid_r),
				_mat_white, rot
			)
			# Vertical structural seam rib on interior edge
			var rib_ang := ang - half_span
			var rx := sin(rib_ang) * (CABIN_RADIUS - 0.015)
			var rz := -cos(rib_ang) * (CABIN_RADIUS - 0.015)
			_add_box(
				hull,
				Vector3(0.055, CABIN_HEIGHT, 0.04),
				Vector3(rx, CABIN_HEIGHT * 0.5, rz),
				_mat_seam,
				Vector3(0.0, -rad_to_deg(rib_ang), 0.0)
			)

		# Subtle Starship 1.83 m stacked-ring seam cues (skipped across open glass)
		for ring_y in [0.06, 1.83, 3.66, CABIN_HEIGHT - 0.06]:
			if is_window and ring_y > WINDOW_Y_LOW and ring_y < WINDOW_Y_HIGH:
				continue
			if is_pkg_viewport and ring_y > 0.72 and ring_y < 2.60:
				continue
			var band_h := 0.10 if (ring_y < 0.2 or ring_y > 4.0) else 0.045
			var band_mat := _mat_dark_trim if (ring_y < 0.2) else _mat_seam
			var br := CABIN_RADIUS - 0.012
			_add_box(
				hull,
				Vector3(panel_w, band_h, 0.035),
				Vector3(nx * br, ring_y, nz * br),
				band_mat, rot
			)

	# Structural window side jambs (-45°, +45°) and 2 slim panoramic mullions (-15°, +15°)
	if not use_exterior_viewport_wall:
		for m_deg in [-45.0, -15.0, 15.0, 45.0]:
			var m_rad := deg_to_rad(m_deg)
			var is_jamb := absf(m_deg) > 40.0
			var mw := 0.22 if is_jamb else 0.085
			var md := 0.42 if is_jamb else 0.30
			var mr := CABIN_RADIUS + 0.16
			_add_box(
				win_bay,
				Vector3(mw, WINDOW_Y_HIGH - WINDOW_Y_LOW + 0.14, md),
				Vector3(sin(m_rad) * mr, (WINDOW_Y_LOW + WINDOW_Y_HIGH) * 0.5, -cos(m_rad) * mr),
				_mat_white_soft if is_jamb else _mat_dark_trim,
				Vector3(0.0, -m_deg, 0.0),
				"WindowMullion_%+d" % int(m_deg)
			)

	# Outer annular roof deck around the 0.88 m axial ceiling hatch opening (r=0.44..4.22)
	var roof_ring := Node3D.new()
	roof_ring.name = "RoofCap"
	hull.add_child(roof_ring)
	var r_in := 0.44
	var r_out := CABIN_RADIUS + 0.32
	var r_mid := (r_in + r_out) * 0.5
	var r_depth := r_out - r_in
	for i in range(SEGMENTS):
		var a := (float(i) + 0.5) * TAU / float(SEGMENTS)
		var seg_w := 2.0 * r_out * tan(PI / float(SEGMENTS)) + 0.04
		var seg := _add_box(roof_ring, Vector3(seg_w, 0.18, r_depth), Vector3(sin(a) * r_mid, CABIN_HEIGHT + 0.09, -cos(a) * r_mid), _mat_white_soft, Vector3(0.0, -rad_to_deg(a), 0.0))
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_cap_bot_res := HlsShellKit.make_round_disc_with_hole(CABIN_RADIUS + 0.32, 0.18, SEGMENTS, 0.56, 0.54, 1.66, _mat_deck)
	var outer_cap_bot: MeshInstance3D = outer_cap_bot_res["mesh"]
	outer_cap_bot.name = "DeckSlab"
	outer_cap_bot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull.add_child(outer_cap_bot)
	# Dark shaft collar walls below the floor hatch opening
	var col_h := maxf(shaft_collar_height, 0.10)
	for sw in [
		{"sz": Vector3(1.16, col_h, 0.08), "pos": Vector3(0.0, -col_h * 0.5, 0.50)},
		{"sz": Vector3(1.16, col_h, 0.08), "pos": Vector3(0.0, -col_h * 0.5, 1.70)},
		{"sz": Vector3(0.08, col_h, 1.20), "pos": Vector3(-0.60, -col_h * 0.5, 1.10)},
		{"sz": Vector3(0.08, col_h, 1.20), "pos": Vector3(0.60, -col_h * 0.5, 1.10)},
	]:
		_add_box(hull, sw["sz"], sw["pos"], _mat_dark_trim)


func _build_deck_and_ceiling() -> void:
	var dc := Node3D.new()
	dc.name = "DeckAndCeiling"
	add_child(dc)

	# Subtle concentric dark inlay rings on the deck (batched in 1 MultiMeshInstance3D)
	var ring_xforms: Array[Transform3D] = []
	for rad: float in [1.1, 2.35, 3.55]:
		var segs := 24
		var step := TAU / float(segs)
		var len_s: float = 2.0 * rad * tan(step * 0.5) + 0.01
		for i in range(segs):
			var a := (float(i) + 0.5) * step
			var rx := sin(a) * rad
			var rz := -cos(a) * rad
			if absf(rx) < 0.60 and rz > 0.50 and rz < 1.70:
				continue
			var basis := Basis.from_euler(Vector3(0.0, -a, 0.0)) * Basis.from_scale(Vector3(len_s, 0.008, 0.032))
			ring_xforms.append(Transform3D(basis, Vector3(rx, 0.004, rz)))
	if not ring_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var rbm := BoxMesh.new(); rbm.size = Vector3.ONE
		mm.mesh = rbm
		mm.instance_count = ring_xforms.size()
		for idx in range(ring_xforms.size()):
			mm.set_instance_transform(idx, ring_xforms[idx])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "DeckInlayRings"
		mmi.multimesh = mm
		mmi.material_override = _mat_seam
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dc.add_child(mmi)

	# Four radial floor seam inlays framing the central float corridor (avoiding the shaft cutout)
	for deg in [45.0, 90.0, 135.0]:
		_add_box(dc, Vector3(0.025, 0.008, 7.6), Vector3(0.0, 0.004, 0.0), _mat_seam, Vector3(0.0, deg, 0.0))
	_add_box(dc, Vector3(0.025, 0.008, 4.34), Vector3(0.0, 0.004, -1.63), _mat_seam)
	_add_box(dc, Vector3(0.025, 0.008, 2.14), Vector3(0.0, 0.004, 2.73), _mat_seam)

	# Zero-g foot restraint toe bars on deck (aft launch/hatch + forward window station)
	for pos in [
		Vector3(-0.48, 0.045, 2.35),
		Vector3(0.48, 0.045, 2.35),
		Vector3(-0.55, 0.045, -2.55),
		Vector3(0.55, 0.045, -2.55),
	]:
		_add_box(dc, Vector3(0.36, 0.022, 0.032), pos, _mat_metal)
		_add_box(dc, Vector3(0.026, 0.05, 0.032), pos + Vector3(-0.16, -0.022, 0.0), _mat_dark_trim)
		_add_box(dc, Vector3(0.026, 0.05, 0.032), pos + Vector3(0.16, -0.022, 0.0), _mat_dark_trim)

	# Functional Part 5 rounded-corner floor hatch ("HATCH — BEGIN DESCENT") over the shaft cutout
	var fh := HlsShellKit.make_rounded_rect_hatch(1.08, 1.08, 0.20, 0.08, _mat_metal, _mat_dark_trim)
	var fh_root: Node3D = fh["root"]
	fh_root.name = "FloatFloorHatch"
	fh_root.position = Vector3(0.0, 0.018, 1.10)
	fh_root.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	dc.add_child(fh_root)
	_floor_hatch_pivot = fh["door_pivot"]
	# Bolted perimeter studs on the rounded flange frame (12 bolts)
	for b_pos in [
		Vector3(-0.32, 0.025, 0.49), Vector3(0.0, 0.025, 0.49), Vector3(0.32, 0.025, 0.49),
		Vector3(-0.32, 0.025, 1.71), Vector3(0.0, 0.025, 1.71), Vector3(0.32, 0.025, 1.71),
		Vector3(-0.61, 0.025, 0.78), Vector3(-0.61, 0.025, 1.10), Vector3(-0.61, 0.025, 1.42),
		Vector3(0.61, 0.025, 0.78), Vector3(0.61, 0.025, 1.10), Vector3(0.61, 0.025, 1.42),
	]:
		_add_cyl(dc, 0.018, 0.016, b_pos, _mat_rail, 6)
	var hatch_lbl := Label3D.new()
	hatch_lbl.text = floor_hatch_label_text
	hatch_lbl.double_sided = false
	hatch_lbl.pixel_size = 0.0020
	hatch_lbl.font_size = 34
	hatch_lbl.modulate = Color(0.68, 0.94, 1.0)
	hatch_lbl.outline_size = 5
	hatch_lbl.outline_modulate = Color(0.04, 0.08, 0.14)
	hatch_lbl.position = Vector3(0.54, 0.0, -0.048)
	hatch_lbl.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	_floor_hatch_pivot.add_child(hatch_lbl)

	# 8 radial structural ribs framing the overhead axial hatch collar + 4 clean linear LED light bars
	for i in range(8):
		var deg := float(i) * 45.0
		var rad := deg_to_rad(deg)
		var rib_len := CABIN_RADIUS - 0.65
		var mid := 0.65 + rib_len * 0.5
		_add_box(
			dc,
			Vector3(0.11, 0.14, rib_len),
			Vector3(sin(rad) * mid, CABIN_HEIGHT - 0.07, -cos(rad) * mid),
			_mat_white_soft,
			Vector3(0.0, -deg, 0.0)
		)

	# Four linear recessed ceiling light fixtures (matching cabin anchor mood)
	for x_off in [-1.65, 1.65]:
		_add_box(dc, Vector3(0.22, 0.035, 3.8), Vector3(x_off, CABIN_HEIGHT - 0.02, 0.0), _mat_dark_trim)
		_add_box(dc, Vector3(0.11, 0.02, 3.65), Vector3(x_off, CABIN_HEIGHT - 0.04, 0.0), _mat_light_strip)
	for z_off in [-2.25, 2.25]:
		_add_box(dc, Vector3(2.2, 0.035, 0.18), Vector3(0.0, CABIN_HEIGHT - 0.02, z_off), _mat_dark_trim)
		_add_box(dc, Vector3(2.05, 0.02, 0.09), Vector3(0.0, CABIN_HEIGHT - 0.04, z_off), _mat_light_strip)


func _create_handrail(parent: Node3D, id: String, label: String, a: Vector3, b: Vector3, radius: float = 0.024) -> void:
	var ab := b - a
	var length := ab.length()
	if length < 0.05:
		return
	var mid := (a + b) * 0.5
	var dir := ab / length

	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 12

	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = cm
	mi.material_override = _mat_rail

	# Align cylinder local +Y with segment direction `dir`
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis := up_ref.cross(dir).normalized()
	var z_axis := x_axis.cross(dir).normalized()
	mi.transform = Transform3D(Basis(x_axis, dir, z_axis), mid)
	parent.add_child(mi)

	# Muted-blue anodized end collar rings (visual grab cue, no text)
	for end_pt in [a, b]:
		var cap := MeshInstance3D.new()
		var cap_mesh := SphereMesh.new()
		cap_mesh.radius = radius * 1.48
		cap_mesh.height = radius * 2.96
		cap_mesh.radial_segments = 10
		cap_mesh.rings = 6
		cap.mesh = cap_mesh
		cap.material_override = _mat_accent
		cap.position = end_pt
		parent.add_child(cap)

	registry.register_rail(id, label, a, b, mi, _mat_rail, _mat_rail_hover)


func _add_rail_standoff(parent: Node3D, p_rail: Vector3, p_wall: Vector3) -> void:
	var ab := p_wall - p_rail
	var length := ab.length()
	if length < 0.02:
		return
	var dir := ab / length
	var cm := CylinderMesh.new()
	cm.top_radius = 0.014
	cm.bottom_radius = 0.018
	cm.height = length
	cm.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = _mat_dark_trim
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis := up_ref.cross(dir).normalized()
	var z_axis := x_axis.cross(dir).normalized()
	mi.transform = Transform3D(Basis(x_axis, dir, z_axis), (p_rail + p_wall) * 0.5)
	parent.add_child(mi)


func _build_handrails() -> void:
	var rails := Node3D.new()
	rails.name = "Handrails"
	add_child(rails)

	# 1. Flanking Orion docking hatch (immediately behind/beside spawn)
	_create_handrail(rails, "rail_hatch_left", "Hatch Left Rail", Vector3(-0.98, 1.00, 3.22), Vector3(-0.98, 2.75, 3.22))
	_create_handrail(rails, "rail_hatch_right", "Hatch Right Rail", Vector3(0.98, 1.00, 3.22), Vector3(0.98, 2.75, 3.22))
	_add_rail_standoff(rails, Vector3(-0.98, 1.15, 3.22), Vector3(-0.98, 1.15, 3.60))
	_add_rail_standoff(rails, Vector3(-0.98, 2.60, 3.22), Vector3(-0.98, 2.60, 3.60))
	_add_rail_standoff(rails, Vector3(0.98, 1.15, 3.22), Vector3(0.98, 1.15, 3.60))
	_add_rail_standoff(rails, Vector3(0.98, 2.60, 3.22), Vector3(0.98, 2.60, 3.60))

	# 2. Central corridor vertical grab stanchions (easy mid-cabin transfer/braking, wide clear view lane)
	for side: float in [-1.0, 1.0]:
		var sx: float = side * 1.95
		var id := "rail_corridor_port" if side < 0.0 else "rail_corridor_stbd"
		var label := "Port Corridor Stanchion" if side < 0.0 else "Starboard Corridor Stanchion"
		_create_handrail(rails, id, label, Vector3(sx, 0.85, 0.15), Vector3(sx, 3.05, 0.15), 0.026)
		_add_rail_standoff(rails, Vector3(sx, 0.85, 0.15), Vector3(sx, 0.0, 0.15))
		_add_rail_standoff(rails, Vector3(sx, 3.05, 0.15), Vector3(sx, CABIN_HEIGHT, 0.15))
		var pole_id := "pole_corridor_port" if side < 0.0 else "pole_corridor_stbd"
		fixture_colliders.append({
			"id": pole_id,
			"shape": "cylinder",
			"center": Vector3(sx, 2.10, 0.15),
			"radius": 0.032,
			"min_y": 0.0,
			"max_y": CABIN_HEIGHT,
		})

	# 3. Forward panoramic window sill & brow handrails (3 segmented spans across ±42°)
	var rail_r := CABIN_RADIUS - 0.18
	var spans := [[-42.0, -16.0, "port"], [-14.0, 14.0, "center"], [16.0, 42.0, "stbd"]]
	for sp in spans:
		var a_rad := deg_to_rad(sp[0])
		var b_rad := deg_to_rad(sp[1])
		var suffix: String = sp[2]
		var s_a := Vector3(sin(a_rad) * rail_r, 1.05, -cos(a_rad) * rail_r)
		var s_b := Vector3(sin(b_rad) * rail_r, 1.05, -cos(b_rad) * rail_r)
		_create_handrail(rails, "rail_window_sill_" + suffix, "Window Sill Rail (%s)" % suffix, s_a, s_b)
		_add_rail_standoff(rails, s_a, Vector3(sin(a_rad) * CABIN_RADIUS, 1.05, -cos(a_rad) * CABIN_RADIUS))
		_add_rail_standoff(rails, s_b, Vector3(sin(b_rad) * CABIN_RADIUS, 1.05, -cos(b_rad) * CABIN_RADIUS))

		var b_a := Vector3(sin(a_rad) * rail_r, 2.98, -cos(a_rad) * rail_r)
		var b_b := Vector3(sin(b_rad) * rail_r, 2.98, -cos(b_rad) * rail_r)
		_create_handrail(rails, "rail_window_brow_" + suffix, "Window Brow Rail (%s)" % suffix, b_a, b_b)
		_add_rail_standoff(rails, b_a, Vector3(sin(a_rad) * CABIN_RADIUS, 2.98, -cos(a_rad) * CABIN_RADIUS))
		_add_rail_standoff(rails, b_b, Vector3(sin(b_rad) * CABIN_RADIUS, 2.98, -cos(b_rad) * CABIN_RADIUS))

	# 4. Port & starboard curved wall rails (mid 1.55 m and upper 2.75 m)
	for side in [-1.0, 1.0]:
		var side_name := "port" if side < 0.0 else "stbd"
		var side_label := "Port" if side < 0.0 else "Starboard"
		var degs := [62.0, 90.0, 118.0]
		for y_level in [1.55, 2.75]:
			var lvl_name := "mid" if y_level < 2.0 else "upper"
			for k in range(degs.size() - 1):
				var a1 := deg_to_rad(side * degs[k])
				var a2 := deg_to_rad(side * degs[k + 1])
				var p1 := Vector3(sin(a1) * (CABIN_RADIUS - 0.22), y_level, -cos(a1) * (CABIN_RADIUS - 0.22))
				var p2 := Vector3(sin(a2) * (CABIN_RADIUS - 0.22), y_level, -cos(a2) * (CABIN_RADIUS - 0.22))
				_create_handrail(
					rails,
					"rail_%s_%s_%d" % [side_name, lvl_name, k],
					"%s %s Wall Rail" % [side_label, lvl_name.capitalize()],
					p1, p2
				)
				_add_rail_standoff(rails, p1, Vector3(sin(a1) * CABIN_RADIUS, y_level, -cos(a1) * CABIN_RADIUS))
				_add_rail_standoff(rails, p2, Vector3(sin(a2) * CABIN_RADIUS, y_level, -cos(a2) * CABIN_RADIUS))

	# 5. Overhead spine handrails running aft-to-forward
	for side: float in [-1.0, 1.0]:
		var ox: float = side * 1.10
		var id := "rail_ceiling_port" if side < 0.0 else "rail_ceiling_stbd"
		var label := "Port Overhead Rail" if side < 0.0 else "Starboard Overhead Rail"
		_create_handrail(rails, id, label, Vector3(ox, 3.68, 2.35), Vector3(ox, 3.68, -2.35))
		for zs in [-2.1, 0.0, 2.1]:
			_add_rail_standoff(rails, Vector3(ox, 3.68, zs), Vector3(ox, CABIN_HEIGHT, zs))


func _build_stowage_lockers() -> void:
	var lockers := Node3D.new()
	lockers.name = "StowageLockers"
	add_child(lockers)

	# 3 columns x 2 tiers on both port and starboard curved bulkheads
	# Port bank shifted aft to [102, 120, 138] so FloatCabinConsole (-67 deg) is unobstructed
	var stbd_degs: Array[float] = [76.0, 96.0, 116.0]
	var port_degs: Array[float] = [102.0, 120.0, 138.0]
	for side: float in [-1.0, 1.0]:
		var side_tag := "port" if side < 0.0 else "stbd"
		var locker_degs: Array[float] = port_degs if side < 0.0 else stbd_degs
		for col_idx in range(locker_degs.size()):
			var deg_abs: float = locker_degs[col_idx]
			if use_exterior_viewport_wall and deg_abs > 130.0:
				continue
			var ang_deg: float = side * deg_abs
			var rad := deg_to_rad(ang_deg)
			var r_box := CABIN_RADIUS - 0.30
			var rot := Vector3(0.0, -ang_deg, 0.0)
			for tier_y in [0.76, 1.98]:
				var center := Vector3(sin(rad) * r_box, tier_y, -cos(rad) * r_box)
				# Main white stowage cabinet body
				_add_box(lockers, Vector3(1.06, 0.96, 0.42), center, _mat_white_soft, rot)
				# Inner front recessed door panel
				var inward := Vector3(-sin(rad), 0.0, cos(rad))
				_add_box(lockers, Vector3(0.98, 0.88, 0.03), center + inward * 0.215, _mat_white, rot)
				# Dark seam gasket frame
				_add_box(lockers, Vector3(1.00, 0.025, 0.04), center + inward * 0.218 + Vector3(0.0, 0.44, 0.0), _mat_dark_trim, rot)
				_add_box(lockers, Vector3(1.00, 0.025, 0.04), center + inward * 0.218 + Vector3(0.0, -0.44, 0.0), _mat_dark_trim, rot)
				# Slim horizontal latch handle (unmarked)
				_add_box(lockers, Vector3(0.24, 0.032, 0.05), center + inward * 0.245 + Vector3(0.0, 0.08, 0.0), _mat_metal, rot)
				# Zero-g elastic retention cord line
				_add_box(lockers, Vector3(0.90, 0.014, 0.02), center + inward * 0.238 + Vector3(0.0, -0.22, 0.0), _mat_accent, rot)
				var tier_tag := "low" if tier_y < 1.5 else "high"
				fixture_colliders.append({
					"id": "locker_%s_%d_%s" % [side_tag, col_idx, tier_tag],
					"shape": "box",
					"transform": Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(-ang_deg), 0.0)), center),
					"half_extents": Vector3(0.53, 0.48, 0.25),
				})


func _build_crew_seats() -> void:
	var seats := Node3D.new()
	seats.name = "CrewSeats"
	add_child(seats)

	var chair_scene := preload("res://starship_rover_chairs/starship_chair.tscn")
	# Two Starship chairs positioned wide enough to preserve a 2.2+ m unobstructed central float lane
	var positions := [
		{"pos": Vector3(-1.82, 0.0, 1.55), "yaw": -22.0, "name": "CrewSeatPort"},
		{"pos": Vector3(1.82, 0.0, 1.05), "yaw": 10.0, "name": "CrewSeatStbd"},
	]
	for cfg in positions:
		var s := chair_scene.instantiate() as Node3D
		s.name = cfg["name"]
		s.position = cfg["pos"]
		s.rotation_degrees = Vector3(0.0, cfg["yaw"], 0.0)
		seats.add_child(s)

		var arm_l := s.get_node_or_null("ArmrestLeft") as Node3D
		if arm_l:
			arm_l.rotation_degrees.x = 0.0
		var arm_r := s.get_node_or_null("ArmrestRight") as Node3D
		if arm_r:
			arm_r.rotation_degrees.x = 0.0

		seat_keepouts.append({
			"center": cfg["pos"],
			"radius": 0.56,
			"max_y": 1.52,
		})
		var seat_id := "seat_port" if cfg["name"] == "CrewSeatPort" else "seat_stbd"
		var sit_anc := s.get_node_or_null("SitAnchor") as Marker3D
		if sit_anc:
			seat_anchors[seat_id] = sit_anc
		_build_seatbelt_rig(s, seat_id)
		var seat_basis := Basis.from_euler(Vector3(0.0, deg_to_rad(float(cfg["yaw"])), 0.0))
		var seat_center: Vector3 = cfg["pos"] + seat_basis * Vector3(0.0, 0.72, 0.02)
		fixture_colliders.append({
			"id": seat_id,
			"shape": "box",
			"transform": Transform3D(seat_basis, seat_center),
			"half_extents": Vector3(0.35, 0.72, 0.39),
		})


func _build_seatbelt_rig(chair: Node3D, seat_id: String = "seat_port") -> void:
	var belt_root := Node3D.new()
	belt_root.name = "SeatbeltRig_" + seat_id
	chair.add_child(belt_root)
	belt_root.visible = false
	belt_tri_count = 0

	var m_strap := StandardMaterial3D.new()
	m_strap.albedo_color = Color(0.10, 0.12, 0.16)
	m_strap.roughness = 0.78
	m_strap.metallic = 0.15

	var m_buckle := StandardMaterial3D.new()
	m_buckle.albedo_color = Color(0.24, 0.28, 0.34)
	m_buckle.roughness = 0.35
	m_buckle.metallic = 0.72

	var latch_mat := StandardMaterial3D.new()
	latch_mat.albedo_color = Color(0.95, 0.56, 0.14)
	latch_mat.emission_enabled = true
	latch_mat.emission = Color(0.95, 0.56, 0.14)
	latch_mat.emission_energy_multiplier = 1.6

	# Diagonal shoulder harness straps + lap strap + clickable center buckle (60 tris total)
	var b_left := MeshInstance3D.new()
	var blm := BoxMesh.new(); blm.size = Vector3(0.055, 0.54, 0.022)
	b_left.mesh = blm; b_left.material_override = m_strap
	b_left.position = Vector3(-0.09, 0.76, -0.15)
	b_left.rotation_degrees = Vector3(14.0, 0.0, -22.0)
	b_left.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt_root.add_child(b_left)
	belt_tri_count += 12

	var b_right := MeshInstance3D.new()
	var brm := BoxMesh.new(); brm.size = Vector3(0.055, 0.54, 0.022)
	b_right.mesh = brm; b_right.material_override = m_strap
	b_right.position = Vector3(0.09, 0.76, -0.15)
	b_right.rotation_degrees = Vector3(14.0, 0.0, 22.0)
	b_right.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt_root.add_child(b_right)
	belt_tri_count += 12

	var b_lap := MeshInstance3D.new()
	var lpm := BoxMesh.new(); lpm.size = Vector3(0.42, 0.055, 0.028)
	b_lap.mesh = lpm; b_lap.material_override = m_strap
	b_lap.position = Vector3(0.0, 0.53, -0.17)
	b_lap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt_root.add_child(b_lap)
	belt_tri_count += 12

	var buckle_node := Node3D.new()
	buckle_node.name = "SeatbeltBuckle"
	# Armrest-forward release pod pulled inward/forward so full "UNBUCKLE" reads in default view
	buckle_node.position = Vector3(0.06, 1.00, -0.48)
	belt_root.add_child(buckle_node)

	var b_body := MeshInstance3D.new()
	var bbm := BoxMesh.new(); bbm.size = Vector3(0.18, 0.09, 0.06)
	b_body.mesh = bbm; b_body.material_override = m_buckle
	b_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buckle_node.add_child(b_body)
	belt_tri_count += 12

	var b_latch := MeshInstance3D.new()
	var bltm := BoxMesh.new(); bltm.size = Vector3(0.14, 0.055, 0.068)
	b_latch.mesh = bltm; b_latch.material_override = latch_mat
	b_latch.position = Vector3(0.0, 0.0, -0.004)
	b_latch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buckle_node.add_child(b_latch)
	belt_tri_count += 12

	var unbuckle_lbl := Label3D.new()
	unbuckle_lbl.text = "UNBUCKLE"
	unbuckle_lbl.double_sided = false
	unbuckle_lbl.pixel_size = 0.0011
	unbuckle_lbl.font_size = 32
	unbuckle_lbl.modulate = Color(1.0, 0.96, 0.85)
	unbuckle_lbl.outline_size = 6
	unbuckle_lbl.outline_modulate = Color(0.08, 0.04, 0.02)
	unbuckle_lbl.position = Vector3(0.0, 0.062, 0.015)
	unbuckle_lbl.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	buckle_node.add_child(unbuckle_lbl)

	_belt_roots[seat_id] = belt_root
	_buckle_nodes[seat_id] = buckle_node
	_belt_parts[seat_id] = {"left": b_left, "right": b_right, "lap": b_lap, "buckle": buckle_node, "latch_mat": latch_mat}
	if seat_id == "seat_port":
		_belt_root = belt_root
		_belt_left = b_left
		_belt_right = b_right
		_belt_lap = b_lap
		_buckle_node = buckle_node
		_buckle_latch_mat = latch_mat


func set_seatbelt_visible(vis: bool, seat_id: String = "") -> void:
	if seat_id.is_empty():
		for sid in _belt_roots.keys():
			var br := _belt_roots[sid] as Node3D
			if br:
				br.visible = vis
	else:
		for sid in _belt_roots.keys():
			var br := _belt_roots[sid] as Node3D
			if br:
				br.visible = vis and (str(sid) == seat_id)


func get_buckle_world_pos(seat_id: String = "seat_port") -> Vector3:
	var bn := _buckle_nodes.get(seat_id, _buckle_node) as Node3D
	if bn and is_instance_valid(bn):
		return bn.global_position
	return Vector3(-1.82, 0.54, 0.85)


func open_floor_hatch() -> void:
	_floor_hatch_open = true


func get_floor_hatch_pivot() -> Node3D:
	return _floor_hatch_pivot


func set_shader_y_offset(y_off: float) -> void:
	for sm in _cabin_shader_mats:
		if is_instance_valid(sm):
			sm.set_shader_parameter("cabin_y_offset", y_off)


func reset_floor_hatch() -> void:
	_floor_hatch_open = false
	if _floor_hatch_pivot:
		_floor_hatch_pivot.rotation_degrees.y = 0.0


func _process(dt: float) -> void:
	if _floor_hatch_pivot:
		var tgt_y := -92.0 if _floor_hatch_open else 0.0
		_floor_hatch_pivot.rotation_degrees.y = lerpf(_floor_hatch_pivot.rotation_degrees.y, tgt_y, clampf(dt * 7.5, 0.0, 1.0))


func animate_unbuckle(t: float) -> void:
	if not _belt_root:
		return
	var u := clampf(t, 0.0, 1.0)
	var ease_u := smoothstep(0.0, 1.0, u)
	if _belt_left:
		_belt_left.position = Vector3(lerpf(-0.09, -0.28, ease_u), lerpf(0.76, 0.68, ease_u), lerpf(-0.15, -0.02, ease_u))
		_belt_left.rotation_degrees = Vector3(lerpf(14.0, 4.0, ease_u), 0.0, lerpf(-22.0, -6.0, ease_u))
	if _belt_right:
		_belt_right.position = Vector3(lerpf(0.09, 0.28, ease_u), lerpf(0.76, 0.68, ease_u), lerpf(-0.15, -0.02, ease_u))
		_belt_right.rotation_degrees = Vector3(lerpf(14.0, 4.0, ease_u), 0.0, lerpf(22.0, 6.0, ease_u))
	if _belt_lap:
		_belt_lap.position = Vector3(0.0, lerpf(0.53, 0.44, ease_u), lerpf(-0.17, 0.02, ease_u))
		_belt_lap.scale = Vector3(lerpf(1.0, 0.35, ease_u), 1.0, 1.0)
		_belt_lap.visible = u < 0.85
	if _buckle_node:
		_buckle_node.position = Vector3(lerpf(0.0, 0.26, ease_u), lerpf(0.54, 0.46, ease_u), lerpf(-0.20, -0.02, ease_u))
		_buckle_node.scale = Vector3.ONE * lerpf(1.0, 0.65, ease_u)
	if _buckle_latch_mat:
		_buckle_latch_mat.emission_energy_multiplier = lerpf(1.6, 0.15, ease_u)


func _build_orion_hatch() -> void:
	# Plain sealed aft bulkhead panel where the old side hatch used to be (omit when package ViewportInner owns +Z)
	if not use_exterior_viewport_wall:
		var aft_panel := Node3D.new()
		aft_panel.name = "AftBulkheadPanel"
		aft_panel.position = Vector3(0.0, 1.95, 3.68)
		add_child(aft_panel)
		_add_box(aft_panel, Vector3(2.15, 2.35, 0.34), Vector3(0.0, 0.0, 0.16), _mat_white_soft)

	# Overhead axial Orion docking hatch at the top of the cabin deck (0.0, CABIN_HEIGHT, 0.0)
	var hatch := Node3D.new()
	hatch.name = "OrionDockingHatch"
	hatch.position = Vector3(0.0, CABIN_HEIGHT, 0.0)
	add_child(hatch)

	# Cylindrical collar ring framing the 0.88 m clear opening
	for i in range(24):
		var a := float(i) * TAU / 24.0
		_add_box(hatch, Vector3(0.16, 0.12, 0.14), Vector3(cos(a) * 0.51, -0.04, sin(a) * 0.51), _mat_dark_trim, Vector3(0.0, -rad_to_deg(a), 0.0))

	# Subtle muted-blue seal verification status ring around overhead hatch
	var seal_ring := MeshInstance3D.new()
	var srm := TorusMesh.new()
	srm.inner_radius = 0.44
	srm.outer_radius = 0.47
	seal_ring.mesh = srm
	seal_ring.position = Vector3(0.0, -0.08, 0.0)
	seal_ring.material_override = _mat_accent
	seal_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hatch.add_child(seal_ring)

	# 12 radial androgynous docking capture lugs around the overhead ring
	for i in range(12):
		var a := float(i) * (TAU / 12.0)
		var lx := cos(a) * 0.54
		var lz := sin(a) * 0.54
		_add_box(hatch, Vector3(0.08, 0.10, 0.06), Vector3(lx, -0.06, lz), _mat_metal, Vector3(0.0, -rad_to_deg(a), 0.0))

	# Animated overhead pressure hatch door (hinged on -X edge, swings down into cabin when opened)
	var door := Node3D.new()
	door.name = "CeilingHatchDoor"
	door.position = Vector3(-0.44, -0.05, 0.0)
	hatch.add_child(door)
	_add_cyl(door, 0.43, 0.06, Vector3(0.44, 0.0, 0.0), _mat_white, 28)
	_add_cyl(door, 0.10, 0.065, Vector3(0.44, -0.005, 0.14), _mat_dark_trim, 18)
	_add_box(door, Vector3(0.36, 0.04, 0.05), Vector3(0.44, -0.04, -0.10), _mat_metal)


func _build_lighting() -> void:
	# Visual Pass (0.2.1): the sun through the panoramic window (ExteriorView.SunLight, one
	# orthogonal shadow map) is now the key light. The three always-on OmniLight3D fills are
	# gone — in the Compatibility renderer each one re-drew every cabin mesh in an extra
	# additive pass — and the shadow side is held up by the low cool ambient fill
	# (ExteriorView environment) plus the baked-gradient AO in the cabin surface shader.
	pass
