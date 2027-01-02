// Plants in the wind. The foot stays still and the top moves most.
// Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/drone_touch.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform float cut = 0.0; // alpha clip, 0 for solid parts
uniform float sway = 0.15; // metres the top moves in a gust
uniform float top = 10.0; // the plant's height in metres
uniform bool together = true; // one plant moves as one; false for baked grass
uniform float sheen = 0.0; // how much a gust pales the plant
varying float pale;
uniform float flutter = 0.0; // extra shiver for needle cards
// How far the game has faded this plant out of the way of the fields in play
// (0 solid, 1 gone), as a dither so it stays in the opaque pass. A plain
// uniform: an instance uniform takes a slot per instance in a buffer that
// browsers cap at 4096, fewer than the lands' props. A faded prop gets its
// own copy of the material instead (world.gd).
uniform float fade = 0.0;
// A mark landing nearby (the game's xoria_mark_push: world position, strength
// in metres): plants within reach bend away from it and spring back.
global uniform vec4 xoria_mark_push;

#include "res://assets/art/painted_light.gdshaderinc"
#include "res://assets/art/see_through.gdshaderinc"

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = pow(clamp(VERTEX.y / top, 0.0, 1.2), 1.6);
	float gust = wind_gust(together ? foot : world, TIME);
	pale = 1.0 + gust * sheen * bend;
	vec3 push = WIND_DIR * gust * sway * bend;
	push += vec3(0.0, 1.0, 0.6) * sin(TIME * 5.0 + dot(world, vec3(3.1, 2.3, 4.2))) * flutter * bend;
	vec3 away = world - xoria_mark_push.xyz;
	away.y = 0.0;
	float reach = 1.0 - smoothstep(1.2, 2.6, length(away));
	push += normalize(away + vec3(1e-4, 0.0, 0.0)) * xoria_mark_push.w * reach * bend * 1.4;
	// The drone brushes low plants aside whole, and only the leaves of tall ones.
	float gives = bend * min(top, 0.5) * (1.0 - smoothstep(1.5, 3.0, top));
	gives += cut > 0.0 ? 0.16 * smoothstep(0.1, 0.5, VERTEX.y) * smoothstep(1.5, 3.0, top) : 0.0;
	push += drone_touch(world, gives);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	float gone = fade;
	if (xoria_see_through > 0.0) {
		gone = max(gone, seen_through(VERTEX));
	}
	if (gone > 0.0 && !IN_SHADOW_PASS) {
		// A 4 by 4 ordered dither: fade of the pixels drop out. The shadow
		// stays whole, so the ground under it doesn't flicker.
		ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
		int i = cell.x + cell.y * 4;
		float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
			3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		if ((bayer[i] + 0.5) / 16.0 < gone) {
			discard;
		}
	}
	vec4 base = textured ? texture(albedo, UV) : vec4(1.0);
	ALBEDO = base.rgb * COLOR.rgb * pale;
	ROUGHNESS = 1.0;
	if (cut > 0.0) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
