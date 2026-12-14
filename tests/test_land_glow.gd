extends GutTest
## The glow on the land to play in (issue #187): every land has a wall of
## light round its edge, lit only where the next mark may go, in the mover's
## colour, and drawn after a land's own see-through parts.

const R = preload("res://core/rules.gd")
const WORLD := preload("res://game/world/world.tscn")

var world: XoriaWorld


func before_each() -> void:
	world = WORLD.instantiate()
	world.glow_fade_seconds = 0.0
	add_child_autofree(world)


func _curtain(land: int) -> ShaderMaterial:
	var node := world.effects.get_node("Curtain%d" % land) as MeshInstance3D
	return node.material_override as ShaderMaterial


func test_every_land_has_a_wall_of_light() -> void:
	for land in 9:
		var mat := _curtain(land)
		assert_not_null(mat, "land %d" % land)
		assert_eq(mat.get_shader_parameter("land"), land)


func test_only_the_land_to_play_in_lights_up() -> void:
	var open: Array[int] = [1]
	world.set_playable(open, R.RING)
	var state: PackedVector4Array = _curtain(1).get_shader_parameter("land_state")
	assert_eq(state[1].x, 1.0, "the land to play in glows")
	assert_eq(state[0].x, 0.0, "the others do not")
	assert_eq(state[0].w, 1.0, "the others dim")
	assert_eq(_curtain(1).get_shader_parameter("glow_colour"), XoriaWorld.RING_COLOUR)


func test_signals_draw_over_a_lands_own_see_through_parts() -> void:
	assert_gt(_curtain(0).render_priority, 0)
	for land in XoriaLandArt.LANDS:
		var overlay := world.lands.get_node("Signals%d" % land) as MeshInstance3D
		assert_gt(overlay.material_override.render_priority, 0, "land %d" % land)
