shader_type spatial;
// Placeholder ground for play mode 1: one grey per land, the grid drawn by the
// ground's own shader (Technical design, Terrain), and the play signals: the
// glow on the land to play in, the land a previewed move would send to, a
// won land's tint and a tied land's grey. Works in the Compatibility renderer.

render_mode diffuse_lambert, specular_disabled;

// Which land each point belongs to: red channel = land / 8. Board space UVs.
uniform sampler2D land_map : filter_nearest, repeat_disable;
uniform vec3 cross_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform vec3 ring_colour : source_color = vec3(1.0, 0.627, 0.302);
// Per land: x = glow (0..1), y = send preview (0..1), z = owner (0 open,
// 1 cross, 2 ring, 3 tied), w = dim (0..1).
uniform vec4 land_state[9];
// Colour of the glow: the colour of the player to move.
uniform vec3 glow_colour : source_color = vec3(0.333, 0.784, 1.0);
uniform float time_scale = 1.0;
// Lands with their own painted ground, one bit each: not drawn here.
uniform int painted = 0;

const float BOARD = 36.0;

float grid_line(vec2 p, float spacing, float width) {
	// Distance to the nearest line, lines every `spacing` metres from p = 0.
	vec2 g = abs(fract(p / spacing + 0.5) - 0.5) * spacing;
	float d = min(g.x, g.y);
	float aa = fwidth(d) * 1.5;
	return 1.0 - smoothstep(width - aa, width + aa, d);
}

void fragment() {
	vec2 p = (UV - 0.5) * BOARD; // metres, board space x and z
	int land = int(texture(land_map, UV).r * 8.0 + 0.5);
	if ((painted & (1 << land)) != 0) {
		discard;
	}
	vec4 st = land_state[land];

	// A warm grey per land, in a checker so neighbours read apart.
	float shade = ((land % 2) == 0) ? 0.5 : 0.44;
	vec3 base = vec3(shade * 1.04, shade, shade * 0.93);

	// Field centres are kept open and evenly lit: a soft lighter clearing.
	vec2 q = p + BOARD * 0.5; // metres from the board's top-left corner
	vec2 f = abs(fract(q / 4.0) - 0.5) * 4.0; // distance to field centre per axis
	float clearing = 1.0 - smoothstep(1.2, 1.9, max(f.x, f.y));
	base += clearing * 0.06;

	// Owner tint: the winner's colour, or grey for a tie.
	if (st.z > 0.5 && st.z < 1.5) {
		base = mix(base, cross_colour * 0.8, 0.35);
	} else if (st.z > 1.5 && st.z < 2.5) {
		base = mix(base, ring_colour * 0.8, 0.35);
	} else if (st.z > 2.5) {
		float g = dot(base, vec3(0.33));
		base = vec3(g * 0.72);
	}

	base *= 1.0 - st.w * 0.55;

	// The grid: lanes between fields, walls between lands.
	float field_lines = grid_line(q, 4.0, 0.08);
	float land_lines = grid_line(q, 12.0, 0.22);
	base = mix(base, vec3(0.34, 0.32, 0.3), field_lines * 0.8);
	base = mix(base, vec3(0.2, 0.19, 0.18), land_lines);

	// Board edge, and a soft darkening toward it so the board's middle reads
	// as the lit centre.
	float edge = max(abs(p.x), abs(p.y));
	base *= 1.0 - 0.18 * smoothstep(10.0, 18.0, edge);
	if (edge > 17.85) {
		base = vec3(0.17, 0.16, 0.15);
	}

	float pulse = 0.78 + 0.22 * sin(TIME * 2.4 * time_scale);
	// The land to play in takes the mover's colour, with a soft pulsing glow
	// that is strongest round its edge.
	vec2 in_land = abs(fract(q / 12.0) - 0.5) * 12.0; // metres from the land's centre
	float rim = smoothstep(4.3, 5.5, max(in_land.x, in_land.y));
	base = mix(base, glow_colour * 0.75, st.x * mix(0.3, 0.7, rim));
	vec3 glow = glow_colour * st.x * mix(0.1, 0.3, rim) * pulse;
	// The send preview: a softer white-gold light.
	vec3 send = vec3(1.0, 0.94, 0.8) * st.y * 0.16;

	ALBEDO = base;
	EMISSION = glow + send;
	ROUGHNESS = 1.0;
}
