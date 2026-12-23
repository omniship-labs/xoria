// Snow underfoot in the wind: with each gust, thin drifts of loose snow run
// across the ground. Works in Compatibility.
shader_type spatial;
render_mode specular_disabled;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap;

varying vec3 world;

#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 base = texture(albedo, UV).rgb;
	float along = dot(world.xz, WIND_DIR.xz);
	float across = dot(world.xz, vec2(-WIND_DIR.z, WIND_DIR.x));
	// Long thin streaks, stretched along the wind and carried by it.
	float streak = noise(vec2((along - TIME * 3.2) * 0.45, across * 2.6 + sin(along * 0.5) * 0.8));
	streak *= noise(vec2((along - TIME * 4.5) * 1.3, across * 6.0));
	float gust = clamp(wind_gust(world, TIME), 0.0, 1.0);
	ALBEDO = mix(base, vec3(0.86, 0.89, 0.95), smoothstep(0.2, 0.6, streak) * (0.25 + 0.75 * gust) * 0.85);
	ROUGHNESS = 1.0;
}
