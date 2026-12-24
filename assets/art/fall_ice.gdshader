// A frozen waterfall: deep blue in the clefts between its columns, milky where
// they bulge, streaked down its length, with a hard glint off the wet-looking
// faces and snow lying where it levels out.
//   COLOR.r  how far the ice stands out (0 in a cleft, 1 on a column's front)
//   UV       metres across and metres down
shader_type spatial;

#define PAINTED_OWN_LIGHT
#include "res://assets/art/painted_light.gdshaderinc"

uniform sampler2D patterns : filter_linear_mipmap, repeat_enable;
uniform vec3 deep_colour : source_color = vec3(0.27, 0.50, 0.66);
uniform vec3 milky_colour : source_color = vec3(0.76, 0.88, 0.94);
uniform vec3 snow_colour : source_color = vec3(0.93, 0.96, 1.0);

varying vec3 up_face;

void vertex() {
	up_face = NORMAL;
}

void fragment() {
	float streak = texture(patterns, UV * vec2(0.6, 0.16)).r;
	float cloud = texture(patterns, UV * vec2(0.5, 0.35)).g;
	float milky = clamp(COLOR.r * 1.25 + (streak - 0.5) * 0.4 + (cloud - 0.5) * 0.3, 0.0, 1.0);
	float snow = smoothstep(0.55, 0.8, normalize(up_face).y + (cloud - 0.5) * 0.4);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(mix(deep_colour, milky_colour, max(milky, rim * 0.7)), snow_colour, snow);
	float beside = texture(patterns, UV * vec2(0.6, 0.16) + vec2(0.02, 0.0)).r;
	NORMAL = normalize(NORMAL + vec3((streak - beside) * 0.4, 0.0, 0.0));
	ROUGHNESS = mix(0.2, 0.9, snow);
}

void light() {
	DIFFUSE_LIGHT += painted_diffuse(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL);
	float glint = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), 70.0);
	SPECULAR_LIGHT += LIGHT_COLOR * glint * (1.0 - ROUGHNESS) * ATTENUATION * 0.5;
}
