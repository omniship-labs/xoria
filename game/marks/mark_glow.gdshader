shader_type spatial;
// The halo round a mark as added light, for most lands.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/marks/mark_glow.gdshaderinc"
