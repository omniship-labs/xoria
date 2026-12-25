// One step of the water's waves (XoriaWaterWaves): the wave equation over a
// small square of the world that goes along with the camera. Red is how high the
// surface stands over its rest, green how fast it rises, in metres.
//
// Each cell is pulled towards the height of its neighbours, so a push runs out
// in rings that cross, meet and die down as they would. A body in the water
// takes the room of what it pushes aside: where it was the water falls back in,
// where it is now it is pushed out. Nothing is made or lost, so a still body
// leaves the water still and a moving one draws a wake.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

const int MOST = 16;

uniform sampler2D before : filter_nearest, repeat_disable;
uniform float cells = 192.0;
uniform float cell = 0.04;      // metres
uniform vec2 moved = vec2(0.0); // how many cells the square moved since the last step
uniform float seconds = 0.0166;
uniform float pace = 1.1;       // metres a second a ripple runs
uniform float calms = 0.7;      // how quickly waves die down, per second
uniform bool still = true;      // start from flat water
// Where things push: metres from the square's corner, radius, metres of water
// moved there at once (up where it is more than 0).
uniform vec4 pushes[MOST];
uniform int count = 0;

vec2 at(vec2 spot) {
	if (any(lessThan(spot, vec2(0.5))) || any(greaterThan(spot, vec2(cells - 0.5)))) {
		return vec2(0.0);
	}
	return texelFetch(before, ivec2(spot), 0).rg;
}

void fragment() {
	vec2 spot = floor(UV * cells) + 0.5;
	vec2 height = vec2(0.0);
	if (!still) {
		vec2 was = spot + moved;
		vec2 here = at(was);
		vec2 round_ = at(was + vec2(1.0, 0.0)) + at(was - vec2(1.0, 0.0)) + at(was + vec2(0.0, 1.0)) + at(was - vec2(0.0, 1.0));
		vec2 pull = round_ - 4.0 * here;
		float rising = here.g + pull.r * pace * pace / (cell * cell) * seconds;
		rising += pull.g * 0.02;  // the smallest waves die first
		rising *= exp(-calms * seconds);
		height = vec2(here.r + rising * seconds, rising);
	}
	vec2 metres = spot * cell;
	for (int i = 0; i < count; i++) {
		vec2 off = metres - pushes[i].xy;
		height.r += pushes[i].w * exp(-dot(off, off) / (pushes[i].z * pushes[i].z));
	}
	// Waves run out at the square's edge instead of coming back from it.
	vec2 edge = min(spot, cells - spot) / cells;
	height *= smoothstep(0.0, 0.06, min(edge.x, edge.y));
	COLOR = vec4(clamp(height, vec2(-0.3, -6.0), vec2(0.3, 6.0)), 0.0, 1.0);
}
