// A flat-coloured material whose upper parts lean back and forth, for trees
// and plants. The base of the mesh stays put; the higher a vertex is above
// the mesh's origin, the further it moves.
shader_type spatial;
render_mode cull_back;

uniform vec3 albedo : source_color = vec3(1.0);
uniform float strength = 0.06;
uniform float speed = 1.5;
// 0 holds everything still, for reduced motion.
uniform float motion = 1.0;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Each plant is out of step with its neighbours because the phase comes
	// from where it stands.
	float lean = sin(TIME * speed * motion + world.x * 0.9 + world.z * 1.3);
	float reach = max(VERTEX.y, 0.0) * strength * motion;
	VERTEX.x += lean * reach;
	VERTEX.z += lean * reach * 0.6;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
