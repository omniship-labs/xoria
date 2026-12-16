extends GutTest
## The island under the board (issue #197): each land's own edge down the side
## over one shared rock, from art/island. It reaches out under the lands'
## ground past the board, tapers to a point over the cloud sea, and never rises into the
## board where the fields and the drone are.

const WORLD := preload("res://game/world/world.tscn")
const G = preload("res://game/world/board_geometry.gd")


func _island_points(world: XoriaWorld) -> PackedVector3Array:
	var island := world.get_node("Island") as Node3D
	var points := PackedVector3Array()
	for m: MeshInstance3D in island.find_children("*", "MeshInstance3D", true, false):
		for v in m.mesh.get_faces():
			points.append(m.global_transform * v)
	return points


func test_world_uses_the_painted_island() -> void:
	assert_true(ResourceLoader.exists(XoriaWorld.ISLAND_ART))
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var island := world.get_node_or_null("Island")
	assert_not_null(island)
	assert_false(island is MeshInstance3D, "the painted island, not the plain rock")
	var low := INF
	var reach := 0.0
	for p in _island_points(world):
		low = minf(low, p.y)
		reach = maxf(reach, maxf(absf(p.x), absf(p.z)))
	assert_lt(low, -20.0, "its point hangs just over the cloud sea")
	assert_gt(reach, G.HALF_BOARD + 5.0, "it reaches out under the lands' ground past the board")


func test_island_stays_under_the_board() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var inner := G.HALF_BOARD - 0.5
	for p in _island_points(world):
		if absf(p.x) < inner and absf(p.z) < inner:
			assert_lt(p.y, -0.04, "under the board at %s" % p)
			if p.y >= -0.04:
				return
