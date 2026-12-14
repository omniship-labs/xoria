shader_type spatial;
// The play signals laid over a painted land, matching the grey ground's: the
// glow on the land to play in, the send preview, a won or tied land and the
// dimming. Works in the Compatibility renderer.

render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform int land = 0;
uniform vec3 cross_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform vec3 ring_colour : source_color = vec3(1.0, 0.627, 0.302);
uniform vec4 land_state[9];
uniform vec3 glow_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform float time_scale = 1.0;

void fragment() {
	vec4 st = land_state[land];
	vec2 p = abs(UV - 0.5) * 12.0; // metres from the land's centre
	float rim = smoothstep(4.9, 5.4, max(p.x, p.y));
	float pulse = 0.85 + 0.15 * sin(TIME * 2.4 * time_scale);

	// Each layer is mixed over the one before it.
	vec3 colour = vec3(0.0);
	float alpha = st.w * 0.5;
	vec4 layer = vec4(0.0);
	if (st.z > 0.5 && st.z < 1.5) {
		layer = vec4(cross_colour * 0.8, 0.28);
	} else if (st.z > 1.5 && st.z < 2.5) {
		layer = vec4(ring_colour * 0.8, 0.28);
	} else if (st.z > 2.5) {
		layer = vec4(vec3(0.22), 0.55);
	}
	colour = mix(colour, layer.rgb, layer.a);
	alpha = alpha + layer.a * (1.0 - alpha);
	float glow = st.x * mix(0.14, 0.92, rim) * pulse;
	colour = mix(colour, glow_colour, glow);
	alpha = alpha + glow * (1.0 - alpha);
	float send = st.y * mix(0.14, 0.6, rim);
	colour = mix(colour, vec3(1.0, 0.94, 0.8), send);
	alpha = alpha + send * (1.0 - alpha);

	ALBEDO = colour;
	ALPHA = alpha;
}
