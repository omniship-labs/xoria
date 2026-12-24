extends GutTest
## The island under the board (issue #197): each land's own edge down the side
## over one shared rock, from art/island. It reaches out under the lands'
## ground past the board, tapers to a point over the clouds, and never rises into the
## board where the fields and the drone are.

const WORLD := preload("res://game/world/world.tscn")
const G = preload("res://game/world/board_geometry.gd")


func _island_points(world: XoriaWorld) -> PackedVector3Array:
	var island := world.get_node("Island") as Node3D
	var points := PackedVector3Array()
	for m: MeshInstance3D in island.find_children("*", "MeshInstance3D", true, false):
		if m.name.begins_with("spill_"):  # water starts well inside, in its bed
			continue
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
	assert_lt(low, -20.0, "its point hangs low over the clouds")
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


func test_every_outer_land_has_its_cliff_its_lip_and_something_pouring_off_it() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var island := world.get_node("Island") as Node3D
	for land: String in XoriaIslandSides.FACES:
		assert_not_null(island.find_child("cliff_" + land, true, false), "%s's cliff" % land)
		assert_not_null(island.find_child("lip_" + land, true, false), "%s's lip" % land)
		if land == "pirate_cove":  # its fall is the sea's, part of the land itself
			assert_gt(world.lands.get_node("Land5").find_children("*_fall", "", true, false).size(), 0)
		else:
			assert_gt(island.find_children("spill_*_" + land, "", true, false).size(), 0, "%s spills over" % land)


func test_the_cliffs_are_left_out_only_where_they_cannot_be_seen() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var sides := world.find_child("Sides", true, false) as XoriaIslandSides
	assert_not_null(sides)
	var island := world.get_node("Island")
	var pine := island.find_child("cliff_pine_wood", true, false) as Node3D
	var heath := island.find_child("cliff_standing_stones", true, false) as Node3D
	sides.look_from(Vector3(0, 12, 0))
	assert_false(pine.visible, "from over the middle no cliff shows")
	sides.look_from(Vector3(-30, 6, -30))
	assert_true(pine.visible, "from past the pine wood's rim its cliff shows")
	assert_false(heath.visible, "but not the one across the island")
	sides.look_from(Vector3(0, -12, 0))
	assert_true(pine.visible and heath.visible, "from under the island they all may")


func test_no_cliff_stands_outside_the_outline_it_is_left_out_by() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var island := world.get_node("Island")
	for land: String in XoriaIslandSides.FACES:
		var hull := XoriaIslandSides.hull(land)
		for kind: String in ["cliff_", "green_", "solid_"]:
			var node := island.find_child(kind + land, true, false) as MeshInstance3D
			if node == null:
				continue
			var points := node.mesh.get_faces()
			var worst := -INF
			# Seen from each side in turn, no point stands out past the outline.
			for k in 60:
				var up := 1.0 - (2.0 * k + 1.0) / 60.0
				var round_ := k * 2.399963
				var way := Vector3(cos(round_) * sqrt(1.0 - up * up), up, sin(round_) * sqrt(1.0 - up * up))
				worst = maxf(worst, _furthest(points, way) - _furthest(hull, way))
			assert_lt(worst, 0.8, "%s%s" % [kind, land])


func _furthest(points: PackedVector3Array, way: Vector3) -> float:
	var most := -INF
	for p in points:
		most = maxf(most, p.dot(way))
	return most
