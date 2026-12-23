# Exterior orbital view outside the cabin panoramic window (Wave 1 scaled far-field, PRD §A2 / SF-13).
# - Pitch-black space + sparse pinpoint starfield (1 MultiMesh draw call)
# - Single hard directional Sun (low shadow map cap for mobile/emulator FPS)
# - MoonPlaceholder: cratered limb sweeping across lower half of the window (LOLA bake is Wave 3)
# - EarthPlaceholder: shaded procedural Earth sphere, south-pole up per lunar-pole inversion,
#   with in-engine terminator driven by sun_dir (no equirectangular Earth texture in reference pack)
class_name ExteriorView
extends Node3D

var sun_dir := Vector3(-0.62, 0.28, 0.73).normalized()
var moon_mesh: MeshInstance3D
var earth_mesh: MeshInstance3D
var _moon_mat: ShaderMaterial
var _earth_mat: ShaderMaterial
var _elapsed: float = 0.0


func build() -> void:
	# Slightly brighter grazing solar angle from upper-left-back so the sunlit lunar horizon pops clearly.
	sun_dir = Vector3(-0.35, 0.52, 0.78).normalized()
	_build_environment_and_sun()
	_build_starfield()
	_build_moon_placeholder()
	_build_earth_placeholder()


func _process(delta: float) -> void:
	_elapsed += delta
	# Subtle low-lunar-orbit drift beneath the cabin window
	if moon_mesh:
		moon_mesh.rotation.y = _elapsed * 0.0022
		moon_mesh.rotation.x = _elapsed * 0.0007
	if earth_mesh:
		earth_mesh.rotation.y = _elapsed * 0.0045


func _build_environment_and_sun() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.002, 0.003, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.30, 0.36)
	env.ambient_light_energy = 0.40
	var we := WorldEnvironment.new()
	we.name = "SpaceEnvironment"
	we.environment = env
	add_child(we)

	# Hard sunlight shining diagonally into the cabin window from upper-left-forward.
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.transform = Transform3D().looking_at(-sun_dir, Vector3.UP)
	sun.light_color = Color(1.0, 0.985, 0.96)
	sun.light_energy = 1.45
	sun.shadow_enabled = false   # Disabled in Wave 1 GLES3 pass to hit 60 FPS on emulator
	add_child(sun)


func _build_starfield() -> void:
	var star_count := 320
	var dot := BoxMesh.new()
	dot.size = Vector3(0.55, 0.55, 0.55)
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
	rng.seed = 203001
	for i in range(star_count):
		# Concentrate stars on the forward hemisphere visible outside the panoramic window
		var yaw := rng.randf_range(-1.35, 1.35)
		var pitch := rng.randf_range(-0.35, 1.15)
		var dist := rng.randf_range(310.0, 380.0)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var s := rng.randf_range(0.55, 1.45)
		var basis := Basis.from_scale(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, dir * dist))
		var bright := rng.randf_range(0.55, 1.0)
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
	add_child(mmi)


func _build_moon_placeholder() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 175.0
	sphere.height = 350.0
	sphere.radial_segments = 48
	sphere.rings = 24

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 sun_dir = vec3(-0.62, 0.28, 0.73);
varying vec3 v_world_normal;
varying vec3 v_local_pos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.05 + vec3(1.7, 9.2, 3.4);
		a *= 0.5;
	}
	return v;
}

float crater(vec3 d, vec3 c, float r) {
	float dist = length(d - c) / r;
	float bowl = smoothstep(0.0, 0.85, dist);
	float rim = exp(-pow((dist - 0.96) * 5.2, 2.0));
	return (bowl - 1.0) * 0.7 + rim * 0.55;
}

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_local_pos = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 d = normalize(v_local_pos);
	vec3 l = normalize(sun_dir);

	// Crisp crater bowls and rocky regolith contrast for polar horizon look
	float maria = fbm(d * 6.5);
	float regolith = fbm(d * 34.0);
	float micro = fbm(d * 110.0);

	// Prominent crater bowls echoing the lunar south pole / Shackleton rim
	float c1 = crater(d, normalize(vec3(0.06, 0.88, 0.47)), 0.14);
	float c2 = crater(d, normalize(vec3(-0.18, 0.85, 0.49)), 0.09);
	float c3 = crater(d, normalize(vec3(0.24, 0.84, 0.48)), 0.085);
	float c4 = crater(d, normalize(vec3(-0.08, 0.79, 0.60)), 0.07);
	float c5 = crater(d, normalize(vec3(0.16, 0.75, 0.64)), 0.06);
	float c6 = crater(d, normalize(vec3(-0.34, 0.80, 0.49)), 0.065);
	float c7 = crater(d, normalize(vec3(0.02, 0.73, 0.68)), 0.05);
	float c8 = crater(d, normalize(vec3(-0.24, 0.72, 0.65)), 0.045);
	float relief = c1 + c2 + c3 + c4 + c5 + c6 + c7 + c8;

	float albedo_v = mix(0.26, 0.74, smoothstep(0.26, 0.76, maria));
	albedo_v += (regolith - 0.5) * 0.34 + (micro - 0.5) * 0.22;
	albedo_v = clamp(albedo_v + relief * 0.30, 0.08, 0.92);

	// Approximate crater-rim shadowing and grazing raking light across the sunlit polar limb
	vec3 pert_n = normalize(n + vec3(relief * 0.55, -relief * 0.25, relief * 0.45));
	float ndl = max(dot(pert_n, l), 0.0);
	float limb_wrap = max(dot(n, l), 0.0);
	float lit = mix(pow(ndl, 0.60), pow(limb_wrap, 0.65), 0.40);

	// Deep shadowed crater floors stay dark (permanent shadow feel)
	float shadow_floor = smoothstep(-0.52, 0.12, relief);
	lit *= mix(0.22, 1.0, shadow_floor);

	vec3 gray = vec3(albedo_v * 0.98, albedo_v * 0.99, albedo_v * 1.02);
	ALBEDO = gray * (lit * 1.48 + 0.04);
}
"""
	_moon_mat = ShaderMaterial.new()
	_moon_mat.shader = shader
	_moon_mat.set_shader_parameter("sun_dir", sun_dir)

	moon_mesh = MeshInstance3D.new()
	moon_mesh.name = "MoonPlaceholder"
	moon_mesh.mesh = sphere
	moon_mesh.material_override = _moon_mat
	# Curved lunar horizon sweeping across the lower third of the window with sky gap below Earth
	moon_mesh.position = Vector3(2.0, -165.5, -128.0)
	add_child(moon_mesh)


func _build_earth_placeholder() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 4.6
	sphere.height = 9.2
	sphere.radial_segments = 40
	sphere.rings = 20

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 sun_dir = vec3(-0.62, 0.28, 0.73);
varying vec3 v_world_normal;
varying vec3 v_world_pos;
varying vec3 v_local_pos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.3, 0.1, 0.7));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(4.1, 2.3, 6.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local_pos = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 d = normalize(v_local_pos);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 l = normalize(sun_dir);

	// South-pole-up inversion (PRD §A4: from the lunar south pole Earth appears upside-down)
	float pole_lat = abs(d.y);
	float cont = fbm(d * 3.1 + vec3(0.8, 0.2, 1.4));
	float land_mask = smoothstep(0.50, 0.58, cont);
	float polar_ice = smoothstep(0.76, 0.86, pole_lat + (cont - 0.5) * 0.16);

	vec3 deep_ocean = vec3(0.03, 0.14, 0.36);
	vec3 shallow_ocean = vec3(0.07, 0.28, 0.52);
	vec3 ocean_col = mix(deep_ocean, shallow_ocean, smoothstep(0.35, 0.52, cont));

	vec3 land_col = mix(vec3(0.18, 0.34, 0.19), vec3(0.50, 0.45, 0.33), smoothstep(0.56, 0.78, cont));
	vec3 surf = mix(ocean_col, land_col, land_mask);
	surf = mix(surf, vec3(0.88, 0.92, 0.96), polar_ice);

	// Swirling cloud bands
	float swirl = fbm(d * 5.2 + vec3(d.z * 2.2, 0.4, -d.x * 2.2));
	float clouds = smoothstep(0.46, 0.72, swirl);
	surf = mix(surf, vec3(0.95, 0.97, 1.0), clouds * 0.84);

	// In-engine terminator driven purely by sun_dir
	float ndl = dot(n, l);
	float day = smoothstep(-0.08, 0.20, ndl);
	float lit = day * (0.28 + 0.92 * max(ndl, 0.0));

	// Subtle Rayleigh blue Fresnel atmosphere glow on sunlit limb
	float fres = pow(1.0 - max(dot(n, v), 0.0), 3.2);
	vec3 atmo = vec3(0.32, 0.62, 1.0) * fres * (0.25 + 0.95 * day) * 0.85;

	ALBEDO = surf * lit + atmo;
}
"""
	_earth_mat = ShaderMaterial.new()
	_earth_mat.shader = shader
	_earth_mat.set_shader_parameter("sun_dir", sun_dir)

	earth_mesh = MeshInstance3D.new()
	earth_mesh.name = "EarthPlaceholder"
	earth_mesh.mesh = sphere
	earth_mesh.material_override = _earth_mat
	# Framed cleanly in the upper-right bay of the panoramic window above the lunar limb
	earth_mesh.position = Vector3(4.5, 10.6, -92.0)
	# Invert orientation so south pole faces upward
	earth_mesh.rotation_degrees = Vector3(180.0, 28.0, 12.0)
	add_child(earth_mesh)
