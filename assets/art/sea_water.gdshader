// The pirate cove's water: its own colour from the depth beneath (vertex
// colour), rising and falling on the game's swell (game/world/swell.gdshaderinc,
// the same waves the rafts ride), with small ripples running downwind that
// sparkle where they catch the light, a slow tide (cove_tide), and the waves
// things make in it (water_waves.gdshaderinc). Inside the bay it rises as much as the
// rafts do; past the board's east edge the open sea runs higher.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://assets/art/wind.gdshaderinc"
#include "res://game/world/swell.gdshaderinc"
#include "res://game/world/water_waves.gdshaderinc"
#include "res://assets/art/cove_tide.gdshaderinc"

uniform float time_scale = 1.0;
uniform float bay_rise = 0.08;  // the rafts' field_swell, so they sit in it
uniform float sea_rise = 0.22;

varying vec3 world;
varying float lift;

float rise_at(vec3 local, vec3 w) {
	float amp = mix(bay_rise, sea_rise, smoothstep(6.0, 12.0, local.x));
	return xoria_swell_height(w.xz) * amp;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lift = rise_at(VERTEX, w);
	float e = 0.1;
	float dx = rise_at(VERTEX + vec3(e, 0, 0), w + vec3(e, 0, 0)) - lift;
	float dz = rise_at(VERTEX + vec3(0, 0, e), w + vec3(0, 0, e)) - lift;
	VERTEX.y += lift + cove_tide(TIME * time_scale);
	NORMAL = normalize(vec3(-dx / e, 1.0, -dz / e));
	world = w;
}

void fragment() {
	float along = dot(world, WIND_DIR);
	float t = TIME * time_scale;
	float ripple = sin(along * 9.0 - t * 3.0) * sin(world.x * 6.0 + world.z * 4.0 + t * 1.7);
	float gust = max(wind_gust(world, t), 0.0);
	float crest = clamp(lift / 0.15, -1.0, 1.0);  // crests a touch paler, troughs deeper
	vec3 waves = xoria_water_waves(world);
	ALBEDO = xoria_wave_colour(COLOR.rgb * (1.0 + 0.08 * ripple + 0.06 * gust + 0.08 * crest), waves);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-waves.x, 0.0, -waves.y, 0.0)).xyz);
	NORMAL_MAP = normalize(vec3(0.5 + 0.18 * ripple, 0.5 - 0.12 * ripple, 1.0));
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
