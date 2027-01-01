# Shackleton 2030 — Screen-space first-person visor sheen (0.16.0).
# Samples the already-rendered frame via hint_screen_texture (zero extra
# SubViewports or cameras). Edge-weighted warm gold reflection, weakest at
# center; bright strengthens it, shadow fades it. Renders below HUD panels.
class_name VisorSheen
extends RefCounted

const SHEEN_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = smoothstep(0.22, 0.92, r);
	vec2 refl_uv = clamp(SCREEN_UV - p * 0.045 * edge, vec2(0.002), vec2(0.998));
	vec3 c0 = textureLod(screen_tex, refl_uv, 2.2).rgb;
	vec3 c1 = textureLod(screen_tex, clamp(SCREEN_UV + vec2(-p.x, p.y) * 0.025, vec2(0.002), vec2(0.998)), 3.0).rgb;
	vec3 scene_col = mix(c0, c1, 0.35);
	float luma = dot(scene_col, vec3(0.2126, 0.7152, 0.0722));
	float bright = smoothstep(0.05, 0.72, luma);
	vec3 neutral_tint = vec3(0.94, 0.97, 1.0);
	vec3 tinted = mix(scene_col * neutral_tint, neutral_tint * (0.40 + 0.60 * luma), 0.55);
	float rim_fade = 1.0 - smoothstep(0.90, 1.0, r);
	ALBEDO = tinted;
	ALPHA = clamp(edge * (0.02 + 0.48 * bright) * intensity, 0.0, 0.48) * rim_fade;
}
"""


static func attach(parent: Node3D, layer_mask: int = 1) -> MeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2(0.82, 0.82)
	var sh := Shader.new()
	sh.code = SHEEN_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -10
	mat.set_shader_parameter("intensity", 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "VisorSheen"
	mi.mesh = qm
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, -0.35)
	mi.layers = layer_mask
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
