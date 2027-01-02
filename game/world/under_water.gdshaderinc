// Light under the cove's water (XoriaUnderWater): the bright net the waves
// throw on the sea floor. While the drone is over the water it costs one
// comparison.
// The surface's height in world space, how far the look is on (0 off), the
// board's scale, and a clock that stands still in photo mode.
global uniform vec4 xoria_under_water;

// The net of light at a place, 0 to about 1.5: waves crossing waves.
float xoria_light_net(vec2 at, float clock) {
	vec2 p = at * 4.2;
	vec2 i = p;
	float sum = 0.0;
	for (int n = 1; n <= 4; n++) {
		float t = clock * (0.55 - 0.1 * float(n));
		i = p + vec2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
		sum += 1.0 / (0.02 + length(vec2(sin(i.x + t), cos(i.y + t)) * 0.55));
	}
	return pow(clamp(sum * 0.07, 0.0, 1.6), 3.0);
}

// The sea floor as it looks from in the water: the water has taken the warm part
// of the light, the sand lies in ripples, and the light net wanders over it.
vec3 xoria_sea_floor(vec3 colour, vec3 place) {
	if (xoria_under_water.y <= 0.0 || place.y > xoria_under_water.x) {
		return colour;
	}
	float scale = xoria_under_water.z;
	vec2 at = place.xz / scale;
	float deep = (xoria_under_water.x - place.y) / scale;
	float bend = sin(at.x * 1.7 + sin(at.y * 1.1) * 1.3) + 0.6 * sin(at.y * 2.3 - at.x * 0.9);
	float ripple = sin(at.y * 34.0 + at.x * 9.0 + bend * 2.6);
	float patches = 0.5 + 0.5 * sin(at.x * 0.9 + 1.3 * sin(at.y * 0.7)) * sin(at.y * 1.1 + 0.8);
	float net = xoria_light_net(at, xoria_under_water.w) * smoothstep(0.02, 0.25, deep) * exp(-0.5 * deep);
	vec3 taken = exp(-vec3(0.95, 0.32, 0.5) * (deep + 0.3));
	vec3 sand = colour * taken * (0.46 + 0.07 * ripple * (0.4 + patches) - 0.12 * patches);
	return mix(colour, sand + sand * net * 1.5, xoria_under_water.y);
}
