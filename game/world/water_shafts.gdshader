// Shafts of light that fall through the cove's water (XoriaUnderWater): thin
// upright sheets, all in one mesh, that turn to face the camera and lean with
// the light. Each comes and goes as the waves above gather the light and lose it.
// UV.x is across a sheet, UV.y down it, UV2 the foot of its middle and COLOR.r its number.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://game/world/under_water.gdshaderinc"

uniform vec3 colour : source_color = vec3(0.6, 0.95, 0.95);
uniform float strength = 0.3;
uniform float wide = 0.16;
// How far the light leans for each metre down (x and z).
uniform vec2 lean = vec2(0.3, 0.2);
// How far one can see through the water, in metres.
uniform float clear = 5.0;

varying float bright;

void vertex() {
	float number = COLOR.r * 97.0;
	float t = xoria_under_water.w;
	float scale = xoria_under_water.z;
	vec3 top = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	vec2 off = top.xz - CAMERA_POSITION_WORLD.xz;
	vec2 side = normalize(vec2(-off.y, off.x) + 0.0001);
	float deep = -VERTEX.y;
	float across = (UV.x - 0.5) * wide * (0.5 + fract(number * 1.7)) * (1.0 + deep * 0.8);
	vec3 at = top;
	at.xz += (side * across + lean * deep) * scale;
	at.y -= deep * scale;
	float far = length(off) / scale;
	bright = pow(max(0.5 + 0.5 * sin(t * (0.5 + 0.4 * fract(number * 3.1)) + number), 0.0), 2.0)
		* smoothstep(0.25, 1.0, far) * (1.0 - smoothstep(clear * 0.4, clear, far)) * xoria_under_water.y;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0));
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = colour * strength * bright * across * across * (1.0 - UV.y) * smoothstep(0.0, 0.08, UV.y);
}
