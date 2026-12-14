shader_type spatial;
// A wall of soft light round the edge of the land to play in, in the mover's
// colour, fading as it rises. It stands up through trees and grass, so the
// land reads at a glance from the slanted play camera and from high above,
// on painted and grey lands alike. Never hazed. Works in Compatibility.

render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int land = 0;
// The same per-land state as the ground: x = glow (0..1).
uniform vec4 land_state[9];
uniform vec3 glow_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform float time_scale = 1.0;
// How strong the wall is at its foot.
uniform float strength = 0.85;

void fragment() {
	float glow = land_state[land].x;
	float pulse = 0.78 + 0.22 * sin(TIME * 2.4 * time_scale);
	float rise = 1.0 - UV.y; // 1 at the foot, 0 at the top
	float a = glow * strength * pulse * pow(rise, 0.9);
	// A solid line along the foot, so the edge itself is crisp.
	float foot = smoothstep(0.88, 0.95, rise);
	a += glow * 0.3 * foot;
	// A deeper shade low down reads on snow and morning light; the full
	// colour above reads at night.
	ALBEDO = mix(glow_colour, glow_colour * 0.62, foot);
	ALPHA = clamp(a, 0.0, 1.0);
}
