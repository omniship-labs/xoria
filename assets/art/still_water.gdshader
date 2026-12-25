// Pool and stream water: its own colour, with small ripples that run
// downwind and sparkle where they catch the light, and the waves things make in
// it (water_waves.gdshaderinc).
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://assets/art/wind.gdshaderinc"
#include "res://game/world/water_waves.gdshaderinc"

varying vec3 world;
// A mark landing nearby (the game's xoria_mark_push): a ring of ripples runs
// out across the water from it while the push lasts.
global uniform vec4 xoria_mark_push;
// How strong the ripples are: less on narrow water, where whole ripples
// would show as dark bands across it.
uniform float ripples = 1.0;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = dot(world, WIND_DIR);
	float ripple = sin(along * 9.0 - TIME * 3.0) * sin(world.x * 6.0 + world.z * 4.0 + TIME * 1.7) * ripples;
	float gust = max(wind_gust(world, TIME), 0.0);
	float from_mark = length(world.xz - xoria_mark_push.xz);
	float rings = sin(from_mark * 14.0 - TIME * 9.0) * abs(xoria_mark_push.w) * 2.5 * (1.0 - smoothstep(1.5, 4.5, from_mark));
	ripple += rings;
	vec3 waves = xoria_water_waves(world);
	ALBEDO = xoria_wave_colour(COLOR.rgb * (1.0 + 0.08 * ripple + 0.06 * gust), waves);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-waves.x, 0.0, -waves.y, 0.0)).xyz);
	NORMAL_MAP = normalize(vec3(0.5 + 0.18 * ripple, 0.5 - 0.12 * ripple, 1.0));
	ROUGHNESS = 0.15;
	SPECULAR = 0.6;
}
