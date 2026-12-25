// Leaves between the camera and the player's person are drawn see-through while
// they walk about in Explore (game/explore/explore_walk.gd), or a forest would
// hide them: a dither, so it stays in the opaque pass.
// How far off the person is, in metres; 0 while nobody walks.
global uniform float xoria_see_through;

// How much of a point is left out, 0 to 1. at: the point in view space.
float seen_through(vec3 at) {
	float off = length(at.xy);
	float before = smoothstep(0.1, 0.5, xoria_see_through + at.z);
	return 0.85 * before * (1.0 - smoothstep(0.45, 0.95, off));
}
