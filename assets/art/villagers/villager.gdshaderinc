// A villager (issue #54): one mesh in vertex colours, moved by turning its
// parts round their joints here, so there is no skeleton and each villager is
// one draw. Every corner says which part it belongs to in UV.x (body, head,
// left arm, right arm, left leg, right leg), and the joints match
// art/villagers/scripts/figure.py. The game sets the two poses per villager
// (game/villagers/villager_figure.gd). Works in Compatibility.
// Left arm up, right arm up, left arm out, right arm out, in radians.
instance uniform vec4 arms = vec4(0.0);
// Left leg forward, right leg forward, head up, head turned left.
instance uniform vec4 legs_head = vec4(0.0);
#ifdef FADING
// How much of them is drawn, 0 to 1.
instance uniform float seen = 1.0;
#endif

const vec3 SHOULDER = vec3(0.085, 0.475, 0.0);
const vec3 HIP = vec3(0.062, 0.23, 0.0);
const vec3 NECK = vec3(0.0, 0.53, 0.0);

#include "res://assets/art/painted_light.gdshaderinc"

// Turned about x: up or forward for a positive angle, as the front is -z.
vec3 lifted(vec3 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
}

// Turned about z: away from the body on the right for a positive angle.
vec3 spread(vec3 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
}

vec3 turned(vec3 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(p.x * c + p.z * s, p.y, p.z * c - p.x * s);
}

void vertex() {
	int part = int(UV.x * 8.0);
	if (part == 1) {
		VERTEX = NECK + turned(lifted(VERTEX - NECK, legs_head.z), legs_head.w);
		NORMAL = turned(lifted(NORMAL, legs_head.z), legs_head.w);
	} else if (part == 2 || part == 3) {
		bool right = part == 3;
		vec3 joint = right ? SHOULDER : SHOULDER * vec3(-1.0, 1.0, 1.0);
		float up = right ? arms.y : arms.x;
		float out_ = right ? arms.w : -arms.z;
		VERTEX = joint + spread(lifted(VERTEX - joint, up), out_);
		NORMAL = spread(lifted(NORMAL, up), out_);
	} else if (part >= 4) {
		bool right = part == 5;
		vec3 joint = right ? HIP : HIP * vec3(-1.0, 1.0, 1.0);
		float swing = right ? legs_head.y : legs_head.x;
		VERTEX = joint + lifted(VERTEX - joint, swing);
		NORMAL = lifted(NORMAL, swing);
	}
}

void fragment() {
#ifdef FADING
	// A fine dither instead of see-through, which needs no sorting.
	ivec2 at = ivec2(FRAGCOORD.xy) % 4;
	int order = ((at.x ^ at.y) & 1) * 8 + (at.y & 1) * 4 + (((at.x ^ at.y) >> 1) & 1) * 2 + ((at.y >> 1) & 1);
	if (seen < (float(order) + 0.5) / 16.0) {
		discard;
	}
#endif
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
