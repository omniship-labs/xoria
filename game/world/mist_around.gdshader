shader_type spatial;
// The mist round the land in play (mist_around.gd): one pass over the picture
// that finds where on the board each pixel stands, leaves the land's own
// square clear and thickens away from it, over ground, trees and roofs alike.

render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled,
	shadows_disabled, fog_disabled;

uniform sampler2D depth_picture : hint_depth_texture, filter_nearest;
uniform vec3 colour : source_color = vec3(0.86, 0.86, 0.88);
uniform float thickness = 0.6;
uniform float shown = 1.0;
// The clear rectangle, on the board: west, north, east, south (metres).
uniform vec4 clear_box = vec4(-6.0, -6.0, 6.0, 6.0);
uniform float soft = 2.5;
// From the world's axes to the board's.
uniform mat4 to_board;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_picture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 at = (to_board * INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 out_by = max(max(clear_box.xy - at.xz, at.xz - clear_box.zw), vec2(0.0));
	float away = smoothstep(0.0, soft, length(out_by));
	float wisp = sin(at.x * 0.45 + TIME * 0.12) * sin(at.z * 0.6 - TIME * 0.09);
	// The sky, far past the island, stays as it is.
	float land = 1.0 - smoothstep(60.0, 120.0, length(at.xz));
	ALBEDO = colour;
	ALPHA = clamp(thickness * away * land * (1.0 + 0.2 * wisp), 0.0, 0.95) * shown;
}
