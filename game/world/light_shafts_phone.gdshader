shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The shafts on a phone: without the soft edge where a beam meets something
// solid, because reading the scene's depth is dear there (see
// ground_mist_sheets.gdshader). They fade out above the ground anyway.
#define NO_DEPTH
#include "light_shafts.gdshaderinc"
