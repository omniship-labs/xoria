// The sea's swell, the same waves as game/world/swell.gd (XoriaSwell.WAVES),
// so water drawn with it rises with the rafts and the marks on them. Time is
// the global uniform xoria_swell_time, which the game advances, not TIME.
// Usage in a land's water shader:
//   #include "res://game/world/swell.gdshaderinc"
//   float h = xoria_swell_height(world_xz_in_board_space) * amplitude;

global uniform float xoria_swell_time;

float xoria_swell_height(vec2 p) {
	float t = xoria_swell_time;
	return 0.55 * sin(0.9 * p.x + 0.4 * p.y + 1.3 * t + 0.0)
		+ 0.3 * sin(-0.5 * p.x + 1.1 * p.y + 1.7 * t + 1.0)
		+ 0.15 * sin(1.7 * p.x + -1.3 * p.y + 2.3 * t + 2.0);
}
