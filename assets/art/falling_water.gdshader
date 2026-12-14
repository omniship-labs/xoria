// Falling water: the painted fall scrolls down, a little faster at the
// edges' streaks, and brightens in the wind's gusts like spray catching light.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float speed = 0.9;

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
	ALBEDO = mix(a, b, 0.35) * (1.05 + 0.12 * gust);
	ROUGHNESS = 0.6;
}
