// The colour on a mesh's corners, the same in every renderer. The
// Compatibility renderer (the web build) darkens COLOR on its way in, as if it
// were still an sRGB colour, so a leaf that is right on a phone comes out near
// black in a browser: this undoes that. Call it in fragment():
//   corner_colour(COLOR.rgb, OUTPUT_IS_SRGB)
vec3 corner_colour(vec3 c, bool compatibility) {
	if (!compatibility) {
		return c;
	}
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
