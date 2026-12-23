shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
// Low mist lying on the island (art bible: layered mist, edges lost in mist),
// raymarched in a thin slab over the board. It pools along the seams between
// the lands, thickest round the island's rim and pouring over its edge. At
// the play view only that, so the fields stay crisp; on flights, in Explore
// and at the title (scenic 1) it also drifts in thin banks across the lands.
// The scene's depth stops every ray, so whatever stands in the mist rises out
// of it. The same few steps everywhere, fewer on the web;
// phones draw ground_mist_sheets.gdshader instead.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform int steps = 12;
#include "ground_mist.gdshaderinc"

varying vec3 world_cam;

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
