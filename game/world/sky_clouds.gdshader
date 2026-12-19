shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
// The clouds round the floating board, raymarched inside one flat box: the
// sea of cloud far below the island and living cloud banks round the play
// area, which roll and drift. At the start a white blanket lies over the
// world and parts from the middle to show the board (part 0 to 1). The scene's depth stops every ray, so the
// island, the lands and the mountains stay in front of what is behind them.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float density_scale = 1.2;
uniform int steps = 64;
// Phones: light each step from its own thickness, no samples toward the sun.
uniform bool lite = false;
// The cloud sea under the island. Off everywhere for now (frame cost); the banks and the opening blanket stay.
uniform bool sea = false;
uniform vec3 white : source_color = vec3(0.98, 0.97, 0.95);
uniform vec3 shade : source_color = vec3(0.5, 0.55, 0.68);
uniform vec3 sun_dir = vec3(0.85, 0.45, -0.25);
uniform float clock = 0.0;
// The sea of cloud the island floats on.
uniform float sea_level = -31.0;
uniform float sea_depth = 7.0;
// Cloud banks hugging the island round the play area (key art): how far out
// from the board's edge they reach, in metres.
uniform float bank_reach = 22.0;
uniform float half_board = 18.0;
uniform float island_radius = 29.0;
// The opening blanket: 0 closed over the world, 1 parted and gone.
uniform float part = 1.0;
uniform vec3 blanket_centre = vec3(0.0, 13.0, 0.0);
uniform vec3 blanket_half = vec3(40.0, 4.0, 36.0);

varying vec3 world_cam;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// The web build (WebGL): Safari turns every shader into Metal before the
// first frame, and the full raymarch with its sun samples took it about 20 s
// on a phone. Here each step reads the cloud once and lights it from its own
// thickness and height, with one octave less of noise.
#define LITE_CLOUDS
const int OCTAVES = 3;
#elif CURRENT_RENDERER == RENDERER_MOBILE
// The phone apps (the mobile renderer) always light the clouds the `lite`
// way, so the sun samples are left out of the compiled shader too: with them
// in, the phone compiled three copies of the cloud for every step at launch,
// which helped hold the first frame past iOS's 10 s launch limit (Xoria was
// closed on an iPhone, 19 Dec). The picture is the same as before.
#define LITE_CLOUDS
const int OCTAVES = 4;
#else
const int OCTAVES = 4;
#endif

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float v = 0.0;
	for (int i = 0; i < OCTAVES; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

float sd_box(vec3 p, vec3 b) {
	vec3 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float density(vec3 p) {
	vec3 q = p * 0.13 + vec3(clock * 0.05, clock * 0.02, -clock * 0.03);
	float n = fbm(q);
	// Cauliflower billows: folded noise at a larger scale.
	float b = 1.0 - abs(noise(p * 0.09 + vec3(0.0, clock * 0.04, 0.0)) * 2.0 - 1.0);
	n = n * 0.6 + b * 0.4;
	// The cloud sea: a soft billowing layer below the island.
	float sea_d = abs(p.y - sea_level - (n - 0.5) * sea_depth * 1.4) - sea_depth * 0.5;
	float d = sea ? clamp(0.5 - sea_d / 3.0, 0.0, 1.0) * smoothstep(0.45, 0.7, n) : 0.0;
	// The banks: billows round the island's edge, low by the board so they
	// never cover a land, piling higher further out. They roll and drift.
	// Next to the rim they lie below the rock's point, so each land's own
	// edge and the rock under it show down to the point (issue #197).
	// Measured from the round island's rim (round_island.gd), so the banks
	// leave the whole rock under the island in view, down to its point.
	float out_d = length(p.xz) - island_radius;
	if (out_d > 0.5) {
		vec3 wq = p * 0.11 + vec3(clock * 0.12, -clock * 0.05, clock * 0.07);
		float bn = fbm(wq) * 0.65 + (1.0 - abs(noise(p * 0.07 + vec3(clock * 0.06, 0.0, 0.0)) * 2.0 - 1.0)) * 0.35;
		float near = min(out_d, bank_reach);
		// Low by the rim, under the rock's point, so the whole rock shows; piling up further out.
		float top = min(-22.0 + max(near - 13.0, 0.0) * 1.6, -5.5 + max(near - 2.0, 0.0) * 0.45) + (bn - 0.5) * 5.0;
		float h = min(top - p.y, p.y + 14.0);
		float ring = clamp(h / 3.0, 0.0, 1.0) * (1.0 - smoothstep(bank_reach * 0.6, bank_reach, out_d));
		d = max(d, clamp(ring * 1.5 - (1.0 - bn) * 1.3, 0.0, 1.0));
	}
	if (part < 1.0) {
		// The two halves slide apart from a ragged gap down the middle,
		// thinning as they go.
		float s = smoothstep(0.0, 1.0, part);
		float shift = s * blanket_half.x * 1.3;
		vec3 bp = p - blanket_centre;
		bp.x = bp.x > 0.0 ? max(bp.x - shift, 0.0) : min(bp.x + shift, 0.0);
		// Big slow lumps make the edges billow instead of running straight.
		float lump = fbm(p * 0.035 + vec3(clock * 0.02, 0.0, 0.0)) - 0.5;
		float gap = abs(p.x - blanket_centre.x) - shift * 0.9 - (n - 0.5) * 12.0 - lump * 28.0;
		float box_d = sd_box(bp, blanket_half) - 3.0 + (n - 0.5) * 10.0 + lump * 16.0;
		float blanket = clamp(0.5 - box_d / 7.0, 0.0, 1.0) * clamp(gap / 6.0 + 1.0, 0.0, 1.0);
		blanket *= 1.0 - smoothstep(0.55, 1.0, part);
		d = max(d, clamp(blanket * 1.3 - (1.0 - n) * 0.6, 0.0, 1.0));
	}
	return d;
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
	vec3 ro = world_cam;
	vec4 wp = INV_VIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 rd = normalize(wp.xyz - ro);
	// Stop at the scene: the island and lands in front hide the clouds behind.
	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL keeps depth in 0..1 but its clip space runs -1..1 (the web build).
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
	vec3 sd = normalize(sun_dir);
	for (int i = 0; i < steps; i++) {
		float t = t0 + (float(i) + jitter) * dt;
		vec3 p = ro + rd * t;
		float d = density(p);
		if (d > 0.01) {
			float lit;
#ifdef LITE_CLOUDS
			// No samples toward the sun: thin wisps and cloud tops are lit,
			// thick cores and the undersides fall into shade.
			lit = clamp(1.0 - d * 0.75 + (p.y - sea_level) * 0.02 + sd.y * 0.15, 0.15, 1.0);
#else
			if (lite) {
				lit = clamp(1.0 - d * 0.75 + (p.y - sea_level) * 0.02 + sd.y * 0.15, 0.15, 1.0);
			} else {
				float toward_sun = density(p + sd * 1.5) + density(p + sd * 4.0);
				lit = clamp(1.0 - toward_sun * 0.9, 0.1, 1.0);
			}
#endif
			lit *= mix(0.7, 1.0, smoothstep(0.2, 0.8, d));
			lit = mix(lit, 1.0, smoothstep(0.0, 1.0, (p.y - 6.0) / 20.0) * 0.4);
			vec3 c = mix(white * shade * 1.05, white, lit);
			// Deeper hollows of the sea fall into a soft blue shade.
			float sea_h = clamp((p.y - sea_level + sea_depth) / (sea_depth * 2.0), 0.0, 1.0);
			c = mix(c, c * mix(shade * 0.92, vec3(1.0), sea_h), step(p.y, sea_level + sea_depth));
			float a = 1.0 - exp(-d * density_scale * dt * 0.7);
			col += trans * a * c;
			trans *= 1.0 - a;
			if (trans < 0.02) {
				break;
			}
		}
	}
	ALBEDO = col / max(1.0 - trans, 0.001);
	ALPHA = 1.0 - trans;
}
