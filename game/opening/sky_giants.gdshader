shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
// The sky round the floating board, raymarched inside one big box: the sea
// of cloud far below the island, living cloud banks round the play area, and
// the two cloud giants, Ixen (blue) and Olu (amber). At the start the giants
// are one white blanket over the world (split 0); it parts into two fluid
// bodies that take their colours (tint) and drift back behind the far lands,
// where the cloud itself gathers into each giant's painted shape and face
// (form). The scene's depth stops every ray, so the lands hide what is
// behind them.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// 0 blanket, 1 split and settled.
uniform float split = 0.0;
// 0 white, 1 full player colours.
uniform float tint = 0.0;
uniform float softness = 2.5;
uniform float density_scale = 1.2;
uniform int steps = 56;
uniform vec3 blue : source_color = vec3(0.36, 0.62, 0.98);
uniform vec3 amber : source_color = vec3(1.0, 0.62, 0.3);
uniform vec3 white : source_color = vec3(0.98, 0.97, 0.95);
uniform vec3 shade : source_color = vec3(0.5, 0.55, 0.68);
uniform vec3 sun_dir = vec3(0.85, 0.45, -0.25);
// Where the blanket lies and where the giants settle (board space, metres).
uniform vec3 blanket_centre = vec3(0.0, 16.0, 4.0);
uniform vec3 blanket_half = vec3(34.0, 4.0, 30.0);
uniform vec3 home_left = vec3(-20.0, 14.0, -40.0);
uniform vec3 home_right = vec3(20.0, 14.0, -40.0);
uniform float body = 12.0;
uniform float clock = 0.0;
// The giants gathering into their painted forms: the volume thins away.
uniform float form = 0.0;
// The sea of cloud the island floats on, always there.
uniform float sea_level = -22.0;
uniform float sea_depth = 7.0;
// Cloud banks hugging the island round the play area (key art): how far out
// from the board's edge they reach, in metres.
uniform float bank_reach = 22.0;
uniform float half_board = 18.0;
// The giants' final forms: each approved painting's shape and colours,
// carried by the cloud itself. The cloud fills the painting's silhouette as a
// soft slab facing the title camera, and takes its colours and face.
uniform sampler2D art_left : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D art_right : source_color, filter_linear_mipmap, repeat_disable;
uniform float aspect_left = 0.93;
uniform float aspect_right = 1.0;
// Height of a finished giant, in metres.
uniform float giant_height = 30.0;
uniform vec3 face_right = vec3(1.0, 0.0, 0.0);
uniform vec3 face_up = vec3(0.0, 0.74, 0.67);

varying vec3 world_cam;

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float sd_box(vec3 p, vec3 b) {
	vec3 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// One cloud body: a big crown, two side billows and a trailing wisp, so it
// reads as a creature of cloud without being drawn as one.
float sd_giant(vec3 p, vec3 c, float r, float side) {
	float d = length(p - c - vec3(0.0, r * 0.25, 0.0)) - r;
	d = smin(d, length(p - c - vec3(side * r * 0.75, -r * 0.15, r * 0.1)) - r * 0.62, r * 0.5);
	d = smin(d, length(p - c - vec3(-side * r * 0.7, -r * 0.05, -r * 0.1)) - r * 0.55, r * 0.5);
	d = smin(d, length(p - c - vec3(side * r * 0.2, -r * 0.95, r * 0.25)) - r * 0.4, r * 0.6);
	return d;
}

vec2 field(vec3 p) {
	float s = smoothstep(0.0, 1.0, split);
	// The two bodies start in the blanket and drift to their homes.
	vec3 l = mix(blanket_centre + vec3(-blanket_half.x * 0.45, 0.0, 0.0), home_left, s);
	vec3 r = mix(blanket_centre + vec3(blanket_half.x * 0.45, 0.0, 0.0), home_right, s);
	float rad = mix(blanket_half.z * 0.75, body, s);
	float gl = sd_giant(p, l, rad, -1.0);
	float gr = sd_giant(p, r, rad, 1.0);
	float giants = min(gl, gr);
	float blanket = sd_box(p - blanket_centre, blanket_half) - 3.0;
	float d = mix(blanket, giants, smoothstep(0.0, 0.45, split));
	// Which body this point belongs to, -1 left (Ixen) to 1 right (Olu).
	float who = clamp((gl - gr) / 6.0, -1.0, 1.0);
	return vec2(d, who);
}


float density(vec3 p, vec3 rd, out float who, out vec3 painted, out float paint_amount) {
	float fine = mix(1.0, 1.8, smoothstep(0.3, 1.0, split));
	vec3 q = p * 0.13 * fine + vec3(clock * 0.05, clock * 0.02, -clock * 0.03);
	float n = fbm(q);
	// Cauliflower billows: folded noise at a larger scale.
	float b = 1.0 - abs(noise(p * 0.09 * fine + vec3(0.0, clock * 0.04, 0.0)) * 2.0 - 1.0);
	n = n * 0.6 + b * 0.4;
	vec2 f = field(p + (vec3(fbm(q + 5.0), fbm(q + 9.0), fbm(q + 13.0)) - 0.5) * 6.0);
	who = f.y;
	float d = clamp(0.5 - f.x / (softness * 2.0), 0.0, 1.0);
	float edge = clamp(d * 1.5 - (1.0 - n) * 1.25, 0.0, 1.0);
	float fluid = edge * edge * (3.0 - 2.0 * edge);
	// The cloud sea: a soft billowing layer below the island.
	float sea_d = abs(p.y - sea_level - (n - 0.5) * sea_depth * 1.4) - sea_depth * 0.5;
	float sea = clamp(0.5 - sea_d / 3.0, 0.0, 1.0) * smoothstep(0.45, 0.7, n);
	float env = sea;
	// The banks: billows round the island's edge, low by the board so they
	// never cover a land, piling higher further out. They roll and drift.
	vec2 qb = abs(p.xz) - vec2(half_board);
	float out_d = length(max(qb, 0.0)) + min(max(qb.x, qb.y), 0.0);
	if (out_d > 0.5) {
		vec3 wq = p * 0.11 + vec3(clock * 0.12, -clock * 0.05, clock * 0.07);
		float bn = fbm(wq) * 0.65 + (1.0 - abs(noise(p * 0.07 + vec3(clock * 0.06, 0.0, 0.0)) * 2.0 - 1.0)) * 0.35;
		float top = -1.0 + min(out_d, bank_reach) * 0.3 + (bn - 0.5) * 6.0;
		float bottom = -14.0;
		float h = min(top - p.y, p.y - bottom);
		float ring = clamp(h / 3.0, 0.0, 1.0) * (1.0 - smoothstep(bank_reach * 0.6, bank_reach, out_d));
		float bank = clamp(ring * 1.5 - (1.0 - bn) * 1.3, 0.0, 1.0);
		env = max(env, bank);
	}
	painted = vec3(0.0);
	paint_amount = 0.0;
	if (form <= 0.0) {
		if (env > fluid) {
			who = 0.0;
		}
		return max(fluid, env);
	}
	// The final forms: how much of each giant's painting this point is in.
	vec3 fwd = normalize(cross(face_right, face_up));
	float g = 0.0;
	for (int side = 0; side < 2; side++) {
		vec3 c = side == 0 ? home_left : home_right;
		float asp = side == 0 ? aspect_left : aspect_right;
		vec3 l = p - c;
		// Read the painting where this ray crosses the giant's middle, so the
		// face stays sharp however thick the cloud is.
		vec3 lp = l + rd * (-dot(l, fwd) / min(dot(rd, fwd), -0.05));
		vec2 uv = vec2(dot(lp, face_right) / (giant_height * asp) + 0.5,
				0.5 - dot(lp, face_up) / giant_height);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			continue;
		}
		vec4 art = side == 0 ? textureLod(art_left, uv, 0.0) : textureLod(art_right, uv, 0.0);
		float soft = side == 0 ? textureLod(art_left, uv, 4.0).a : textureLod(art_right, uv, 4.0).a;
		// Thickest in the middle of the body, thin at the edges and the tail.
		float thick = giant_height * 0.2 * soft;
		float z = abs(dot(l, fwd));
		float inside = art.a * (1.0 - smoothstep(thick * 0.5, thick + 0.01, z));
		// The cloud billows in from the edges as the form gathers.
		inside *= smoothstep(0.0, 0.25, soft * 1.2 - (1.0 - form) * (0.6 + n * 0.8));
		if (inside > g) {
			g = inside;
			painted = art.rgb;
		}
	}
	paint_amount = smoothstep(0.0, 1.0, form);
	float giants = mix(fluid * (1.0 - smoothstep(0.3, 1.0, form)), 1.0, g);
	if (env > giants) {
		who = 0.0;
		paint_amount = 0.0;
	}
	return max(giants, env);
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
	// Stop at the scene: walls and lands in front hide the clouds behind.
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec4 vpos = INV_PROJECTION_MATRIX * ndc;
	vpos.xyz /= vpos.w;
	float scene_t = length(vpos.xyz);
	mat4 inv_model = inverse(MODEL_MATRIX);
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
		float who;
		vec3 art_c;
		float art_k;
		float d = density(p, rd, who, art_c, art_k);
		if (d > 0.01) {
			float w2;
			vec3 c2;
			float k2;
			float toward_sun = density(p + sd * 1.5, rd, w2, c2, k2) + density(p + sd * 4.0, rd, w2, c2, k2);
			float lit = clamp(1.0 - toward_sun * 0.9, 0.1, 1.0);
			lit *= mix(0.7, 1.0, smoothstep(0.2, 0.8, d));
			lit = mix(lit, 1.0, smoothstep(0.0, 1.0, (p.y - 6.0) / 20.0) * 0.4);
			vec3 hue = mix(blue, amber, who * 0.5 + 0.5);
			vec3 base = mix(white, hue, tint * smoothstep(0.1, 0.6, abs(who) + 0.3));
			vec3 c = mix(base * shade * 1.05, base, lit);
			// The cloud sea: deeper hollows fall into a soft blue shade.
			float sea_h = clamp((p.y - sea_level + sea_depth) / (sea_depth * 2.0), 0.0, 1.0);
			c = mix(c, c * mix(shade * 0.92, vec3(1.0), sea_h), step(p.y, sea_level + sea_depth) * (1.0 - abs(who)));
			// The painting is already lit: let it show through, softened.
			c = mix(c, art_c * mix(0.92, 1.04, lit), art_k * step(0.001, dot(art_c, vec3(1.0))));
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
