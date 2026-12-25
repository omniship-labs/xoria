// The waves things make in the water (XoriaWaterWaves), for every water shader.
// Where nothing stirs, or outside the square they are worked out in, it costs
// one comparison.
// Every water material is handed the same picture (XoriaWaterWaves._hand_out).
uniform sampler2D waves_picture : filter_linear, repeat_disable, hint_default_black;
// The square's corner (x, z), one over its side, and 1 while anything stirs.
global uniform vec4 xoria_waves_at;

// How the surface tilts along x and z (metres a metre), and its height, there.
vec3 xoria_water_waves(vec3 world) {
	vec2 uv = (world.xz - xoria_waves_at.xy) * xoria_waves_at.z;
	if (xoria_waves_at.w <= 0.0 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec3(0.0);
	}
	const float STEP = 0.04;
	float side = STEP * xoria_waves_at.z;
	float left = texture(waves_picture, uv - vec2(side, 0.0)).r;
	float right = texture(waves_picture, uv + vec2(side, 0.0)).r;
	float near = texture(waves_picture, uv - vec2(0.0, side)).r;
	float far = texture(waves_picture, uv + vec2(0.0, side)).r;
	return vec3(right - left, far - near, STEP * (left + right + near + far) * 0.5) / (2.0 * STEP);
}

// How much lighter or darker a painted water shows for such a tilt: the sides
// of a ripple that face the light, and white where it is about to break.
vec3 xoria_wave_colour(vec3 colour, vec3 waves) {
	// Eased, so that the smallest rings show and the steepest don't glare.
	float tilt = dot(waves.xy, vec2(-0.8, -0.6));
	float lit = 0.7 * tilt / (abs(tilt) + 0.06);
	lit *= smoothstep(0.0, 0.006, abs(tilt));
	float white = smoothstep(0.2, 0.7, length(waves.xy)) * 0.6;
	return mix(colour * (1.0 + lit), vec3(0.93, 0.97, 0.97), white + max(lit, 0.0) * 0.35);
}
