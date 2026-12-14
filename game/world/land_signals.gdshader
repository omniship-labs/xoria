shader_type spatial;
// The play signals laid over a painted land, matching the grey ground's: the
// glow on the land to play in, the send preview, a won or tied land and the
// dimming. Works in the Compatibility renderer.

render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform int land = 0;
uniform vec3 cross_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform vec3 ring_colour : source_color = vec3(1.0, 0.627, 0.302);
uniform vec4 land_state[9];
uniform vec3 glow_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform float time_scale = 1.0;

void fragment() {
	vec4 st = land_state[land];
	vec2 p = abs(UV - 0.5) * 12.0; // metres from the land's centre
	float edge = max(p.x, p.y);
	// A broad band round the edge with a crisp line at its outside, so the
	// land to play in reads on light and dark ground alike.
	float rim = smoothstep(4.3, 5.5, edge);
	float line = smoothstep(5.55, 5.75, edge) * (1.0 - smoothstep(5.9, 6.0, edge));
	float pulse = 0.78 + 0.22 * sin(TIME * 2.4 * time_scale);

	// Each layer is mixed over the one before it.
	vec3 colour = vec3(0.0);
	float alpha = st.w * 0.6;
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
	float glow = st.x * clamp(mix(0.1, 0.85, rim) * pulse + line * 0.9, 0.0, 1.0);
	// The outer line in a deeper shade, so it shows on snow and pale sand.
	colour = mix(colour, mix(glow_colour, glow_colour * 0.62, line), glow);
	alpha = alpha + glow * (1.0 - alpha);
	float send = st.y * mix(0.14, 0.6, rim);
	colour = mix(colour, vec3(1.0, 0.94, 0.8), send);
	alpha = alpha + send * (1.0 - alpha);

	ALBEDO = colour;
	ALPHA = alpha;
}
