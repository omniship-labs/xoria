// The koi of the blossom hills' stream and pond: all of them in one draw, each
// swimming its own way, worked out here. In the stream each keeps to a stretch
// of its own, up one side and back down the other along the stream's winds; in
// the pond they go round. UV2.x says which fish a corner belongs to and COLOR
// its colour. Built by blossom_hills_koi.gd. Works in Compatibility.
shader_type spatial;
render_mode cull_back, specular_disabled;

// One for each fish. In the stream: the middle of its stretch (z), how far it
// swims each way, where it starts, and its size. In the pond: how wide its
// round is, how deep (z), where it starts, and its size.
uniform vec4 swims[16];
uniform int in_stream = 10;
// Metres swum in a dash so far: a mark landing sends them darting on
// (blossom_hills_reactor.gd).
uniform float dash = 0.0;
uniform vec3 water_tint : source_color = vec3(0.36, 0.6, 0.58);

const float PACE = 0.13; // metres a second
const float LONG = 0.4; // from nose to tail at size 1, in metres
const vec2 POND = vec2(-2.6, 8.4);
// How far under the surface they swim, and how much water, measured along the
// view, they show through: enough for the surface over them, not for a bank.
const float DEEP = 0.035;
const float SEE_THROUGH = 0.16;

varying vec3 fish; // the corner's own place on the fish, its length being 1
varying flat float who;

#include "res://assets/art/painted_light.gdshaderinc"

// The stream's middle and the water's height: the same as stream_x and
// water_level in art/lands/blossom_hills/scripts/blossom_hills_garden.py.
float stream_x(float z) {
	return -2.05 + 0.2 * sin(0.6 - 1.05 * z);
}

float water_level(float z) {
	return -0.06 - 0.009 * (6.0 + min(z, 7.0));
}

vec2 place(int i, float t) {
	vec4 s = swims[i];
	float a = s.z + (t * PACE + dash) / max(s.x * float(i >= in_stream), s.y);
	a += 0.3 * sin(t * 0.21 + s.z * 3.0); // now quicker, now slower
	if (i < in_stream) {
		float z = s.x + s.y * sin(a);
		return vec2(stream_x(z) + 0.15 * cos(a), z);
	}
	return POND + vec2(s.x * cos(a), s.y * sin(a)) + 0.08 * vec2(sin(t * 0.17 + s.z), cos(t * 0.23 + s.z));
}

void vertex() {
	int i = int(UV2.x + 0.5);
	vec4 s = swims[i];
	who = float(i);
	fish = VERTEX + vec3(0.0, 1.0, 0.0); // the mesh waits under the ground
	vec3 p = fish * LONG * s.w;
	vec2 at = place(i, TIME);
	vec2 way = place(i, TIME + 0.25) - at;
	// The body bends in a wave that grows toward the tail.
	float beat = TIME * (4.5 + 0.4 * who) + dash * 16.0 + s.z * 5.0;
	p.x += LONG * s.w * 0.1 * sin(beat - fish.z * 5.0) * smoothstep(-0.35, 0.55, fish.z);
	float heading = atan(-way.x, -way.y);
	float c = cos(heading);
	float sn = sin(heading);
	p = vec3(p.x * c + p.z * sn, p.y, p.z * c - p.x * sn);
	NORMAL = vec3(NORMAL.x * c + NORMAL.z * sn, NORMAL.y, NORMAL.z * c - NORMAL.x * sn);
	VERTEX = vec3(at.x, water_level(at.y) - DEEP, at.y) + p;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * vec4(seen.xyz * max(1.0 - SEE_THROUGH / length(seen.xyz), 0.1), 1.0);
	clip.z = near.z / near.w * clip.w;
	POSITION = clip;
}

void fragment() {
	// Patches of its colour over cream, as koi are bred; COLOR.a is how much
	// of it they cover, 1 for a fish of one colour.
	vec2 q = vec2(fish.x * 5.0, fish.z * 7.0) + who * 7.3;
	float blot = sin(q.x + 1.3 * sin(q.y)) * sin(q.y * 0.9 + 0.7 * sin(q.x * 1.7)) * 0.5 + 0.5;
	float patch_ = smoothstep(-0.05, 0.05, COLOR.a - blot);
	vec3 skin = mix(vec3(0.9, 0.86, 0.78), COLOR.rgb, patch_);
	// The water over them: a little on the back, more toward the tail and sides.
	float under = 0.12 + 0.3 * smoothstep(0.1, 0.62, fish.z) + 0.25 * smoothstep(0.07, 0.2, abs(fish.x));
	ALBEDO = mix(skin, water_tint, under);
	ROUGHNESS = 1.0;
}
