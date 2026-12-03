// A flickering flame: a cone that glows from a hot base to a bright tip and
// wavers. Meant for a cone mesh one unit tall, centred on its own origin.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform vec3 base_color : source_color = vec3(1.0, 0.33, 0.06);
uniform vec3 tip_color : source_color = vec3(1.0, 0.86, 0.32);
// 0 holds the flame still, for reduced motion.
uniform float motion = 1.0;

varying float rise;

void vertex() {
	rise = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The phase comes from where the flame stands, so neighbours differ.
	float phase = TIME * 7.0 * motion + world.x * 3.1 + world.z * 2.3;
	VERTEX.x += sin(phase) * 0.09 * rise * motion;
	VERTEX.z += cos(phase * 1.3) * 0.09 * rise * motion;
	VERTEX.y += rise * 0.14 * sin(phase * 1.7) * motion;
}

void fragment() {
	ALBEDO = mix(base_color, tip_color, rise);
}
