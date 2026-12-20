// A turf hut's door: plain wood by day while the stargazers sleep, warm
// lamplight from inside at night. standing_stones_night.gd sets `lit`.
// Works in Compatibility.
shader_type spatial;
render_mode specular_disabled;

uniform float lit = 0.0;

#include "res://assets/art/painted_light.gdshaderinc"

void fragment() {
	float flicker = 0.9 + 0.1 * sin(TIME * 7.0 + sin(TIME * 2.3) * 3.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0, 0.72, 0.38), lit);
	EMISSION = vec3(1.0, 0.62, 0.3) * lit * flicker * 1.4;
	ROUGHNESS = 1.0;
}
