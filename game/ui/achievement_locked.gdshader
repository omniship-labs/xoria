shader_type canvas_item;
// An achievement's medal before it is earned (game/ui/achievement_badge.gd):
// the same drawing in grey, dimmed and a little see-through.

uniform float grey : hint_range(0.0, 1.0) = 0.9;
uniform float dim : hint_range(0.0, 1.0) = 0.8;
uniform float alpha : hint_range(0.0, 1.0) = 0.7;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, vec3(g), grey) * dim;
	COLOR = vec4(c.rgb, c.a * alpha);
}
