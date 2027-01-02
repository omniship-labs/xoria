// Grass, ferns, lianas and blossom on the island's cliffs
// (art/island/scripts/hanging.py). Their colours are on the corners; UV.x is how
// many metres a corner may sway and UV.y a number of the plant's own, so each
// moves in its own time. Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/drone_touch.gdshaderinc"
#include "res://assets/art/corner_colour.gdshaderinc"
#define PAINTED_OWN_LIGHT
#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = wind_gust(world, TIME);
	float shiver = sin(TIME * (2.2 + UV.y) + UV.y * 40.0 + world.y * 2.0);
	VERTEX += (WIND_DIR * (gust * 0.8 + shiver * 0.35) + vec3(0.0, shiver * 0.12, 0.0)) * UV.x;
	VERTEX += drone_touch(world, min(UV.x * 2.0, 0.2));
}

void fragment() {
	ALBEDO = corner_colour(COLOR.rgb, OUTPUT_IS_SRGB);
	ROUGHNESS = 1.0;
}

// A leaf is thin: light that falls on its far side glows through it, so none
// of them is ever black against the sky.
void light() {
	vec3 lit_side = dot(NORMAL, LIGHT) < 0.0 ? -NORMAL : NORMAL;
	vec3 soft = normalize(mix(LIGHT, lit_side, 0.75));
	DIFFUSE_LIGHT += painted_diffuse(soft, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL) * 1.35;
}
