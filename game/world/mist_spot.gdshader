shader_type spatial;
// One soft puff of a bank of mist (mist_spots.gd): a quad turned to the camera,
// drawn a little toward it so the puff covers what stands inside it.

render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(0.86, 0.86, 0.88);
uniform float thickness = 0.6;
uniform float shown = 1.0;
uniform float reach = 2.0;
uniform float seed = 0.0;

void vertex() {
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	float away = max(length(centre), 0.001);
	// Nearer by its reach, and smaller to match, so it looks the same size.
	float near = max(away - reach, away * 0.3);
	vec3 at = centre * (near / away) + vec3(VERTEX.xy * (near / away), 0.0);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float wisp = sin(p.x * 4.0 + seed + TIME * 0.25) * sin(p.y * 5.0 - seed - TIME * 0.18);
	float soft = smoothstep(1.0, 0.15, length(p) + wisp * 0.12);
	ALBEDO = colour;
	ALPHA = soft * thickness * 0.85 * shown;
}
