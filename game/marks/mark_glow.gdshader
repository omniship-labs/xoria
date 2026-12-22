shader_type spatial;
// A soft halo of light on the ground round a mark, following its shape: a ring
// or two crossed arms. It lies under the mark, so the mark itself keeps its
// land's natural colour. It only adds light, so it never greys a bright field.
// Works in Compatibility.

render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 glow_colour : source_color = vec3(1.0, 0.9, 0.7);
// How strong the halo is at the mark's edge.
uniform float strength = 0.4;
uniform bool is_cross = false;
// The quad's half side, and the mark's own size on it, in metres.
uniform float half_side = 2.0;
uniform float ring_radius = 1.18;
uniform float arm_length = 1.4;
uniform float half_width = 0.28;
// How far the halo reaches past the mark's edge, in metres.
uniform float spread = 0.55;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * half_side;
	float d;
	if (is_cross) {
		// Turned so the arms lie on the axes, then folded onto one arm.
		vec2 q = abs(vec2(p.x + p.y, p.x - p.y) * 0.7071);
		q = q.x > q.y ? q : q.yx;
		d = length(vec2(max(q.x - arm_length, 0.0), q.y));
	} else {
		d = abs(length(p) - ring_radius);
	}
	float away = clamp((d - half_width) / spread, 0.0, 1.0);
	ALBEDO = glow_colour;
	ALPHA = strength * (1.0 - away) * (1.0 - away);
}
