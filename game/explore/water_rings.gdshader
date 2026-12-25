// A ring running out over the water from a swimmer (XoriaWalkSplash). age goes
// from 0 to 1 over the ring's life.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float age = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float at = mix(0.25, 0.92, age);
	float ring = smoothstep(at - 0.22, at, r) * (1.0 - smoothstep(at, at + 0.07, r));
	ALBEDO = vec3(0.93, 0.97, 0.97);
	ALPHA = ring * 0.6 * (1.0 - age) * (1.0 - age);
}
