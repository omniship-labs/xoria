// Rope bridges and ladders in the wind: the anchored ends stay put and the
// middle swings downwind in each gust, bouncing a little. UV.x is how far a
// point may swing (0 at the posts, 1 mid-span), baked in by the land script.
// Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/drone_touch.gdshaderinc"

uniform float swing = 0.22; // metres the middle moves in a full gust

#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float give = UV.x;
	float gust = wind_gust(world, TIME);
	vec3 push = WIND_DIR * gust * swing * give;
	push.y -= abs(gust) * 0.06 * give; // the sag deepens as it swings
	push.y += sin(TIME * 2.4 + dot(world, vec3(0.7, 0.0, 0.9))) * 0.025 * give;
	push += drone_touch(world, 0.14 * give);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
