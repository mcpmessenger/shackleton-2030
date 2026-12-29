# Shackleton 2030 — Visual Pass (0.2.1): one photographic grade + shared look-dev shaders.
# Every WorldEnvironment in the game (cabin, beats 1-5, mission select) calls VisualGrade.apply()
# so the whole game shares a single ACES filmic tonemap and exposure.
# Style law: SpaceX graphics language — stark white vehicle, black space, one muted blue accent.
# Visual only: nothing here touches gameplay, physics, input, camera or content.
class_name VisualGrade
extends RefCounted

# One exposure for the whole game (ACES filmic). Tuned once against the cabin window view.
const TONEMAP := Environment.TONE_MAPPER_ACES
const EXPOSURE := 1.30
const WHITE := 6.0

# Muted blue accent family (matches cabin _mat_accent / UI accent).
const ACCENT_BLUE := Color(0.29, 0.52, 0.75)


static func apply(env: Environment) -> void:
	env.tonemap_mode = TONEMAP
	env.tonemap_exposure = EXPOSURE
	env.tonemap_white = WHITE


# ---------------------------------------------------------------------------
# Vehicle hull: subtle metalness + 1.83 m Starship ring seams in the material
# (FACTS.md "Ringwatchers" detail). y_offset maps the mesh-local Y onto the
# vehicle station so seams land on multiples of 1.83 m from the aft end.
# ---------------------------------------------------------------------------
const HULL_SHADER_CODE := """
shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.93, 0.94, 0.96);
uniform float rough = 0.36;
uniform float metal = 0.22;
uniform float y_offset = 0.0;
uniform float seam_on = 1.0;
uniform float seam_pitch = 1.83;
uniform sampler2D hull_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float has_hull_tex = 0.0;

varying float v_y;
varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	v_y = VERTEX.y + y_offset;
}

void fragment() {
	float cell = v_y / seam_pitch;
	float d = abs(fract(cell + 0.5) - 0.5) * seam_pitch; // metres to nearest ring seam
	float w = max(fwidth(v_y), 1e-4);
	float seam = 1.0 - smoothstep(0.018, 0.018 + max(w * 1.25, 0.022), d);
	// keep seams legible at range without aliasing into stripes
	seam *= seam_on * clamp(0.09 / w, 0.35, 1.0);
	// per-ring sheet variation (rolled-steel rings are never perfectly matched)
	float ring_id = floor(cell + 0.5);
	float sheet = fract(sin(ring_id * 12.9898) * 43758.5453);
	vec3 col = base_color * (0.982 + 0.036 * sheet);
	if (has_hull_tex > 0.5) {
		float ang = atan(v_local.x, v_local.z) / 6.2831853 + 0.5;
		vec3 tex_c = texture(hull_tex, vec2(ang * 4.0, v_y * 0.14)).rgb;
		col *= mix(vec3(1.0), tex_c, 0.55);
	}
	col *= 1.0 - seam * 0.22;
	// Subtle lunar regolith dust gradient near the lander base & legs (y < 6 m)
	float dust = (1.0 - smoothstep(0.5, 6.2, v_y)) * 0.24;
	col = mix(col, vec3(0.46, 0.46, 0.48), dust);
	ALBEDO = col;
	METALLIC = metal * (1.0 - dust * 1.8);
	ROUGHNESS = clamp(rough + (sheet - 0.5) * 0.08 + seam * 0.18 + dust * 0.85, 0.04, 1.0);
	SPECULAR = 0.5;
}
"""

static var _hull_shader: Shader


static func make_hull_material(col: Color, rough: float, metal: float, y_offset: float, seams: bool = true) -> ShaderMaterial:
	if _hull_shader == null:
		_hull_shader = Shader.new()
		_hull_shader.code = HULL_SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = _hull_shader
	m.set_shader_parameter("base_color", Color(col.r, col.g, col.b))
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("y_offset", y_offset)
	m.set_shader_parameter("seam_on", 1.0 if seams else 0.0)
	var hull_tex := ResourceLoader.load("res://assets/textures/hull_exterior_albedo.png") as Texture2D
	if hull_tex != null:
		m.set_shader_parameter("hull_tex", hull_tex)
		m.set_shader_parameter("has_hull_tex", 1.0)
	return m


static func make_interior_wall_material(tint: Color = Color(0.95, 0.92, 0.88)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.64
	m.metallic = 0.08
	var alb := ResourceLoader.load("res://assets/textures/interior_wall_albedo.png") as Texture2D
	if alb != null:
		m.albedo_texture = alb
	var rgh := ResourceLoader.load("res://assets/textures/interior_wall_roughness.png") as Texture2D
	if rgh != null:
		m.roughness_texture = rgh
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	return m


static func make_floor_tread_material(tint: Color = Color(0.84, 0.86, 0.89)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.54
	m.metallic = 0.42
	var alb := ResourceLoader.load("res://assets/textures/floor_tread_albedo.png") as Texture2D
	if alb != null:
		m.albedo_texture = alb
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.75, 0.75, 0.75)
	return m


# ---------------------------------------------------------------------------
# Engine plume: additive glow on the existing plume cone (no particles).
# Bright core at the nozzle, cool falloff down the plume, soft view-angle edge.
# ---------------------------------------------------------------------------
const PLUME_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.92, 0.80);
uniform vec3 tail_color : source_color = vec3(0.45, 0.62, 1.0);
uniform float half_h = 14.0;
uniform float intensity = 1.6;
uniform float flicker_rate = 23.0;

varying float v_t;

void vertex() {
	v_t = clamp((half_h - VERTEX.y) / (2.0 * half_h), 0.0, 1.0); // 0 at nozzle, 1 at tail
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(facing, 1.4);
	float along = pow(1.0 - v_t, 1.7);
	float flick = 0.88 + 0.12 * sin(TIME * flicker_rate + v_t * 9.0) * sin(TIME * flicker_rate * 0.61 + 1.7);
	vec3 col = mix(tail_color, core_color, smoothstep(0.15, 0.9, 1.0 - v_t));
	ALBEDO = col * edge * along * intensity * flick;
}
"""

# Nozzle bloom: camera-facing additive radial sprite (a single quad).
const GLOW_SPRITE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.90, 0.74);
uniform float intensity = 1.2;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float g = pow(clamp(1.0 - r, 0.0, 1.0), 2.4);
	float flick = 0.9 + 0.1 * sin(TIME * 31.0) * sin(TIME * 17.3 + 0.8);
	ALBEDO = glow_color * g * intensity * flick;
}
"""

static var _plume_shader: Shader
static var _glow_shader: Shader


static func make_plume_material(half_height: float, core: Color, tail: Color, intensity: float) -> ShaderMaterial:
	if _plume_shader == null:
		_plume_shader = Shader.new()
		_plume_shader.code = PLUME_SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = _plume_shader
	m.set_shader_parameter("half_h", half_height)
	m.set_shader_parameter("core_color", Color(core.r, core.g, core.b))
	m.set_shader_parameter("tail_color", Color(tail.r, tail.g, tail.b))
	m.set_shader_parameter("intensity", intensity)
	return m


# Adds a nozzle glow sprite + flickering point light as children of an existing plume mesh.
# Both inherit the plume's visibility, so they only exist on screen while the beat lights the engines.
static func dress_plume(plume: MeshInstance3D, nozzle_local_y: float, glow_size: float, glow_col: Color, light_range: float, light_energy: float) -> void:
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SPRITE_SHADER_CODE
	var q := QuadMesh.new()
	q.size = Vector2(glow_size, glow_size)
	var gm := ShaderMaterial.new()
	gm.shader = _glow_shader
	gm.set_shader_parameter("glow_color", Color(glow_col.r, glow_col.g, glow_col.b))
	var sprite := MeshInstance3D.new()
	sprite.name = "NozzleGlow"
	sprite.mesh = q
	sprite.material_override = gm
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.position = Vector3(0.0, nozzle_local_y, 0.0)
	plume.add_child(sprite)

	var light := EngineFlickerLight.new()
	light.name = "PlumeLight"
	light.position = Vector3(0.0, nozzle_local_y - glow_size * 0.15, 0.0)
	light.light_color = glow_col
	light.base_energy = light_energy
	light.light_energy = light_energy
	light.omni_range = light_range
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	plume.add_child(light)


# ---------------------------------------------------------------------------
# Earth atmosphere rim: thin additive fresnel shell in the muted blue accent family.
# Peaks just inside the shell silhouette and fades to zero at it (no hard ring),
# brighter on the day side and carried softly across the terminator.
# ---------------------------------------------------------------------------
const ATMO_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 rim_color : source_color = vec3(0.31, 0.53, 0.78);
uniform vec3 sun_dir = vec3(-0.78, 0.24, 0.58);
uniform float intensity = 1.1;

varying vec3 v_world_normal;
varying vec3 v_world_pos;

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 4.0) * smoothstep(0.0, 0.10, ndv);
	float day = smoothstep(-0.30, 0.35, dot(n, normalize(sun_dir)));
	ALBEDO = rim_color * rim * (0.10 + 0.90 * day) * intensity;
}
"""

static var _atmo_shader: Shader


static func make_atmosphere_shell(radius: float, sun_dir: Vector3, intensity: float = 1.1) -> MeshInstance3D:
	if _atmo_shader == null:
		_atmo_shader = Shader.new()
		_atmo_shader.code = ATMO_SHADER_CODE
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	var m := ShaderMaterial.new()
	m.shader = _atmo_shader
	m.set_shader_parameter("sun_dir", sun_dir.normalized())
	m.set_shader_parameter("intensity", intensity)
	var mi := MeshInstance3D.new()
	mi.name = "AtmosphereRim"
	mi.mesh = sphere
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
