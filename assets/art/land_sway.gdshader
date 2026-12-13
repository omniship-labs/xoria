// Wind in the pines. The foot of a tree stays still and the crown moves most;
// each tree has its own phase from where it stands. Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform float cut = 0.0; // alpha clip, 0 for solid parts
uniform float sway = 0.13; // metres at the top of a 10 m pine
uniform float flutter = 0.0; // extra shiver for needle cards

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = pow(clamp(VERTEX.y / 10.0, 0.0, 1.2), 1.6);
	float phase = foot.x * 0.45 + foot.z * 0.3;
	float gust = sin(TIME * 1.1 + phase) + 0.35 * sin(TIME * 2.3 + phase * 1.7);
	vec3 push = vec3(1.0, 0.0, 0.4) * gust * sway * bend;
	push += vec3(0.0, 1.0, 0.6) * sin(TIME * 4.0 + dot(world, vec3(3.1, 2.3, 4.2))) * flutter * bend;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	vec4 base = textured ? texture(albedo, UV) : vec4(1.0);
	ALBEDO = base.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	if (cut > 0.0) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
