// The standing stones' heath. By day the night shows through in the shadows:
// wherever a stone's shadow falls, the ground is deep blue and starry, with
// stars that twinkle (decision, 15 Dec). The game's sun is the one light that
// casts shadows, so its attenuation tells shadow from sun. At night the
// shadows are plain again. standing_stones_night.gd sets `day`.
// Works in Compatibility.
shader_type spatial;
render_mode specular_disabled;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
// 1 in full day, 0 at night: how much of the night shows in the shadows.
uniform float day = 1.0;

varying vec3 world;

#define PAINTED_OWN_LIGHT
#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Small stars on a 0.12 m grid of cells, each with its own twinkle.
float stars(vec2 at, float time) {
	vec2 cell = floor(at / 0.12);
	vec2 inside = fract(at / 0.12) - 0.5;
	float h = hash(cell);
	if (h < 0.8) {
		return 0.0;
	}
	vec2 off = vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5;
	float d = length(inside - off * 0.6);
	float twinkle = 0.55 + 0.45 * sin(time * (1.5 + 3.0 * h) + h * 40.0);
	return smoothstep(0.14, 0.0, d) * twinkle;
}

void fragment() {
	vec4 still = texture(albedo, UV);
	float green = clamp((still.g - still.r) * 6.0, 0.0, 1.0);
	float gust = wind_gust(world, TIME);
	ALBEDO = still.rgb * (1.0 + gust * mix(0.05, 0.3, green));
	ROUGHNESS = 1.0;
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += painted_diffuse(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL);
	// Only the sun's shadows on ground that faces it: the night inside them.
	float shade = (1.0 - ATTENUATION) * smoothstep(0.05, 0.3, facing) * day;
	if (shade > 0.001) {
		vec3 sky = vec3(0.02, 0.03, 0.09) + vec3(0.25, 0.22, 0.45) * stars(world.xz, TIME);
		SPECULAR_LIGHT += sky * shade * 3.0;
	}
}
