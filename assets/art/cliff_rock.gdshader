// The island's cliffs and loose rocks (art/island/scripts/island_cliffs.py).
// The shape and its large painting are in the model: this adds the close detail,
// so the rock stays crisp with the drone right in front of it. One small tiling
// picture (rock_detail.png) lies over the walls and over the ledges' tops,
// by place, so it never stretches: chisel strokes, and how each tiny face leans.
// Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;  // where the rock folds over itself, a camera can look at its back

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool textured = true;  // false: the colour is on the corners
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float bumps = 0.55;  // how much the tiny faces lean: less for ice
uniform float strokes = 1.0;
uniform vec3 inner_light : source_color = vec3(0.0);  // light coming through, for ice

varying vec3 place;
varying vec3 facing;

#include "res://assets/art/corner_colour.gdshaderinc"
#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 base = textured ? texture(albedo, UV).rgb : corner_colour(COLOR.rgb, OUTPUT_IS_SRGB);
	// Round the island on the walls, straight down on the tops.
	vec2 flat_n = normalize(n.xz + vec2(1e-4, 0.0));
	vec3 side = vec3(-flat_n.y, 0.0, flat_n.x);
	float top = smoothstep(0.6, 0.85, abs(n.y));
	float round_ = abs(n.x) > abs(n.z) ? place.z : place.x;
	vec3 wall = texture(detail, vec2(round_, -place.y) / 1.6).rgb;
	vec3 level = texture(detail, place.xz / 1.6).rgb;
	vec3 d = mix(wall, level, top) - 0.5;
	base *= 1.0 + d.b * 1.5 * strokes;
	vec3 turned_x = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 bent = n + (mix(turned_x * d.r + vec3(0.0, 1.0, 0.0) * d.g, vec3(d.r, 0.0, d.g), top)) * 2.0 * bumps;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);
	ALBEDO = base;
	EMISSION = inner_light * base;
	ROUGHNESS = 1.0;
}
