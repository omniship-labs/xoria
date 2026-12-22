extends GutTest
## Far lands hide their small props; the land the camera is down at keeps them.

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")


func _world() -> XoriaWorld:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	return world


func _visible_small(world: XoriaWorld, land: int) -> int:
	var n := 0
	for inst: GeometryInstance3D in world.detail._small[land]:
		if inst.visible:
			n += 1
	return n


func test_every_land_with_small_props_is_collected() -> void:
	var world := _world()
	assert_gt(world.detail.count(1), 0, "pine wood has ferns and rocks")


func test_only_the_land_in_play_keeps_its_small_props() -> void:
	var world := _world()
	world.detail.enabled = true
	world.detail.set_active(1)
	assert_eq(_visible_small(world, 1), world.detail.count(1))
	for land in world.detail._small:
		if land != 1:
			assert_eq(_visible_small(world, land), 0, "land %d is simple" % land)


func test_switching_land_gives_the_detail_back() -> void:
	var world := _world()
	world.detail.enabled = true
	world.detail.set_active(1)
	world.detail.set_active(4)
	assert_eq(_visible_small(world, 1), 0)
	assert_eq(_visible_small(world, 4), world.detail.count(4))


func test_off_nothing_is_hidden() -> void:
	var world := _world()
	world.detail.enabled = false
	world.detail.set_active(-1)
	for land in world.detail._small:
		assert_eq(_visible_small(world, land), world.detail.count(land))


func test_play_view_keeps_the_land_in_play_and_a_high_view_keeps_none() -> void:
	assert_eq(XoriaLandDetail.land_for(3, true, Vector3(0, 90, 0), Vector3.DOWN), 3)
	assert_eq(XoriaLandDetail.land_for(3, false, Vector3(0, 90, 0), Vector3.DOWN), -1)


func test_big_things_are_never_collected() -> void:
	var world := _world()
	for land in world.detail._small:
		for inst: GeometryInstance3D in world.detail._small[land]:
			var mesh: Mesh = inst.mesh if inst is MeshInstance3D else (inst as MultiMeshInstance3D).multimesh.mesh
			assert_lt(mesh.get_aabb().get_longest_axis_size(), XoriaLandDetail.SMALL * 1.5)
