// Waves washing up a beach and back. The surf mesh lies on the sand where it
// meets the water: UV.x is how far up the slope (0 under the water, 1 at the
// top of the wash), UV.y runs along the shore so the waves arrive unevenly.
// The tide (cove_tide) moves the whole wash up the beach and back, and what
// stirs the shallows (water_waves.gdshaderinc) pushes it about.
shader_type spatial;

#include "res://assets/art/cove_tide.gdshaderinc"
#include "res://game/world/water_waves.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float time_scale = 1.0;
uniform float period = 5.0;  // seconds from one wave to the next
uniform float slope_height = 0.3;  // metres from UV.x 0 to 1 (SURF_HI - SURF_LO in the build)

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * time_scale;
	float along = UV.y;
	// Each wave runs up quickly and slides back slowly.
	float phase = fract(t / period + 0.18 * sin(along * 2.3) + 0.08 * sin(along * 5.1 + 1.0));
	float reach = phase < 0.35 ? smoothstep(0.0, 0.35, phase) : 1.0 - smoothstep(0.35, 1.0, phase);
	float front = mix(0.12, 0.9 + 0.08 * sin(along * 3.7), reach);
	// The tide carries the whole wash up the slope and back.
	float x = UV.x - cove_tide(t) / slope_height;
	// What moves in the shallows pushes the wash up the sand and stirs up foam.
	vec3 waves = xoria_water_waves(world);
	front += clamp(waves.z * 5.0, -0.2, 0.3);
	// The foam line at the wave's front, frothier as it runs up.
	float line = 1.0 - smoothstep(0.0, 0.09 + 0.05 * reach, abs(x - front));
	// A thin sheet of water behind the front, and a dark wet edge it leaves.
	float sheet = (1.0 - smoothstep(front - 0.02, front, x)) * smoothstep(0.0, 0.25, x);
	float stirred = smoothstep(0.12, 0.5, length(waves.xy));
	float lace = 0.5 + 0.5 * sin(along * 40.0 + x * 30.0 + t * 1.5) * sin(along * 23.0 - t);
	vec3 water = vec3(0.62, 0.86, 0.84);
	vec3 foam = vec3(0.97, 0.99, 0.98);
	ALBEDO = mix(water, foam, clamp(line + (0.35 + stirred) * lace * sheet, 0.0, 1.0));
	ALPHA = clamp(line * (0.9 + 0.1 * lace) + sheet * 0.5, 0.0, 0.95) * smoothstep(0.0, 0.12, x);
}
