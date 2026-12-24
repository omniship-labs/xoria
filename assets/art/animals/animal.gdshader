// An animal: one mesh in vertex colours, moved by turning its parts round
// their joints here, so there is no skeleton and each animal is one draw, like
// the villagers (assets/art/villagers/villager.gdshader). UV.x says which part a
// corner belongs to and UV2 where that part's joint is; both come from
// art/animals/scripts/creature.py. The game sets the pose
// (game/animals/animal_figure.gd). Works in Compatibility.
shader_type spatial;
render_mode cull_back, specular_disabled;

// Legs swung forward, in radians: front left, front right, back left, back
// right (a bird's two are the back ones).
instance uniform vec4 legs = vec4(0.0);
// Head up, head turned left, wings or fins lifted, tail turned left.
instance uniform vec4 body = vec4(0.0);
// How far the body ripples up and down (metres), where the ripple is, how far
// it bends from side to side (metres), and how big a whale's spout is.
instance uniform vec4 flow = vec4(0.0);
// How high the water's surface is (world).
instance uniform float water = -1000.0;

// For animals that swim. The lands' water is drawn solid, so what lies below
// it is drawn as if it were this much nearer the camera, and tinted.
uniform float see_through = 0.0;
uniform vec3 water_tint : source_color = vec3(0.09, 0.33, 0.4);

varying float under;

#include "res://assets/art/painted_light.gdshaderinc"

// Turned about x: up for a positive angle, as the front is -z.
vec3 lifted(vec3 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
}

vec3 rolled(vec3 p, float a) {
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
	vec3 joint = vec3(0.0, UV2.y, -UV2.x);
	if (part == 1) {
		VERTEX = joint + turned(lifted(VERTEX - joint, body.x), body.y);
		NORMAL = turned(lifted(NORMAL, body.x), body.y);
	} else if (part == 2 || part == 3) {
		// The pairs are front left with back right, and front right with back left.
		bool front = UV2.x > 0.001;
		float a = front ? (part == 2 ? legs.x : legs.y) : (part == 2 ? legs.w : legs.z);
		VERTEX = joint + lifted(VERTEX - joint, a);
		NORMAL = lifted(NORMAL, a);
	} else if (part == 4 || part == 5) {
		float side = part == 5 ? 1.0 : -1.0;
		joint = vec3(side * UV2.x, UV2.y, 0.0);
		VERTEX = joint + rolled(VERTEX - joint, side * body.z);
		NORMAL = rolled(NORMAL, side * body.z);
	} else if (part == 6) {
		VERTEX = joint + turned(VERTEX - joint, body.w);
		NORMAL = turned(NORMAL, body.w);
	} else if (part == 7) {
		VERTEX = joint + (VERTEX - joint) * flow.w;
	}
	// Both run down the body and grow towards the tail.
	float along = smoothstep(-0.3, 0.6, VERTEX.z);
	VERTEX.y += flow.x * sin(flow.y - VERTEX.z * 4.0) * along;
	VERTEX.x += flow.z * sin(flow.y - VERTEX.z * 9.0) * (0.3 + along);
	under = water - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	// Written for every kind: a shader that sets POSITION at all has to set it always.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 at = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * vec4(seen.xyz * max(1.0 - see_through / length(seen.xyz), 0.1), 1.0);
	at.z = near.z / near.w * at.w;
	POSITION = at;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (see_through > 0.0) {
		ALBEDO = mix(ALBEDO, water_tint, 0.75 * smoothstep(-0.02, 0.3, under));
	}
	ROUGHNESS = 1.0;
}
