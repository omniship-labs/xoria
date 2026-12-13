// Plants in the wind. The foot stays still and the top moves most.
// Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform float cut = 0.0; // alpha clip, 0 for solid parts
uniform float sway = 0.15; // metres the top moves in a gust
uniform float top = 10.0; // the plant's height in metres
uniform bool together = true; // one plant moves as one; false for baked grass
uniform float sheen = 0.0; // how much a gust pales the plant
varying float pale;
uniform float flutter = 0.0; // extra shiver for needle cards

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = pow(clamp(VERTEX.y / top, 0.0, 1.2), 1.6);
	float gust = wind_gust(together ? foot : world, TIME);
	pale = 1.0 + gust * sheen * bend;
	vec3 push = WIND_DIR * gust * sway * bend;
	push += vec3(0.0, 1.0, 0.6) * sin(TIME * 5.0 + dot(world, vec3(3.1, 2.3, 4.2))) * flutter * bend;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	vec4 base = textured ? texture(albedo, UV) : vec4(1.0);
	ALBEDO = base.rgb * COLOR.rgb * pale;
	ROUGHNESS = 1.0;
	if (cut > 0.0) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
