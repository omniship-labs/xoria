// Pool and stream water: its own colour, with small ripples that run
// downwind and sparkle where they catch the light.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://assets/art/wind.gdshaderinc"

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = dot(world, WIND_DIR);
	float ripple = sin(along * 9.0 - TIME * 3.0) * sin(world.x * 6.0 + world.z * 4.0 + TIME * 1.7);
	float gust = max(wind_gust(world, TIME), 0.0);
	ALBEDO = COLOR.rgb * (1.0 + 0.08 * ripple + 0.06 * gust);
	NORMAL_MAP = normalize(vec3(0.5 + 0.18 * ripple, 0.5 - 0.12 * ripple, 1.0));
	ROUGHNESS = 0.15;
	SPECULAR = 0.6;
}
