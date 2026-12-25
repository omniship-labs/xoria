// Falling water. waterfall.gd lays the mesh: v is the time, in seconds, a drop
// takes from the lip to that point, so a pattern moving at one steady speed in v
// speeds up and stretches on its way down, as water does. Clear at the lip, it
// whitens as it takes in air and tears into strands. The same surface carries
// the foam lying on the pool where it lands.
//
// One see-through layer and up to five reads of one small picture; nothing
// here reads the scene's depth, which phones pay dearly for.
//   COLOR.r  how white the water is by then (0 clear, 1 all foam)
//   COLOR.g  how far it has broken into strands
//   COLOR.b  0 the falling sheet, 1 foam on the pool
//   COLOR.a  1, down to 0 where a fall thins away in the air
//   UV       sheet: metres across, seconds of falling. pool: metres from the foot
//   UV2      sheet: metres to the nearer edge, half the width. pool: 0 at the foot to 1 at the rim, a seed
shader_type spatial;
render_mode specular_disabled, cull_back, depth_draw_never;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D patterns : filter_linear_mipmap, repeat_enable;
uniform vec3 clear_colour : source_color = vec3(0.36, 0.62, 0.68);
uniform vec3 shade_colour : source_color = vec3(0.47, 0.67, 0.78);
uniform vec3 white_colour : source_color = vec3(0.93, 0.97, 1.0);
uniform float time_scale = 1.0;
// How far the game has faded the cliff it runs down out of the way of the
// fields in play (0 solid, 1 gone), as in painted.gdshader.
uniform float fade = 0.0;
// Where the drone is, in world space, and 1 while it flies: it parts the water,
// which stays parted for a little way below it.
global uniform vec4 xoria_drone;

varying vec3 world;
varying float bright;  // how much of the light it takes: foam lies open to the sky

void vertex() {
	// The sheet swells and flutters as pulses of water come down it.
	float t = UV.y - TIME * time_scale;
	float pulse = sin(t * 9.0 + UV.x * 4.0) + 0.6 * sin(t * 15.0 - UV.x * 7.0);
	VERTEX += NORMAL * pulse * 0.022 * COLOR.g * (1.0 - COLOR.b);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float now = TIME * time_scale;
	bright = COLOR.b > 0.5 ? 0.95 : 0.52;
	if (COLOR.b > 0.5) {
		// Foam carried outwards from the foot, thinning into a lace of bubbles. Two
		// copies take turns, each fading out before it has stretched too far.
		vec2 outward = UV / max(length(UV), 0.05);
		float turn_a = fract(now * 0.45);
		float turn_b = fract(now * 0.45 + 0.5);
		vec2 spot = UV * 0.5 + UV2.y;
		vec2 a = texture(patterns, spot - outward * turn_a * 0.22).bg;
		vec2 b = texture(patterns, spot + 0.37 - outward * turn_b * 0.22).bg;
		vec2 both = mix(a, b, abs(turn_a * 2.0 - 1.0));  // x the lace, y the churn
		float out_ = UV2.x;
		float foam = smoothstep(0.1, 0.5, both.x * 0.8 + both.y * 0.55 + 0.42 - out_ * 1.15);
		ALBEDO = mix(shade_colour, white_colour, clamp(0.85 + both.x + (both.y - 0.5) - 0.6 * out_, 0.0, 1.0));
		ALPHA = foam * (1.0 - smoothstep(0.55, 1.0, out_)) * 0.9 * (1.0 - fade);
	} else {
		float t = UV.y - now;
		float x = UV.x;
		// Neighbouring strands leave the lip a moment apart, so no line runs level across.
		float late = texture(patterns, vec2(x * 0.23, 0.35)).g * 0.5;
		float threads = texture(patterns, vec2(x * 0.55, (t + late) * 0.42)).r;
		float clumps = texture(patterns, vec2(x * 0.42 + 0.17, (t + late) * 0.75)).g;
		// Drops thrown clear of the sheet, a touch slower than the water behind them.
		float loose = texture(patterns, vec2(x * 1.3 + 0.5, (UV.y * 1.12 - now) * 1.3)).g;
		float water = 0.5 * threads + 0.5 * clumps;

		// Torn from the edges in, and through the middle further down.
		float edge = UV2.x / min(UV2.y, 0.42);
		float gone = mix(0.05, 0.3, COLOR.g) + (1.0 - smoothstep(0.0, 0.75, edge)) * mix(0.3, 0.6, COLOR.g);
		gone += (1.0 - COLOR.a) * 0.75;
		vec3 off = world - xoria_drone.xyz;
		float below = max(-off.y, 0.0);
		float parted = 1.0 - smoothstep(0.18, 0.42 + 0.1 * below, length(vec3(off.xz, max(off.y, 0.0))));
		gone += parted * (1.0 - smoothstep(0.4, 1.6, below)) * 1.2 * xoria_drone.w;
		float body = smoothstep(gone - 0.12, gone + 0.16, water);
		float drops = smoothstep(0.72, 0.86, loose) * COLOR.g * smoothstep(0.0, 0.3, edge) * COLOR.a;

		float gust = max(wind_gust(world, TIME), 0.0);
		float white = clamp(COLOR.r * 0.5 + (water - 0.5) * 1.7 + 0.08 * gust, 0.0, 1.0);
		vec3 thin = mix(clear_colour, shade_colour, clamp(COLOR.r * 1.5, 0.0, 1.0));
		ALBEDO = mix(mix(thin, white_colour, white), white_colour, drops * 0.7);
		ALPHA = clamp(body * mix(0.72, 0.95, max(white, COLOR.r)) + drops * 0.5, 0.0, 0.97)
				* smoothstep(0.0, 0.12, UV.y) * (1.0 - fade);
		// Ropes of water stand out from the sheet and take the light on one side.
		float beside = texture(patterns, vec2(x * 0.42 + 0.17 + 0.03, (t + late) * 0.75)).g;
		NORMAL = normalize(NORMAL + TANGENT * (clumps - beside) * 1.6);
	}
	ROUGHNESS = 0.6;
}

// Light goes into falling water and comes out all round, so it wraps round the
// sheet and its shaded side is never dark.
void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * facing * facing * mix(0.35, 1.0, ATTENUATION) * bright;
}
