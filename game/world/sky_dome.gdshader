shader_type sky;
// The painted sky round the floating island (art bible: huge skies with
// towering clouds). The same gradient the procedural sky drew, a soft glow
// round the sun or moon, a ring of towering clouds standing up out of the
// haze all round the horizon, and thin high cloud drifting overhead.
// Everything is worked out from the view direction alone, with no steps, so
// every renderer draws it the same, the web's included.

uniform vec3 sky_top : source_color = vec3(0.42, 0.63, 0.9);
uniform vec3 sky_horizon : source_color = vec3(1.0, 0.87, 0.74);
uniform vec3 ground_horizon : source_color = vec3(0.8, 0.87, 0.96);
uniform vec3 ground_bottom : source_color = vec3(0.55, 0.7, 0.9);
uniform float sky_curve = 0.12;
uniform float ground_curve = 0.02;
// The clouds' sunlit and shaded colours, from the world's look.
uniform vec3 cloud_lit : source_color = vec3(0.98, 0.97, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.5, 0.55, 0.68);
// How much of the horizon the towering clouds cover (0 to 1).
uniform float cover = 0.55;
// How tall the tallest of them stand, as the sine of their top's elevation.
uniform float tower = 0.34;
// How much thin high cloud drifts overhead (0 to 1).
uniform float high_cover = 0.45;
// The drift, in turns of the ring (the high cloud moves with it). A global
// uniform, not the material's own: changing any of the material's makes the
// engine draw the whole reflection cubemap again, over the next several frames.
global uniform float xoria_sky_drift;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY || CURRENT_RENDERER == RENDERER_MOBILE
const int OCTAVES = 3;
#else
const int OCTAVES = 5;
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

float fbm(vec3 p, int octaves) {
	float a = 0.5;
	float v = 0.0;
	for (int i = 0; i < octaves; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec3(3.1, 1.7, 5.3);
		a *= 0.5;
	}
	return v;
}

vec3 turn(vec3 d, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;
	// The gradient, as ProceduralSkyMaterial drew it.
	float v_angle = acos(clamp(up, -1.0, 1.0));
	vec3 col;
	if (up >= 0.0) {
		float c = 1.0 - v_angle / (PI * 0.5);
		col = mix(sky_horizon, sky_top, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	} else {
		float c = (v_angle - PI * 0.5) / (PI * 0.5);
		col = mix(ground_horizon, ground_bottom, clamp(1.0 - pow(1.0 - c, 1.0 / ground_curve), 0.0, 1.0));
	}
	// A wide soft glow round the sun (or the moon), warm and low.
	vec3 sun_dir = vec3(0.0, 1.0, 0.0);
	vec3 sun_col = vec3(1.0);
	float sun_on = 0.0;
	if (LIGHT0_ENABLED) {
		sun_dir = LIGHT0_DIRECTION;
		sun_col = LIGHT0_COLOR;
		sun_on = clamp(LIGHT0_ENERGY, 0.0, 1.0);
		float near_sun = max(dot(dir, sun_dir), 0.0);
		col += sun_col * (pow(near_sun, 24.0) * 0.35 + pow(near_sun, 400.0) * 0.6) * sun_on;
	}
	if (AT_CUBEMAP_PASS) {
		// The reflections only need the gradient and the glow; leaving the
		// clouds out keeps the cubemap the same as the clouds drift.
		COLOR = col;
	} else {
		// The towering clouds: a ring all round the horizon, standing up out
		// of the haze well below the horizon (the island floats among them)
		// to rounded tops that rise and fall round the ring.
		vec3 flat_dir = turn(normalize(vec3(dir.x, 0.0, dir.z) + vec3(1e-4, 0.0, 0.0)), xoria_sky_drift * TAU);
		float ridge = fbm(flat_dir * 1.6, 2) * 0.7 + fbm(flat_dir * 4.5 + vec3(7.0), 2) * 0.3;
		float top = tower * pow(smoothstep(0.5 - cover * 0.25, 0.78, ridge), 0.6);
		// Cauliflower billows: rounded lumps along the edge, smaller up top.
		vec3 bq = turn(dir, xoria_sky_drift * TAU) * vec3(16.0, 26.0, 16.0);
		float billow = 1.0 - abs(fbm(bq, OCTAVES) * 2.0 - 1.0);
		float lumps = fbm(bq * 0.45 + vec3(3.0), 2);
		float edge = top - up + (lumps - 0.5) * 0.09 + (billow - 0.6) * 0.03;
		// A tower fades out whole where the ring dips, never cut off sharply.
		float tower_a = smoothstep(0.0, 0.012, edge) * smoothstep(-0.5, -0.25, up) * smoothstep(0.0, 0.1, top);
		// Lit from above and from the sun's side; the lower parts and the
		// folds fall into a soft blue-grey, never dark.
		float height = clamp((up + 0.3) / max(top + 0.3, 0.05), 0.0, 1.0);
		float side = dot(normalize(vec3(dir.x, 0.0, dir.z) + vec3(1e-4, 0.0, 0.0)),
			normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(1e-4, 0.0, 0.0))) * 0.5 + 0.5;
		float rim = smoothstep(0.03, 0.0, edge) * 0.35;
		float lit = clamp(0.2 + height * 0.55 + (billow - 0.5) * 0.5 + side * 0.25 * sun_on + rim, 0.0, 1.0);
		vec3 tower_shade = mix(cloud_lit, cloud_shade, 0.6);
		vec3 tower_col = mix(tower_shade, cloud_lit, lit);
		// The sun's own colour warms their sunlit faces.
		tower_col *= mix(vec3(1.0), sun_col, 0.3 * sun_on * side * lit);
		// Their feet melt into the haze below the horizon.
		float feet = 1.0 - smoothstep(-0.35, 0.05, up);
		tower_col = mix(tower_col, col, feet * 0.7);
		col = mix(col, tower_col, tower_a);
		// Thin high cloud overhead: streaks on a dome, fading to the horizon.
		if (up > 0.02) {
			vec2 uv = dir.xz / (up + 0.25);
			vec3 hq = vec3(uv * vec2(1.3, 2.6), 0.0) + vec3(xoria_sky_drift * 6.0, 0.0, 0.0);
			float h = fbm(hq, OCTAVES);
			float high_a = smoothstep(1.0 - high_cover * 0.6, 1.05, h + 0.2) * smoothstep(0.02, 0.3, up);
			vec3 high_col = mix(cloud_lit, cloud_lit * mix(vec3(1.0), sun_col, 0.3 * sun_on), 0.5);
			col = mix(col, high_col, high_a * 0.75 * (1.0 - tower_a));
		}
		COLOR = col;
	}
}
