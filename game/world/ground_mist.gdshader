shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
// Low mist lying on the island (art bible: layered mist, edges lost in mist),
// raymarched in a thin slab over the board. It pools along the seams between
// the lands, thickest round the island's rim and pouring over its edge. At
// the play view only that, so the fields stay crisp; on flights, in Explore
// and at the title (scenic 1) it also drifts in thin banks across the lands.
// The scene's depth stops every ray, so whatever stands in the mist rises out
// of it. The same few steps everywhere, fewer on phones and the web.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform int steps = 12;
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

varying vec3 world_cam;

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

// Where mist may lie at all, 0 to 1 (see mist_mask in ground_mist.gd).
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

// The mist thins upward as exp(-height / thickness) and has none under the
// ground. Its exact average over a straight piece of ray from height ha to hb
// above the ground, so a few long steps give the same mist as many short ones.
float layer_average(float ha, float hb) {
	float lo = min(ha, hb);
	float hi = max(ha, hb);
	if (hi <= 0.0) {
		return 0.0;
	}
	float l = max(lo, 0.0);
	if (hi - lo < 0.001) {
		return exp(-l / thickness);
	}
	// The share of the piece above the ground, and the average over it.
	float above = (hi - l) / (hi - lo);
	if (hi - l < 0.001) {
		return above * exp(-l / thickness);
	}
	return above * thickness * (exp(-l / thickness) - exp(-hi / thickness)) / (hi - l);
}

void vertex() {
	world_cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

vec2 box_hit(vec3 ro, vec3 rd, vec3 bmin, vec3 bmax) {
	vec3 inv = 1.0 / rd;
	vec3 t0 = (bmin - ro) * inv;
	vec3 t1 = (bmax - ro) * inv;
	vec3 tmin = min(t0, t1);
	vec3 tmax = max(t0, t1);
	return vec2(max(max(tmin.x, tmin.y), max(tmin.z, 0.0)), min(min(tmax.x, tmax.y), tmax.z));
}

void fragment() {
	if (amount <= 0.001) {
		discard;
	}
	vec3 ro = world_cam;
	vec4 wp = INV_VIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 rd = normalize(wp.xyz - ro);
	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
#endif
	vec4 vpos = INV_PROJECTION_MATRIX * ndc;
	vpos.xyz /= vpos.w;
	float scene_t = length(vpos.xyz);
	vec3 bmin = (MODEL_MATRIX * vec4(-0.5, -0.5, -0.5, 1.0)).xyz;
	vec3 bmax = (MODEL_MATRIX * vec4(0.5, 0.5, 0.5, 1.0)).xyz;
	vec2 hit = box_hit(ro, rd, min(bmin, bmax), max(bmin, bmax));
	float t0 = hit.x;
	float t1 = min(hit.y, scene_t);
	if (t1 <= t0) {
		discard;
	}
	float dt = (t1 - t0) / float(steps);
	float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float trans = 1.0;
	vec3 col = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		// One piece of the ray: the banks are read once in it (they change
		// slowly across the ground), the thinning with height worked out exactly.
		float ta = t0 + float(i) * dt;
		vec3 mid = ro + rd * (ta + dt * (0.25 + 0.5 * jitter));
		float c = cover(mid.xz);
		if (c > 0.001) {
			float f = floor_at(mid.xz);
			float ha = ro.y + rd.y * ta - f;
			float hb = ro.y + rd.y * (ta + dt) - f;
			// Thin right at the lens, so a low drone never flies blind.
			float lens = smoothstep(0.5, 3.0, ta + dt * 0.5);
			float depth = c * amount * lens * layer_average(ha, hb) * dt;
			float a = 1.0 - exp(-depth * 0.55);
			// Lighter on top, bluer in the hollows.
			float top = clamp(mid.y * 0.6 + 0.6, 0.0, 1.0);
			col += trans * a * mix(shade_colour, lit_colour, top);
			trans *= 1.0 - a;
			if (trans < 0.03) {
				break;
			}
		}
	}
	if (trans > 0.995) {
		discard;
	}
	ALBEDO = col / max(1.0 - trans, 0.001);
	ALPHA = 1.0 - trans;
}
