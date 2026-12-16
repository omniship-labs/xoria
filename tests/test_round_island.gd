extends GutTest
## The round island (issue #197; decision, 16 Dec): every land is trimmed to
## one circle round the board, and each outer land is filled out to it with
## its own ground and props.

const WORLD := preload("res://game/world/world.tscn")


func _world() -> XoriaWorld:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	return world


func test_no_land_reaches_past_the_rim() -> void:
	var world := _world()
	var lands := world.lands
	var worst := 0.0
	for mi: MeshInstance3D in lands.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.visible or mi.name.begins_with("Signals"):
			continue
		var xf := world.global_transform.affine_inverse() * mi.global_transform
		for v in mi.mesh.get_faces():
			var w := xf * v
			worst = maxf(worst, Vector2(w.x, w.z).length())
	# A tree standing near the rim may hang its crown a little over it.
	assert_lt(worst, XoriaRoundIsland.RADIUS + 0.8, "every land stops at the island's rim")


func test_each_outer_land_is_filled_out_to_the_rim() -> void:
	var world := _world()
	for land in [0, 1, 2, 3, 5, 6, 7, 8]:
		var node := world.lands.get_node("Land%d" % land) as Node3D
		var far := 0.0
		for mi: MeshInstance3D in node.find_children("fill__*", "MeshInstance3D", true, false):
			for v in mi.mesh.get_faces():
				var w: Vector3 = node.position + mi.transform * v
				far = maxf(far, Vector2(w.x, w.z).length())
		assert_gt(far, XoriaRoundIsland.RADIUS - 0.5, "land %d reaches the rim" % land)


func test_squeezing_moves_points_onto_the_circle() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(10, 1, 10)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = Vector3(26, 0, 0)
	var land := Node3D.new()
	land.add_child(mi)
	XoriaRoundIsland.trim(land, Vector3.ZERO)
	for v in mi.mesh.get_faces():
		var w := mi.transform * v
		assert_lt(Vector2(w.x, w.z).length(), XoriaRoundIsland.RADIUS + 0.001)
	land.free()


func test_a_small_prop_past_the_rim_goes() -> void:
	var box := BoxMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = Vector3(28.9, 0, 0)
	var land := Node3D.new()
	land.add_child(mi)
	XoriaRoundIsland.trim(land, Vector3.ZERO)
	assert_eq(land.get_child_count(), 0)
	land.free()
