// Falling water: the painted fall scrolls down, a little faster at the
// edges' streaks, and brightens in the wind's gusts like spray catching light.
shader_type spatial;
render_mode specular_disabled, cull_disabled, depth_prepass_alpha;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float speed = 0.9;
// How far the game has faded the cliff it runs down out of the way of the
// fields in play (0 solid, 1 gone), as in painted.gdshader.
uniform float fade = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float streak = 0.85 + 0.3 * sin(UV.x * 31.0);
	vec2 flow = vec2(UV.x, UV.y + TIME * speed * streak);
	vec3 a = texture(albedo, flow).rgb;
	vec3 b = texture(albedo, flow * vec2(1.0, 0.6) + vec2(0.37, TIME * speed * 0.4)).rgb;
	float gust = max(wind_gust(world, TIME), 0.0);
	// Feathered, flickering edges: sheets of falling water are never ruler-straight.
	float edge = min(UV.x, 1.0 - UV.x);
	float flicker = 0.06 * sin(UV.y * 23.0 + TIME * 7.0) + 0.04 * sin(UV.y * 51.0 - TIME * 11.0);
	ALPHA = smoothstep(0.0, 0.2 + flicker, edge) * 0.92 * (1.0 - fade);
	// Whiter where the water is broken up: at the edges and as it nears the bottom.
	float white = clamp(0.5 - edge * 2.0, 0.0, 1.0) * 0.35;
	ALBEDO = mix(mix(a, b, 0.35), vec3(0.95, 0.97, 1.0), white) * (1.05 + 0.12 * gust);
	ROUGHNESS = 0.6;
}
