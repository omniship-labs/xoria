// The rainbow in the Bright Fall's spray: soft bands, red outside and violet
// inside, faint at the ends of the arc. It glows a little brighter when the
// mist thickens in a lull (see mist.gdshader) and flickers with the spray.
// Works in Compatibility. No haze on it: on added light the haze fills the
// whole quad.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/lull.gdshaderinc"

uniform float strength = 0.28;

void fragment() {
	float h = 0.78 * (1.0 - UV.y); // red (0) on the outside to violet inside
	vec3 band = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	float soft = sin(3.14159 * UV.y) * smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	float shimmer = 0.85 + 0.15 * sin(TIME * 3.0 + UV.x * 9.0);
	ALBEDO = band * soft * strength * shimmer * (0.6 + 0.6 * lull(TIME));
}
