extends GutTest
## Each world keeps the lands' lane meshes on its own navigation map, so two
## worlds alive at once (one being freed as the next loads, as between tests)
## never lay the same lanes over each other in one map.


func _regions(node: Node, out: Array[NavigationRegion3D]) -> void:
	if node is NavigationRegion3D:
		out.append(node)
	for c in node.get_children():
		_regions(c, out)


func test_two_worlds_keep_their_lanes_apart() -> void:
	var scene := load("res://game/world/world.tscn") as PackedScene
	var a := scene.instantiate() as XoriaWorld
	var b := scene.instantiate() as XoriaWorld
	add_child_autofree(a)
	add_child_autofree(b)
	await wait_physics_frames(5)
	assert_true(a.nav_map.is_valid())
	assert_ne(a.nav_map, b.nav_map, "a map each")
	assert_ne(a.nav_map, a.get_world_3d().navigation_map, "not the shared one")
	for w: XoriaWorld in [a, b]:
		var found: Array[NavigationRegion3D] = []
		_regions(w, found)
		assert_gt(found.size(), 0, "the lands carry their lane meshes")
		for r in found:
			assert_eq(r.get_navigation_map(), w.nav_map, "%s is on its world's map" % r.name)
	# Two sets of the same lanes in one map would make the engine warn here,
	# which fails the test on its own.
