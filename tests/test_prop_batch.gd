extends GutTest
## Many copies of one small prop are drawn in one call, in the same places;
## tall props, one-offs and the nodes the game looks up stay as they are.


func _land() -> Node3D:
	var land := Node3D.new()
	land.position = Vector3(10, 0, 5)
	add_child_autofree(land)
	return land


func _add(land: Node3D, mesh: Mesh, at: Vector3, name_: String = "p") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = name_
	land.add_child(mi)
	mi.position = at
	return mi


func test_copies_of_a_small_mesh_become_one_multimesh_in_the_same_places() -> void:
	var land := _land()
	var small := BoxMesh.new()
	small.size = Vector3(0.3, 0.3, 0.3)
	var spots := [Vector3(1, 0.15, 1), Vector3(-2, 0.15, 3), Vector3(0.5, 0.15, -4)]
	for s in spots:
		_add(land, small, s)
	var made := XoriaPropBatch.batch(land)
	assert_eq(made, 1)
	assert_eq(XoriaPropBatch.last_replaced, 3)
	var batches := land.find_children("batch_*", "MultiMeshInstance3D", true, false)
	assert_eq(batches.size(), 1)
	var node := batches[0] as MultiMeshInstance3D
	assert_eq(node.multimesh.instance_count, 3)
	var places := XoriaPropBatch.places_of(node)
	for i in 3:
		assert_eq(places[i].origin, spots[i], "copy %d keeps its place" % i)
	assert_eq(land.find_children("*", "MeshInstance3D", true, false).size(), 0)


func test_a_land_with_an_offset_and_a_turn_keeps_world_places() -> void:
	var land := _land()
	land.rotation.y = 0.6
	var small := BoxMesh.new()
	small.size = Vector3(0.3, 0.3, 0.3)
	var a := _add(land, small, Vector3(1, 0.15, 2))
	var b := _add(land, small, Vector3(-3, 0.15, 1))
	var worlds := [a.global_position, b.global_position]
	XoriaPropBatch.batch(land)
	var node := land.find_children("batch_*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D
	var places := XoriaPropBatch.places_of(node)
	for i in 2:
		var p := node.global_transform * places[i].origin
		assert_almost_eq(p.x, worlds[i].x, 0.001)
		assert_almost_eq(p.z, worlds[i].z, 0.001)


func test_tall_props_one_offs_and_rafts_are_left_alone() -> void:
	var land := _land()
	var small := BoxMesh.new()
	small.size = Vector3(0.3, 0.3, 0.3)
	var tall := BoxMesh.new()
	tall.size = Vector3(0.5, 3.0, 0.5)
	var lone := BoxMesh.new()
	lone.size = Vector3(0.2, 0.2, 0.2)
	_add(land, tall, Vector3(0, 1.5, 0), "tree_a")
	_add(land, tall, Vector3(2, 1.5, 0), "tree_b")
	_add(land, lone, Vector3(1, 0.1, 1), "lone")
	_add(land, small, Vector3(3, 0.15, 0), "raft_0")
	_add(land, small, Vector3(4, 0.15, 0), "raft_1")
	assert_eq(XoriaPropBatch.batch(land), 0, "nothing to batch")
	assert_eq(land.find_children("*", "MeshInstance3D", true, false).size(), 5)


func test_copies_with_different_looks_do_not_share_a_batch() -> void:
	var land := _land()
	var small := BoxMesh.new()
	small.size = Vector3(0.3, 0.3, 0.3)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color.BLUE
	for i in 2:
		_add(land, small, Vector3(i, 0.15, 0)).material_override = red
	for i in 2:
		_add(land, small, Vector3(i, 0.15, 3)).material_override = blue
	assert_eq(XoriaPropBatch.batch(land), 2)
