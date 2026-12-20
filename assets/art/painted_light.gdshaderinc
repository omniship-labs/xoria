// The painted light: the one way the sun and moon fall on every land, so the
// lands read like the concept paintings. Three ideas from painting:
//   - Big, simple planes of light. Faces turned to the sun sit close together
//     in brightness instead of fading across the whole lambert range.
//   - A clear turn into shadow. The light/shadow edge is short and soft, like
//     a brush stroke, not a long gradient.
//   - A soft rim. Edges turned away from the sun catch a little of its light
//     where they meet the sky, so forms in shadow still hold their outline.
//   - Cool shadows. Where the sun doesn't reach, the sky's cool light fills
//     in (xoria_shade, set per look by world.gd), so shadows lean blue
//     instead of going grey.
// Only the sun or moon (the directional light) brings the cool fill; lamps
// and other small lights use the same ramp without it. It is a light()
// function, so it costs nothing extra per pixel beyond the lambert it
// replaces, and needs no full-screen effect. Works in every renderer,
// Compatibility (the web build) included.
//
// Include it after the shader's uniforms. It writes the shader's light()
// unless the shader defines PAINTED_OWN_LIGHT first, in which case the shader
// calls painted_diffuse() from its own light().

// rgb: the colour shadows lean to (the sky's light). a: how strongly, 0 off.
global uniform vec4 xoria_shade;

// How light falls across a face, from lit (0 facing away or in a cast
// shadow, 1 facing the light) to how much light it takes.
// Names here start with painted_ so they never clash with a shader's own.
float painted_ramp(float painted_lit) {
	// The turn into shadow: done by lit = 0.22, a short soft edge.
	float painted_turn = smoothstep(0.0, 0.22, painted_lit);
	// The lit planes: halfway between their lambert value and an even 0.62,
	// so the board's flat fields, slopes and roofs read as one lit plane.
	return painted_turn * mix(painted_lit, 0.62, 0.5);
}

// The light one light adds. Each argument is the light() built-in of the
// same name.
vec3 painted_diffuse(vec3 normal, vec3 view, vec3 light, vec3 light_color, float attenuation,
		bool directional) {
	float painted_lit = clamp(dot(normal, light), 0.0, 1.0) * attenuation;
	float painted_amount = painted_ramp(painted_lit);
	vec3 painted_out = light_color * painted_amount / PI;
	if (directional) {
		// As strong as the light is bright, and only where it doesn't reach.
		float painted_strength = dot(light_color, vec3(0.2126, 0.7152, 0.0722));
		float painted_shadow = 1.0 - smoothstep(0.0, 0.5, painted_amount);
		painted_out += xoria_shade.rgb * xoria_shade.a * painted_strength * painted_shadow / PI;
		// The rim: strongest on silhouette edges on the shadow side.
		float painted_edge = pow(1.0 - clamp(dot(normal, view), 0.0, 1.0), 3.0);
		painted_out += light_color * 0.22 * painted_edge * painted_shadow / PI;
	}
	return painted_out;
}

#ifndef PAINTED_OWN_LIGHT
void light() {
	DIFFUSE_LIGHT += painted_diffuse(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL);
}
#endif
