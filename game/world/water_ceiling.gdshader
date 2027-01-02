// The surface of the cove's water seen from under it (XoriaUnderWater). Water
// bends the light, so the whole sky above squeezes into a bright round window
// overhead, its rim broken up by the waves; further off the surface mirrors
// the deep.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/under_water.gdshaderinc"

uniform vec3 sky : source_color = vec3(0.78, 0.93, 0.96);
uniform vec3 deep : source_color = vec3(0.05, 0.33, 0.4);

varying vec3 world;

// How the small waves tilt the surface there.
vec2 tilt_at(vec2 p, float t) {
	vec2 sum = vec2(0.0);
	vec2 way = vec2(0.8, 0.6);
	float many = 2.1;
	float high = 0.1;
	for (int i = 0; i < 6; i++) {
		sum += way * cos(dot(p, way) * many + t * sqrt(many) * 1.7 + sum.x * 2.0) * high;
		way = vec2(way.x * -0.37 - way.y * 0.93, way.x * 0.93 - way.y * 0.37);
		many *= 1.62;
		high *= 0.8;
	}
	return sum;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = xoria_under_water.w;
	vec2 p = world.xz / xoria_under_water.z;
	vec3 look = normalize(world - CAMERA_POSITION_WORLD);
	vec2 tilt = tilt_at(p, t);
	vec3 up = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	// Steeper than about 41 degrees out of the water it sees the sky.
	float steep = dot(look, up);
	float window = smoothstep(0.56, 0.78, steep);
	float rim = smoothstep(0.5, 0.64, steep) * (1.0 - smoothstep(0.64, 0.85, steep));
	vec3 mirrored = deep * (0.9 + 1.6 * max(tilt.x + tilt.y, 0.0));
	float net = xoria_light_net(p * 0.8, t);
	ALBEDO = mix(mirrored, sky, window) + sky * (rim * 0.25 + net * 0.16 * (0.35 + window));
}
