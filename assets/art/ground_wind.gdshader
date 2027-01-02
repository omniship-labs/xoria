// The ground under the wind: each gust crosses it as a paler band, and the
// green parts shiver. Dirt barely changes.
shader_type spatial;
render_mode specular_disabled;

#include "res://assets/art/wind.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float cut = 0.0;

varying vec3 world;

#include "res://assets/art/painted_light.gdshaderinc"
#include "res://game/world/under_water.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 still = texture(albedo, UV);
	float green = clamp((still.g - still.r) * 6.0, 0.0, 1.0);
	float gust = wind_gust(world, TIME);
	float shiver = sin(TIME * 6.0 + world.x * 5.0 + world.z * 7.0) * 0.004 * green * max(gust, 0.0);
	vec4 base = texture(albedo, UV + WIND_DIR.xz * shiver);
	ALBEDO = base.rgb * (1.0 + gust * mix(0.06, 0.4, green));
	ALBEDO = xoria_sea_floor(ALBEDO, world);
	ROUGHNESS = 1.0;
	if (cut > 0.0) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
