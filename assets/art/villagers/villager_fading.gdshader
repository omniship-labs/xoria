// A villager who fades because they stand between the player and the camera
// (Explore's Walk). Its own shader, so that nobody else pays for the fade.
shader_type spatial;
render_mode cull_back, specular_disabled;

#define FADING
#include "res://assets/art/villagers/villager.gdshaderinc"
