# Real-data exterior view for Shackleton 2030 (Wave 1 polish — Items 2 & 3).
# - Removes procedural Moon ball and procedural Earth shader completely.
# - Moon: NASA GSFC PGDA Site04 LOLA 5 m/px Shackleton rim DEM (16x16 km, MOON_ME)
#   baked with exact lunar curvature drop d^2/(2R) (R = 1737.4 km) into
#   res://data/shackleton_dem.bin + 512x512 real LOLA normal/shadow map.
#   Rendered in logged far-field scale (1:10 -> 1,600 x 1,600 m) with a curved
#   outer polar horizon skirt so the lower view is cratered lunar ground from
#   every window angle — no sphere edge, no floating ball.
# - Earth: NASA GIBS VIIRS recent true-color texture (res://textures/earth_viirs_recent.jpg;
#   composite earth-viirs-composite.jpg absent at build time, disclosed in report).
#   Small bright ~2.1 deg disk sitting cleanly in pitch-black sky above the lunar
#   limb from every cabin angle, south-pole-up per PRD §A4, with in-engine terminator
#   driven purely by sun_dir.
class_name ExteriorView
extends Node3D

const DEM_BIN_PATH := "res://data/shackleton_dem.bin"
const DEM_NORM_PATH := "res://textures/shackleton_lola_normals.png"
const EARTH_TEX_PATH := "res://textures/earth_viirs_recent.jpg"

const FAR_FIELD_SCALE := 0.10     # 16,000 m real tile -> 1,600 m far-field mesh
const MOON_RADIUS_FAR := 173740.0 # scaled 1,737.4 km * FAR_FIELD_SCALE

# Polar grazing sunlight shining from SW-ish (matching baked shadow azimuth 215 deg,
# shifted into rotated terrain world frame so rim shines silver-gray and crater floor
# stays in permanent shadow).
var sun_dir := Vector3(-0.78, 0.24, 0.58).normalized()

var terrain_mesh: MeshInstance3D
var skirt_mesh: MeshInstance3D
var earth_mesh: MeshInstance3D
var _elapsed: float = 0.0


func build() -> void:
	_build_environment_and_sun()
	_build_starfield()
	_build_shackleton_lola_terrain()
	_build_earth_viirs()


func _process(delta: float) -> void:
	_elapsed += delta
	# Subtle Earth rotation only (keep polar terrain steady so the Shackleton rim reads monumental)
	if earth_mesh:
		earth_mesh.rotation.y += delta * 0.0005


# Visual Pass (0.2.1): the cabin key light. Sunlight enters through the forward panoramic
# window (cabin -Z), travelling aft and down across the deck, rails and fixtures. The
# spacecraft attitude is free in LLO, so the in-cabin sun angle is chosen for the read
# (defined window-bay light pool on the deck), independent of the terrain's own baked
# grazing polar sun (the terrain/Earth shaders are unshaded and carry their own sun).
const CABIN_SUN_TRAVEL := Vector3(0.55, -1.0, 0.85)


func _build_environment_and_sun() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.002, 0.003, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Low cool ambient fill: shadow side reads as shadow, not void.
	env.ambient_light_color = Color(0.76, 0.82, 0.92)
	env.ambient_light_energy = 0.52
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	VisualGrade.apply(env)
	var we := WorldEnvironment.new()
	we.name = "SpaceEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.transform = Transform3D(Basis.looking_at(CABIN_SUN_TRAVEL.normalized(), Vector3.UP), Vector3.ZERO)
	sun.light_color = Color(1.0, 0.975, 0.94)
	sun.light_energy = 1.0
	sun.light_specular = 0.9
	# Single cheap shadow map: orthogonal (no cascades), short range = the cabin itself.
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 9.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 2.2
	add_child(sun)


func _build_starfield() -> void:
	var star_count := 360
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
	mm.instance_count = star_count

	var rng := RandomNumberGenerator.new()
	rng.seed = 203002
	for i in range(star_count):
		var yaw := rng.randf_range(-1.45, 1.45)
		var pitch := rng.randf_range(-0.15, 1.15)
		var dist := rng.randf_range(1850.0, 2250.0)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var s := rng.randf_range(0.55, 1.55)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), dir * dist))
		var bright := rng.randf_range(0.50, 1.0)
		var tint := rng.randf()
		if tint < 0.2:
			mm.set_instance_color(i, Color(bright * 0.85, bright * 0.92, bright))
		elif tint > 0.85:
			mm.set_instance_color(i, Color(bright, bright * 0.94, bright * 0.84))
		else:
			mm.set_instance_color(i, Color(bright, bright, bright))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Starfield"
	mmi.multimesh = mm
	# 0.2.1: stars must never enter the cabin sun's shadow pass (they would stretch its depth range to ~2 km)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_shackleton_lola_terrain() -> void:
	if not FileAccess.file_exists(DEM_BIN_PATH):
		push_error("[EXTERIOR] Missing baked NASA LOLA DEM: " + DEM_BIN_PATH)
		return
	var f := FileAccess.open(DEM_BIN_PATH, FileAccess.READ)
	if f == null:
		push_error("[EXTERIOR] Failed to open DEM: " + DEM_BIN_PATH)
		return
	var magic := f.get_buffer(4).get_string_from_ascii()
	if magic != "SHK1":
		push_error("[EXTERIOR] Invalid DEM magic: " + magic)
		return
	var grid_n := f.get_32()
	var tile_size_m := f.get_float()
	var min_elev := f.get_float()
	var max_elev := f.get_float()
	var count := grid_n * grid_n
	var elevs := PackedFloat32Array()
	elevs.resize(count)
	for i in range(count):
		elevs[i] = f.get_float()
	f.close()

	var scaled_size := tile_size_m * FAR_FIELD_SCALE # 1,600 m
	var half_s := scaled_size * 0.5
	var step := scaled_size / float(grid_n - 1)
	var ref_elev := max_elev - 180.0 # places sunlit rim ridge cleanly near y=0 in local mesh space

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	verts.resize(count)
	uvs.resize(count)
	normals.resize(count)

	for r in range(grid_n):
		var v := float(r) / float(grid_n - 1)
		var pz := -half_s + float(r) * step
		for c in range(grid_n):
			var u := float(c) / float(grid_n - 1)
			var px := -half_s + float(c) * step
			var idx := r * grid_n + c
			var py := (elevs[idx] - ref_elev) * FAR_FIELD_SCALE
			verts[idx] = Vector3(px, py, pz)
			uvs[idx] = Vector2(u, v)
			normals[idx] = Vector3.UP

	var quads := (grid_n - 1) * (grid_n - 1)
	indices.resize(quads * 6)
	var k := 0
	for r in range(grid_n - 1):
		for c in range(grid_n - 1):
			var i0 := r * grid_n + c
			var i1 := i0 + 1
			var i2 := i0 + grid_n
			var i3 := i2 + 1
			indices[k] = i0
			indices[k + 1] = i1
			indices[k + 2] = i2
			indices[k + 3] = i1
			indices[k + 4] = i3
			indices[k + 5] = i2
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var norm_tex := ResourceLoader.load(DEM_NORM_PATH) as Texture2D
	# Rotate terrain Y slightly so the sunlit crater rim sweeps across the left-foreground
	# and the dramatic shadowed Shackleton bowl opens across center-right below the window.
	var terrain_yaw_deg := -18.0
	var local_sun := sun_dir.rotated(Vector3.UP, deg_to_rad(-terrain_yaw_deg)).normalized()
	# Match baked DEM shadow azimuth (215 deg in DEM +X/+Z space)
	var baked_sun_dir := Vector3(cos(deg_to_rad(215.0)) * cos(deg_to_rad(3.2)), sin(deg_to_rad(3.2)), sin(deg_to_rad(215.0)) * cos(deg_to_rad(3.2))).normalized()
	# Visual Pass (0.2.1): lean harder on the baked grazing polar sun so the shading agrees with
	# the real ray-marched LOLA shadows — long shadows are the Shackleton look.
	var shade_sun := local_sun.lerp(baked_sun_dir, 0.86).normalized()

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D lola_map : filter_linear, repeat_disable;
uniform vec3 sun_dir_local = vec3(-0.82, 0.06, -0.57);
uniform float is_skirt = 0.0;

varying vec2 v_uv;
varying vec3 v_world_pos;

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_uv = UV;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_s = clamp(v_uv, vec2(0.002), vec2(0.998));
	vec4 m = texture(lola_map, uv_s);
	float nx = m.r * 2.0 - 1.0;
	float nz = m.g * 2.0 - 1.0;
	float ny = sqrt(max(1.0 - nx * nx - nz * nz, 0.0));
	vec3 n = normalize(vec3(nx, ny, nz));
	float shadow_vis = m.b;
	float norm_elev = m.a;

	// Subtle procedural regolith micro-grain decorating real DEM data (never replacing it)
	float g1 = noise2(v_world_pos.xz * 0.085);
	float g2 = noise2(v_world_pos.xz * 0.31);
	float grain = (g1 - 0.5) * 0.14 + (g2 - 0.5) * 0.08;

	// Subtle sunlit relief from polar DEM normals + real ray-marched cast shadows
	// Sharpen subtle terrain micro-grain without inventing features
	vec3 l = normalize(sun_dir_local);
	// 0.2.1: stronger relief at the grazing polar sun angle. Exaggerate the baked normals,
	// then normalise against flat ground so sun-facing walls flare and lee slopes fall
	// into long shadow while level regolith keeps its exposure.
	vec3 n_hi = normalize(vec3(n.x * 2.3, n.y, n.z * 2.3));
	float ndl = max(dot(n_hi, l), 0.0);
	float flat_ndl = max(l.y, 0.06);
	float relief = ndl / (flat_ndl + 0.30);
	float lommel = pow(clamp(relief, 0.0, 2.2), 0.85);
	float base_albedo = mix(0.32, 0.80, norm_elev) + grain * 1.35;
	base_albedo = clamp(base_albedo, 0.14, 0.90);

	// Align baked DEM lighting so the sunlit Shackleton rim ridge & crater walls gleam crisply
	// while the permanently shadowed crater floor stays starkly dark.
	float lit = lommel * mix(0.04, 1.12, shadow_vis * shadow_vis) + 0.012;
	if (is_skirt > 0.5) {
		float edge_fade = clamp(length(v_world_pos.xz - vec2(0.0, -560.0)) / 2400.0, 0.0, 1.0);
		lit = mix(0.42, 0.16, edge_fade) + grain * 0.18;
		base_albedo = mix(0.46, 0.28, edge_fade);
	}
	vec3 regolith = vec3(0.96, 0.97, 1.0) * base_albedo * lit;
	ALBEDO = regolith;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lola_map", norm_tex)
	mat.set_shader_parameter("sun_dir_local", shade_sun)
	mat.set_shader_parameter("is_skirt", 0.0)

	terrain_mesh = MeshInstance3D.new()
	terrain_mesh.name = "ShackletonLolaTerrain"
	terrain_mesh.mesh = arr_mesh
	terrain_mesh.material_override = mat
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Pull the real Shackleton rim slightly closer & raise gently so the full window bottom
	# shows unmistakable sunlit cratered ground sweeping down into the shadowed bowl.
	terrain_mesh.position = Vector3(120.0, 4.0, -560.0)
	terrain_mesh.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	add_child(terrain_mesh)

	_build_polar_horizon_skirt(norm_tex, shade_sun, 12.0, shader)
	print("[EXTERIOR] Loaded real NASA LOLA DEM %s (%dx%d, %.0f->%.0f m scaled, elev %.0f..%.0f m)" % [
		DEM_BIN_PATH, grid_n, grid_n, tile_size_m, scaled_size, min_elev, max_elev
	])


func _build_polar_horizon_skirt(norm_tex: Texture2D, shade_sun: Vector3, terrain_yaw_deg: float, shader: Shader) -> void:
	# Wide curved lunar horizon skirt outside the 1,600 m LOLA tile so no square edge or ball drop-off
	# is visible from any window bay angle.
	var segs := 64
	var r_inner := 760.0
	var r_outer := 2250.0
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()

	for i in range(segs + 1):
		var a := float(i) / float(segs) * TAU
		var ca := cos(a)
		var sa := sin(a)
		var p_in := Vector3(ca * r_inner, -34.0, sa * r_inner)
		var curv_out := (r_outer * r_outer) / (2.0 * MOON_RADIUS_FAR)
		var p_out := Vector3(ca * r_outer, -52.0 - curv_out, sa * r_outer)
		verts.append(p_in)
		verts.append(p_out)
		uvs.append(Vector2(ca * 0.45 + 0.5, sa * 0.45 + 0.5))
		uvs.append(Vector2(ca * 0.49 + 0.5, sa * 0.49 + 0.5))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)

	for i in range(segs):
		var b := i * 2
		indices.append(b)
		indices.append(b + 1)
		indices.append(b + 2)
		indices.append(b + 1)
		indices.append(b + 3)
		indices.append(b + 2)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var skirt_arr := ArrayMesh.new()
	skirt_arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var s_mat := ShaderMaterial.new()
	s_mat.shader = shader
	s_mat.set_shader_parameter("lola_map", norm_tex)
	s_mat.set_shader_parameter("sun_dir_local", shade_sun)
	s_mat.set_shader_parameter("is_skirt", 1.0)

	skirt_mesh = MeshInstance3D.new()
	skirt_mesh.name = "LunarHorizonSkirt"
	skirt_mesh.mesh = skirt_arr
	skirt_mesh.material_override = s_mat
	skirt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skirt_mesh.position = Vector3(120.0, 4.0, -560.0)
	skirt_mesh.rotation_degrees = Vector3(0.0, terrain_yaw_deg, 0.0)
	add_child(skirt_mesh)


func _build_earth_viirs() -> void:
	# Real NASA GIBS VIIRS recent true-color texture (2048x1024 downsample of gibs-viirs-truecolor-latest-wmts.jpg)
	var earth_tex := ResourceLoader.load(EARTH_TEX_PATH) as Texture2D
	if earth_tex == null:
		push_error("[EXTERIOR] Missing NASA GIBS Earth texture: " + EARTH_TEX_PATH)
		return

	var sphere := SphereMesh.new()
	sphere.radius = 27.0       # At distance ~1,469 m -> ~2.10 deg apparent angular diameter
	sphere.height = 54.0
	sphere.radial_segments = 40
	sphere.rings = 20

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

	// In-engine terminator driven purely by sun_dir (no baked lighting in texture)
	float ndl = dot(n, l);
	// 0.2.1: softened terminator (wider twilight band, faint warm dusk edge)
	float day = smoothstep(-0.20, 0.32, ndl);
	float lit = day * (0.30 + 0.98 * max(ndl, 0.0));
	float dusk = day * (1.0 - smoothstep(0.0, 0.30, ndl));

	// Subtle Rayleigh blue Fresnel glow along the sunlit limb (outer rim lives in AtmosphereRim)
	float fres = pow(1.0 - max(dot(n, v), 0.0), 3.0);
	vec3 atmo = vec3(0.29, 0.52, 0.75) * fres * (0.15 + 0.85 * day) * 0.75;

	ALBEDO = tex_col * lit * (1.0 + vec3(0.10, 0.02, -0.06) * dusk) + atmo;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("earth_tex", earth_tex)
	# Illuminate the covered sunlit hemisphere (Africa/Arabia/India/Australia) cleanly
	mat.set_shader_parameter("sun_dir", Vector3(0.45, 0.18, 0.87).normalized())

	earth_mesh = MeshInstance3D.new()
	earth_mesh.name = "EarthViirs"
	earth_mesh.mesh = sphere
	earth_mesh.material_override = mat
	earth_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Put the cabin slightly left of Earth, rotating Earth Y so sunlit Africa/Arabia/India fills the disk;
	# elev +5.1 deg sits cleanly inside the panoramic window from spawn with >3 deg sky above and >4 deg above lunar limb!
	earth_mesh.position = Vector3(120.0, 132.0, -1450.0)
	earth_mesh.rotation_degrees = Vector3(0.0, 198.0, 180.0)
	add_child(earth_mesh)
	# 0.2.1: thin fresnel atmosphere shell in the muted blue accent family
	earth_mesh.add_child(VisualGrade.make_atmosphere_shell(sphere.radius * 1.035, Vector3(0.45, 0.18, 0.87), 1.2))
	print("[EXTERIOR] Loaded real NASA GIBS Earth texture %s (disk ~2.1 deg at 1463m, elev +5.1 deg)" % EARTH_TEX_PATH)
