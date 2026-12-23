// Where the low mist lies and what it looks like, shared by the raymarched
// mist (ground_mist.gdshader) and a phone's sheets (ground_mist_sheets.gdshader).

// How much mist there is at all (0 at night with no moon, or none).
uniform float amount = 1.0;
// 0 at the play view (seams and rim only), 1 on flights and in Explore.
uniform float scenic = 1.0;
uniform vec3 lit_colour : source_color = vec3(0.9, 0.91, 0.94);
uniform vec3 shade_colour : source_color = vec3(0.66, 0.72, 0.82);
uniform float clock = 0.0;
// How thick the mist lies (metres for its density to fall to a third).
uniform float thickness = 1.1;
uniform float half_board = 18.0;
uniform float land_size = 12.0;
uniform float island_radius = 29.0;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// How far a point is from the nearest seam between lands, or the board's edge.
float seam_distance(vec2 xz) {
	vec2 q = abs(mod(xz + half_board, land_size) - land_size * 0.5);
	return land_size * 0.5 - max(q.x, q.y);
}

// Where mist may lie at all, 0 to 1 (see mist_mask in atmosphere.gd).
float mask(vec2 xz) {
	float r = length(xz);
	float outside = max(abs(xz.x), abs(xz.y)) - half_board;
	// Thick past the board, out to the rim and a little over it.
	float rim = smoothstep(-1.0, 3.0, outside) * (1.0 - smoothstep(island_radius + 2.0, island_radius + 8.0, r));
	// Along the seams between lands, in a narrow band.
	float seam = (1.0 - smoothstep(0.4, 1.6, seam_distance(xz))) * 0.7;
	float play = max(rim, seam);
	// Scenic views: thin banks over the lands as well.
	return max(play, scenic * 0.55 * (1.0 - smoothstep(island_radius, island_radius + 8.0, r)));
}

// How much mist may lie over a spot (mask and drifting banks), 0 to 1.
float cover(vec2 xz) {
	float m = mask(xz);
	if (m <= 0.001) {
		return 0.0;
	}
	vec2 q = xz * 0.16 + vec2(clock * 0.07, clock * 0.03);
	float n = noise(q) * 0.65 + noise(q * 2.3 + vec2(5.1, 1.3)) * 0.35;
	// Banks and gaps, softly.
	return m * smoothstep(0.32, 0.78, n);
}

// The ground the mist lies on: the board, and past the rim it sinks, so the
// mist pours over the edge.
float floor_at(vec2 xz) {
	return -max(length(xz) - island_radius, 0.0) * 1.2 - 0.3;
}
