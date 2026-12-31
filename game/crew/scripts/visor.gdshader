shader_type spatial;
render_mode cull_back;
// Gold mirror. The reflection is whatever the engine finds around it: here the
// astronaut's own ReflectionProbe (sky, terrain and structures in the scene).

uniform vec3 tint : source_color = vec3(1.0, 0.76, 0.33);
uniform float smoothness : hint_range(0.0, 1.0) = 0.97;

void fragment() {
	ALBEDO = tint;
	METALLIC = 1.0;
	ROUGHNESS = 1.0 - smoothness;
}
