// What pours over the island's rim besides water: sand off the rust wastes'
// dunes, powder snow blown off the ridge's cornice, the heath's mist. The mesh
// comes from waterfall.gd, so its numbers are those of falling_water.gdshader:
//   COLOR.g  how far it has broken into strands
//   COLOR.a  1, down to 0 where it thins away in the air
//   UV       metres across, seconds of falling
//   UV2      metres to the nearer edge, half the width
// One see-through layer, four reads of one small picture. Works in Compatibility.
shader_type spatial;
render_mode specular_disabled, cull_disabled, depth_draw_never;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D patterns : filter_linear_mipmap, repeat_enable;
uniform vec3 light_colour : source_color = vec3(0.86, 0.56, 0.34);
uniform vec3 dark_colour : source_color = vec3(0.66, 0.36, 0.22);
uniform float time_scale = 1.0;
uniform float thickness = 1.0;  // 1 hides what is behind it
uniform float grain = 1.0;      // how much single grains show, 0 for mist
uniform float drift = 0.0;      // metres the wind carries it at the foot
uniform float softness = 0.12;  // how gently its strands end
uniform float gathers = 0.25;   // seconds it takes to show, from where it begins
uniform float feather = 0.5;    // metres from its sides over which it thins
uniform float strength = 1.0;   // all of it at once: the heath's mist is thicker at night

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float loose = COLOR.g * COLOR.g;
	VERTEX += WIND_DIR * max(wind_gust(world, TIME), 0.0) * drift * loose;
	VERTEX += NORMAL * sin((UV.y - TIME * time_scale) * 6.0 + UV.x * 3.0) * 0.02 * COLOR.g;
}

void fragment() {
	float now = TIME * time_scale;
	float t = UV.y - now;
	float x = UV.x;
	float late = texture(patterns, vec2(x * 0.19, 0.61)).g * 0.6;
	float threads = texture(patterns, vec2(x * 0.7, (t + late) * 0.3)).r;
	float clumps = texture(patterns, vec2(x * 0.3 + 0.4, (t + late) * 0.5)).g;
	float grains = texture(patterns, vec2(x * 3.1 + 0.2, (UV.y * 1.05 - now) * 2.3)).g;
	float body = 0.45 * threads + 0.55 * clumps;
	// Mist has no strands: soft banks, rolling as they sink.
	float banks = 0.6 * texture(patterns, vec2(x * 0.07 + 0.02 * sin(now), t * 0.11)).g
			+ 0.4 * texture(patterns, vec2(x * 0.13 + 0.5, t * 0.19 + 0.3)).g;
	body = mix(banks, body, min(grain * 2.0, 1.0));

	// Thick and whole at the lip, torn into veils from the edges in.
	float edge = UV2.x / min(UV2.y, feather);
	float gone = mix(-0.15, 0.36, COLOR.g) + (1.0 - smoothstep(0.0, 0.9, edge)) * mix(0.35, 0.6, COLOR.g);
	gone += (1.0 - COLOR.a) * 0.8;
	float there = smoothstep(gone - softness, gone + softness + 0.12, body + (grains - 0.5) * 0.35 * grain);
	float stray = smoothstep(0.8, 0.9, grains) * COLOR.g * COLOR.a * smoothstep(0.0, 0.25, edge) * grain;

	ALBEDO = mix(dark_colour, light_colour, clamp(0.55 + (body - 0.5) * 1.3 + (grains - 0.5) * 0.7 * grain, 0.0, 1.0));
	ALPHA = clamp(there * mix(thickness, thickness * 0.72, COLOR.g) + stray * 0.6 * thickness, 0.0, 1.0)
			* smoothstep(0.0, gathers, UV.y) * strength;
	ALPHA *= mix(smoothstep(0.0, 1.0, edge), 1.0, min(grain * 2.0, 1.0));
	ROUGHNESS = 1.0;
}

// Loose grains take the light from all round, so the far side is never dark.
void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(0.45, 0.8, facing) * mix(0.45, 1.0, ATTENUATION);
}
