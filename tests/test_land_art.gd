extends GutTest
## Painted lands (issue #82): each one listed loads with its fields in place,
## and its own marks are used on it.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const WORLD := preload("res://game/world/world.tscn")


func test_painted_lands_have_their_fields_in_place() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	for land in XoriaLandArt.LANDS:
		var node := world.lands.get_node("Land%d" % land) as Node3D
		for field in 9:
			var marker := node.get_node("field_%d" % field) as Node3D
			var at := node.position + marker.position
			assert_lt(at.distance_to(G.field_center(R.move_of(land, field))), 0.05)


func test_a_painted_land_uses_its_own_marks() -> void:
	var marks := XoriaMarks.new()
	add_child_autofree(marks)
	for player in [R.CROSS, R.RING]:
		var field := 0 if player == R.CROSS else 1
		var m := marks.place(R.move_of(0, field), player)
		assert_not_null(m.get_node_or_null("piece_0"))
		assert_not_null(m.get_node_or_null("seam"))
		assert_null(m.get_node_or_null("glow"), "no player colour on a land's own mark")


func test_painted_ghost_is_see_through() -> void:
	var g := XoriaMarks.build(R.RING, true, 0, 0)
	assert_null(g.get_node_or_null("seam"))
	var piece := g.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert_eq(piece.material_override, XoriaMarks.ghost_material(R.RING))
	g.free()


func test_grey_lands_keep_grey_marks() -> void:
	var m := XoriaMarks.build(R.CROSS, false, 4, 0)
	assert_not_null(m.get_node_or_null("glow"))
	m.free()
