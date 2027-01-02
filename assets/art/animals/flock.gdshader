// Many small animals in one draw: a shoal, a flock, bees, butterflies,
// fireflies. Each corner says which part it belongs to (UV.x) and which animal
// (UV2.x), and every animal flies or swims its own loop round the middle, worked
// out here. The game moves the middle (game/animals/animals.gd). Works in
// Compatibility.
shader_type spatial;
render_mode cull_back, specular_disabled;

// The animals' own clock in seconds, and how far they have scattered (0 to 1).
instance uniform vec2 moment = vec2(0.0);

// How wide and how high their loops are, in metres, and laps a second.
uniform vec2 room = vec2(0.4, 0.05);
uniform float laps = 0.1;
// Wing beats a second, how far wings lift (radians), and how far a fish's
// body bends (metres).
uniform float beats = 0.0;
uniform float lift = 0.0;
uniform float bend = 0.0;
uniform float glows = 0.0;
// How much of the time wings are held still in a glide (0 to 1), how far birds
// lean into the turn (radians), and how far butterflies and bees flit off
// their line (metres).
uniform float glides = 0.0;
uniform float banks = 0.0;
uniform float flits = 0.0;
// See animal.gdshader.
uniform float see_through = 0.0;
uniform float tint_amount = 0.0;
uniform vec3 water_tint : source_color = vec3(0.09, 0.33, 0.4);

// The drone (its camera, in world space; w is 1 while there is one): nobody
// flies or swims through it, they part round it and close up behind it.
global uniform vec4 xoria_drone;
const float GIVES_WAY = 0.5; // metres

varying float spark;

#include "res://assets/art/painted_light.gdshaderinc"

float chance(float n) {
	return fract(sin(n * 91.7 + 3.1) * 437.5);
}

vec3 turned(vec3 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(p.x * c + p.z * s, p.y, p.z * c - p.x * s);
}

vec3 loop_at(float who, float t) {
	float a = TAU * (chance(who) + t * laps * (0.75 + 0.5 * chance(who + 7.0)));
	float far = room.x * (0.35 + 0.65 * chance(who + 3.0)) * (1.0 + 0.25 * sin(a * 2.0 + who * 9.0));
	far *= 1.0 + 1.6 * moment.y;
	vec3 at = vec3(cos(a) * far, room.y * sin(a * 1.7 + who * 20.0), sin(a) * far);
	// Three waves that never line up, so nobody flits the same way twice.
	at += flits * vec3(sin(t * 2.3 + who * 50.0), sin(t * 3.7 + who * 31.0) + 0.6 * sin(t * 6.1 + who * 17.0),
		cos(t * 2.9 + who * 77.0));
	return at;
}

void vertex() {
	float who = UV2.x;
	float t = moment.x;
	int part = int(UV.x * 8.0);
	vec3 p = VERTEX;
	if (part == 4 || part == 5) {
		float side = part == 5 ? 1.0 : -1.0;
		// Birds beat for a while, then hold their wings a little up and glide.
		float spell = 0.5 + 0.5 * sin(t * 0.8 + who * 41.0);
		float beating = glides > 0.0 ? smoothstep(glides - 0.12, glides + 0.12, spell) : 1.0;
		float a = side * mix(0.14, lift * sin(TAU * (t * beats + who * 5.0)), beating);
		p = vec3(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a), p.z);
	}
	p.x += bend * sin(t * 11.0 + who * 30.0 - p.z * 14.0) * smoothstep(-0.08, 0.14, p.z);
	vec3 at = loop_at(who, t);
	vec3 way = loop_at(who, t + 0.05) - at;
	float heading = atan(-way.x, -way.z);
	// The loops run clockwise from above, so birds lean in to the right.
	float lean = -banks;
	p.xy = vec2(p.x * cos(lean) - p.y * sin(lean), p.x * sin(lean) + p.y * cos(lean));
	vec3 off = (MODEL_MATRIX * vec4(at, 1.0)).xyz - xoria_drone.xyz;
	float far = length(off);
	// Further out the nearer they were: never nearer than GIVES_WAY.
	float aside = (sqrt(far * far + GIVES_WAY * GIVES_WAY) - far) * (1.0 - smoothstep(1.0, 2.5, far)) * xoria_drone.w;
	at += inverse(mat3(MODEL_MATRIX)) * (off / max(far, 1e-3)) * aside;
	VERTEX = at + turned(p, heading);
	NORMAL = turned(NORMAL, heading);
	spark = glows * (0.5 + 0.5 * sin(t * 1.9 + who * 40.0));
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * vec4(seen.xyz * max(1.0 - see_through / length(seen.xyz), 0.1), 1.0);
	clip.z = near.z / near.w * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, water_tint, tint_amount);
	EMISSION = COLOR.rgb * spark;
	ROUGHNESS = 1.0;
}
