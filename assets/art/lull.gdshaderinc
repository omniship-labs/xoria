// Cliff falls' lulls: now and then the wind drops for a while, the falls'
// mist thickens over the stacks, then the wind returns and clears it.
// 0 is a clear blowy spell, 1 the thickest of a lull. One cycle is about
// a minute and a half, so a game sees a few.
float lull(float time) {
	float slow = 0.5 + 0.5 * sin(time * 0.07) + 0.25 * sin(time * 0.031 + 1.3);
	return smoothstep(0.55, 1.05, slow);
}
