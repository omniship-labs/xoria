// Grass and flowers growing at many heights in one mesh, such as the meadows
// on cliff falls' stacks. land_sway.gdshader bends a plant by its height over
// the mesh's origin; here UV.x holds each point's height over its own foot in
// metres, baked in by the land script. Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/drone_touch.gdshaderinc"

uniform float sway = 0.3; // metres a point a metre up would move in a full gust
uniform float sheen = 0.35; // how much a gust pales the tips
// A mark landing nearby (world position, strength in metres): the grass
// within reach bends away from it and springs back.
global uniform vec4 xoria_mark_push;

varying float pale;

#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lift = UV.x;
	float gust = wind_gust(world, TIME);
	pale = 1.0 + gust * sheen * min(lift * 4.0, 1.0);
	vec3 push = WIND_DIR * gust * sway * lift;
	push.x += sin(TIME * 4.3 + dot(world, vec3(3.1, 0.0, 4.2))) * 0.04 * lift;
	vec3 away = world - xoria_mark_push.xyz;
	float reach = 1.0 - smoothstep(1.2, 2.6, length(away));
	away.y = 0.0;
	push += normalize(away + vec3(1e-4, 0.0, 0.0)) * xoria_mark_push.w * reach * min(lift * 3.0, 1.0);
	push += drone_touch(world, min(lift * 0.9, 0.4));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	ALBEDO = COLOR.rgb * pale;
	ROUGHNESS = 1.0;
}
