shader_type spatial;
render_mode cull_back;
// Opaque gold visor with a cheap built-in "reflection" (sky, horizon, two soft
// lamps) so it reads as a mirror in scenes without reflection probes.

uniform vec3 tint : source_color = vec3(0.86, 0.62, 0.22);
uniform float reflection : hint_range(0.0, 1.5) = 0.55;

void fragment() {
	vec3 r = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL));
	float sky = smoothstep(-0.06, 0.10, r.y);
	float ground = mix(0.34, 0.10, clamp(-r.y * 1.3, 0.0, 1.0));
	float env = mix(ground, mix(0.62, 0.14, clamp(r.y * 1.4, 0.0, 1.0)), sky);
	env += 1.6 * pow(max(dot(r, normalize(vec3(0.55, 0.65, -0.52))), 0.0), 90.0);
	env += 0.5 * pow(max(dot(r, normalize(vec3(-0.75, 0.25, -0.60))), 0.0), 30.0);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = tint * 0.55;
	METALLIC = 0.9;
	ROUGHNESS = 0.16;
	EMISSION = (tint * env + vec3(0.45, 0.5, 0.6) * fresnel * 0.5) * reflection;
}
