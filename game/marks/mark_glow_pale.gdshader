shader_type spatial;
// The halo round a mark on nearly white fields, where added light would not
// show: it tints the ground with the light's colour instead.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/marks/mark_glow.gdshaderinc"
