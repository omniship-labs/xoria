shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
// Low mist lying on the island (art bible: layered mist, edges lost in mist),
// drawn on a few level sheets over the board. It pools along the seams between
// the lands, thickest round the island's rim and pouring over its edge. At the
// play view only that, so the fields stay crisp; on flights, in Explore and at
// the title (scenic 1) it also drifts in thin banks across the lands.
//
// Sheets are hidden by whatever stands in front of them, like any surface, so
// the mist never reads the picture's depth. Raymarching it did, and cost a
// phone and a MacBook Pro over a quarter of the frame (issue #71).
//
// COLOR.r holds how much mist a sheet stands for (its share of the layer, in
// metres of full mist) and COLOR.g how high it lies, 0 to 1, for its colour.

#include "ground_mist.gdshaderinc"

varying vec2 spot;
varying float bank;

void vertex() {
	spot = VERTEX.xz;
	// They roll gently, more the higher they lie, so they never cut a slope or
	// a wall in a level line.
	VERTEX.y *= 0.7 + 0.6 * noise(spot * 0.31 + 7.7);
	VERTEX.y += floor_at(spot);
	// The banks are metres wide, so each corner reads them once.
	vec2 q = spot * 0.16 + vec2(clock * 0.07, clock * 0.03);
	bank = noise(q) * 0.65 + noise(q * 2.3 + vec2(5.1, 1.3)) * 0.35;
}

void fragment() {
	float c = mask(spot) * smoothstep(0.32, 0.78, bank);
	// A slanting look passes through more of the layer, up to a point, and a
	// sheet seen edge on fades out before it shows as a line.
	vec3 to_eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float down = abs(to_eye.y);
	float through = min(1.0 / max(down, 0.001), 4.0) * smoothstep(0.02, 0.2, down);
	// Thin right at the lens, so a low drone never flies blind.
	float lens = smoothstep(0.5, 3.0, length(VERTEX));
	ALBEDO = mix(shade_colour, lit_colour, COLOR.g);
	ALPHA = 1.0 - exp(-c * amount * COLOR.r * through * lens * 0.55);
}
