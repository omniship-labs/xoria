// A puff of spray where a waterfall lands: soft, lumpy and lit by the hour of
// the day only through its colour, so it stays out of the lands' baked shade.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D patterns : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.34;
uniform vec3 colour : source_color = vec3(0.97, 0.985, 1.0);

varying flat vec2 lump;

void vertex() {
	// Turned to face the camera, keeping its own size and turn.
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float turn = INSTANCE_CUSTOM.x;
	facing = facing * mat4(vec4(cos(turn), -sin(turn), 0.0, 0.0), vec4(sin(turn), cos(turn), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(size);
	MODELVIEW_MATRIX[3] = VIEW_MATRIX * MODEL_MATRIX[3];
	lump = vec2(turn * 0.37, turn * 0.71);
}

void fragment() {
	float far = length(UV - 0.5) * 2.0;
	float cloud = texture(patterns, UV * 0.22 + lump).g;
	ALBEDO = colour;
	ALPHA = smoothstep(1.0, 0.1, far + (0.5 - cloud) * 0.7) * smoothstep(1.0, 0.8, far) * COLOR.a * strength;
}
