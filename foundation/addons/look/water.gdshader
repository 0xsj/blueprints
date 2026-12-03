// Stylised water: gentle faceted waves, a colour that lightens over shallows,
// and a foam line along the shore. The shore comes from a small map the game
// supplies, so nothing is read back from the screen and it stays cheap on
// phones.
shader_type spatial;
render_mode blend_mix, cull_back, shadows_disabled;

// Red channel: 0 over deep water rising to 1 at the waterline.
uniform sampler2D shore_map : filter_linear, repeat_disable;
// The ground area the shore map covers: its corner and its size, in metres.
uniform vec2 map_origin = vec2(0.0);
uniform vec2 map_size = vec2(1.0);
uniform vec3 deep_color : source_color = vec3(0.16, 0.45, 0.66);
uniform vec3 shallow_color : source_color = vec3(0.42, 0.80, 0.82);
uniform vec3 foam_color : source_color = vec3(0.97, 0.99, 1.0);
uniform float wave_height = 0.035;
uniform float wave_speed = 1.0;
// 0 holds the water still, for reduced motion.
uniform float motion = 1.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float time = TIME * wave_speed * motion;
	float wave = sin(world_position.x * 1.3 + time) * cos(world_position.z * 1.1 + time * 0.8);
	wave += 0.5 * sin(world_position.x * 0.6 - world_position.z * 0.9 + time * 1.3);
	VERTEX.y += wave * wave_height;
}

void fragment() {
	vec2 uv = (world_position.xz - map_origin) / map_size;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float shore = texture(shore_map, clamp(uv, 0.0, 1.0)).r * inside;

	vec3 color = mix(deep_color, shallow_color, smoothstep(0.05, 0.85, shore));
	float ripple = sin(TIME * 1.4 * motion + world_position.x * 2.1 + world_position.z * 2.6);
	float foam = smoothstep(0.87, 0.94, shore + ripple * 0.03);
	color = mix(color, foam_color, foam * 0.75);

	// One normal per triangle, taken from the wave shape, keeps the surface
	// faceted like the land.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ALBEDO = color;
	ROUGHNESS = 0.22;
	SPECULAR = 0.45;
	// Open water is solid, so nothing beneath it shows as a patch; only the
	// shallows let the seabed through.
	ALPHA = mix(1.0, 0.7, smoothstep(0.15, 0.9, shore)) + foam * 0.3;
}
