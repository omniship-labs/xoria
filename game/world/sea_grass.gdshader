// Sea grass on the cove's floor (XoriaUnderWater), swaying with the swell, its
// roots in the shade and its tips in the light net. UV.y runs up a blade.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/under_water.gdshaderinc"

uniform vec3 light_colour : source_color = vec3(0.74, 0.93, 0.95);
uniform vec3 root : source_color = vec3(0.02, 0.15, 0.14);
uniform vec3 tip : source_color = vec3(0.2, 0.42, 0.27);

varying vec3 place;
varying float shade;

void vertex() {
	// The sheet's own space is the board's.
	float t = xoria_under_water.w;
	vec2 p = VERTEX.xz;
	float up = UV.y * UV.y;
	VERTEX.xz += (vec2(sin(t * 1.1 + p.x * 1.3 + p.y * 0.7), cos(t * 0.9 + p.y * 1.5)) * 0.07
		+ vec2(sin(t * 2.3 + p.x * 9.0), sin(t * 1.9 + p.y * 8.0)) * 0.02) * up;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = COLOR.r;
}

void fragment() {
	float net = xoria_light_net(place.xz / xoria_under_water.z, xoria_under_water.w);
	ALBEDO = mix(root, tip, UV.y) * light_colour * (0.75 + 0.5 * shade + net * 0.8 * UV.y);
}
