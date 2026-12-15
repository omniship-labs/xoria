// Rings of ripples running out from a raft's rim as it rides the water. The
// ring mesh's UV.y is 0 at the rim and 1 at its outer edge; UV.x runs round.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float time_scale = 1.0;

void fragment() {
	float t = TIME * time_scale;
	float wobble = 0.06 * sin(UV.x * 6.2832 * 3.0 + t * 1.3) + 0.04 * sin(UV.x * 6.2832 * 7.0 - t * 2.0);
	float r = UV.y + wobble;
	float wave = fract(r * 1.6 - t * 0.45);
	float ring = smoothstep(0.0, 0.12, wave) * (1.0 - smoothstep(0.12, 0.35, wave));
	float hug = 1.0 - smoothstep(0.0, 0.18, UV.y);  // a little foam always clings to the rim
	ALBEDO = vec3(0.93, 0.97, 0.97);
	ALPHA = (ring * 0.3 + hug * 0.4) * (1.0 - smoothstep(0.55, 1.0, UV.y));
}
