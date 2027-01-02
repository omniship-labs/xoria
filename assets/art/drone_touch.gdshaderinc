// The drone's touch (game/world/drone_touch.gd): plants and ropes near it lean
// away from it and swing back a little past their rest once it has gone by.
// Both are switched off (w = 0) whenever the drone is high up, as in the play
// view, so this then costs one test a corner.

// Where the drone is, in the world. w: how hard it pushes, 0 to 1.
global uniform vec4 xoria_drone_push;
// Where it was about half a second ago. w: how hard things swing back there.
global uniform vec4 xoria_drone_trail;

// How far a point moves, in metres, if what is nearest to the drone moves `most`.
vec3 drone_touch(vec3 touched, float most) {
	if (xoria_drone_push.w <= 0.0 || most <= 0.0) {
		return vec3(0.0);
	}
	vec3 off = touched - xoria_drone_push.xyz;
	float near = (1.0 - smoothstep(0.15, 1.3, length(off))) * xoria_drone_push.w;
	vec2 aside = off.xz / (length(off.xz) + 0.08);
	vec3 back = touched - xoria_drone_trail.xyz;
	float after = (1.0 - smoothstep(0.1, 1.1, length(back))) * xoria_drone_trail.w * (1.0 - near);
	vec2 swing = back.xz / (length(back.xz) + 0.08);
	vec2 move = aside * near - swing * after * 0.4;
	return vec3(move.x, -near * 0.3, move.y) * most;
}
