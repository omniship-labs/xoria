// The falls' mist drifting over the stacks: big soft billboards that only
// show during a lull and thin out again when the wind comes back.
// Works in Compatibility.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/art/lull.gdshaderinc"

uniform float thickness = 0.32;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float puff = smoothstep(1.0, 0.0, d);
	puff *= puff;
	ALBEDO = vec3(0.93, 0.95, 0.98);
	ALPHA = puff * COLOR.a * thickness * lull(TIME);
}
