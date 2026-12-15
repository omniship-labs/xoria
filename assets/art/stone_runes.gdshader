// The runes on a standing stone. By day they are dormant, plain carved lines
// a little darker than the stone; at night they glow soft pink, with bloom on
// the runes only (decision, 15 Dec). Each stone has its own `wake` (0 asleep,
// 1 awake), so standing_stones_night.gd can wake them one after another round
// the ring, and `pulse`, a brief brightening when a mark lands near it.
// Works in Compatibility.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D runes : source_color, filter_linear_mipmap;
uniform vec3 glow : source_color = vec3(1.0, 0.4, 0.7);
uniform vec3 carved : source_color = vec3(0.34, 0.33, 0.32);
instance uniform float wake = 0.0;
instance uniform float pulse = 0.0;
// How far the game has faded this stone out of the way of the fields in play
// (0 solid, 1 gone), as a dither so it stays in the opaque pass.
instance uniform float fade = 0.0;

void fragment() {
	if (fade > 0.0 && !IN_SHADOW_PASS) {
		ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
		int i = cell.x + cell.y * 4;
		float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
			3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		if ((bayer[i] + 0.5) / 16.0 < fade) {
			discard;
		}
	}
	vec4 mark = texture(runes, UV);
	float lit = clamp(wake + pulse, 0.0, 1.6);
	// a slow breath in the glow, a little different on every stone
	float breath = 0.85 + 0.15 * sin(TIME * 1.3 + NODE_POSITION_WORLD.x * 2.0 + NODE_POSITION_WORLD.z);
	ALBEDO = mix(carved, glow, smoothstep(0.0, 1.0, lit));
	EMISSION = glow * lit * breath * 1.3;
	ROUGHNESS = 1.0;
	ALPHA = mark.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
