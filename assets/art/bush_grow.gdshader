// The standing stones' heather and gorse: they grow up out of the heath as
// night falls and sink back at dawn (decision, 15 Dec), each clump from its
// own foot and at its own moment, then sway in the wind like the other
// plants. Each card keeps its clump's foot in UV2 (east, and north as glTF
// stores it) and the vertex colour's alpha (height). standing_stones_night.gd
// sets `grow`.
// Works in Compatibility.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://assets/art/wind.gdshaderinc"
#include "res://assets/art/drone_touch.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
// 0 all sunk into the heath, 1 all grown.
uniform float grow = 0.0;
uniform float sway = 0.07;
global uniform vec4 xoria_mark_push;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

#include "res://assets/art/painted_light.gdshaderinc"

void vertex() {
	// glTF keeps v flipped: north is 1 - v here (standing_stones_land.py writes the foot's north).
	vec3 foot = vec3(UV2.x, COLOR.a, -(1.0 - UV2.y));
	float delay = hash(UV2 * 3.7) * 0.6;
	float g = smoothstep(delay, delay + 0.4, grow);
	vec3 out_of_foot = (VERTEX - foot);
	float h = max(out_of_foot.y, 0.0);
	vec3 world = (MODEL_MATRIX * vec4(foot, 1.0)).xyz;
	float gust = wind_gust(world, TIME);
	vec3 push = WIND_DIR * gust * sway * h * 2.0;
	vec3 away = world - xoria_mark_push.xyz;
	away.y = 0.0;
	float reach = 1.0 - smoothstep(1.2, 2.6, length(away));
	push += normalize(away + vec3(1e-4, 0.0, 0.0)) * xoria_mark_push.w * reach * h * 1.4;
	push += drone_touch(world, min(h, 0.35));
	VERTEX = foot + (out_of_foot + push) * g;
}

void fragment() {
	vec4 base = texture(albedo, UV);
	ALBEDO = base.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = base.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
