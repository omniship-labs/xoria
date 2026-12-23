shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// One shaft of light falling through the sky onto the island (art bible:
// warm beams breaking through cloud and mist onto one spot). An open cone
// along the light's direction (a CylinderMesh, whose UV.y runs from its top
// at 0 to the ground at 1): bright down its middle and soft at its sides, streaked, fading out at
// both ends and where it meets the ground. Plain geometry, so every renderer
// draws it alike.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 colour : source_color = vec3(1.0, 0.86, 0.62);
// How bright the shaft is now (0 hides it).
uniform float strength = 0.0;
uniform float clock = 0.0;
// Its own offset, so no two shafts streak alike.
uniform float seed = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(i), hash(i + 1.0), f);
}

void fragment() {
	if (strength <= 0.001) {
		discard;
	}
	// Soft sides: bright where the surface faces the eye, gone at its outline.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = pow(facing, 2.5);
	// Streaks round the cone that drift slowly.
	float a = UV.x * 9.0 + seed * 13.0;
	float streak = 0.55 + 0.45 * noise(a + clock * 0.35) * noise(a * 2.3 - clock * 0.2 + 4.0);
	// Fades in from the ground and out towards the sky.
	float up = 1.0 - UV.y;
	float along = smoothstep(0.0, 0.12, up) * (1.0 - smoothstep(0.2, 0.95, up));
	// Soft where it passes into the ground, a tree or the eye.
	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
#endif
	vec4 vpos = INV_PROJECTION_MATRIX * ndc;
	vpos.xyz /= vpos.w;
	float soft = clamp((VERTEX.z - vpos.z) / 2.5, 0.0, 1.0);
	float near = smoothstep(1.0, 6.0, -VERTEX.z);
	ALBEDO = colour * body * streak * along * soft * near * strength;
}
