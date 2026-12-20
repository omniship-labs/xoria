// The shared painted material for a land's plain surfaces: logs, stones,
// walls, roofs, rocks. game/world/painted_material.gd puts it in place of
// the plain material each land comes with, so they take the painted light
// (painted_light.gdshaderinc) like the swaying plants and grounds do.
// Works in Compatibility.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform vec4 albedo_colour : source_color = vec4(1.0);
uniform bool vertex_colour = true;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float cut = 0.0; // alpha clip, 0 for solid parts
// How far the game has faded this prop out of the way of the fields in play
// (0 solid, 1 gone), as a dither so it stays in the opaque pass. A faded prop
// gets its own copy of the material (world.gd), as in land_sway.gdshader.
uniform float fade = 0.0;

#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	UV = UV * uv_scale.xy + uv_offset.xy;
}

void fragment() {
	if (fade > 0.0 && !IN_SHADOW_PASS) {
		ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
		int i = cell.x + cell.y * 4;
		float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
			3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		if ((bayer[i] + 0.5) / 16.0 < fade) {
			discard;
		}
	}
	vec4 base = albedo_colour;
	if (textured) {
		base *= texture(albedo, UV);
	}
	if (vertex_colour) {
		base *= COLOR;
	}
	ALBEDO = base.rgb;
	ROUGHNESS = 1.0;
	if (cut > 0.0) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
