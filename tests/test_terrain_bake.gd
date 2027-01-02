extends GutTest
## The terrain heights baked into assets/art/terrain_heights.res must match the
## lands as they stand; if a land's art changed, run tools/world/bake_terrain.gd.

const WORLD := preload("res://game/world/world.tscn")


func test_baked_heights_match_the_lands() -> void:
	var fresh: XoriaWorld = WORLD.instantiate()
	fresh.use_baked_terrain = false
	fresh.batch_props = false
	add_child_autofree(fresh)
	var baked: XoriaWorld = WORLD.instantiate()
	add_child_autofree(baked)
	assert_true(ResourceLoader.exists(XoriaWorld.BAKED_TERRAIN), "baked map is there")
	var a := fresh.terrain.heights
	var b := baked.terrain.heights
	assert_eq(a.size(), b.size())
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, absf(a[i] - b[i]))
	assert_lt(worst, 0.001, "baked heights are out of date: run tools/world/bake_terrain.gd")


func test_the_baked_room_matches_the_lands() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	world.batch_props = false
	add_child_autofree(world)
	assert_not_null(world.room, "baked room is there")
	var fresh := world.work_out_room()
	assert_eq(fresh.gap_cells, world.room.gap_cells, "the gaps are out of date: run tools/world/bake_terrain.gd")
	var worst := 0.0
	for i in fresh.tops.size():
		worst = maxf(worst, absf(fresh.tops[i] - world.room.tops[i]))
	assert_lt(worst, 0.001, "the room is out of date: run tools/world/bake_terrain.gd")


func test_the_baked_sea_matches_the_cove() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	world.batch_props = false
	add_child_autofree(world)
	assert_not_null(world.sea, "baked sea is there")
	var fresh := XoriaSeaRoom.new()
	fresh.work_out(world)
	assert_eq(fresh.lanes, world.sea.lanes, "the sea is out of date: run tools/world/bake_terrain.gd")
	var worst := 0.0
	for i in fresh.floors.size():
		worst = maxf(worst, absf(fresh.floors[i] - world.sea.floors[i]) + absf(fresh.roofs[i] - world.sea.roofs[i]))
	assert_lt(worst, 0.001, "the sea is out of date: run tools/world/bake_terrain.gd")


func test_a_world_without_a_baked_map_still_works_it_out() -> void:
	var t := XoriaTerrainHeights.new()
	assert_false(t.load_baked("res://no/such/file.res"))


func test_the_baked_rim_matches_the_island() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	world.batch_props = false
	add_child_autofree(world)
	var fresh := world.work_out_rim()
	assert_not_null(world.rim, "baked shape is there")
	for part: String in ["tops", "edge", "rock"]:
		var a: PackedFloat32Array = fresh.get(part)
		var b: PackedFloat32Array = world.rim.get(part)
		assert_eq(a.size(), b.size())
		var worst := 0.0
		for i in a.size():
			worst = maxf(worst, absf(a[i] - b[i]))
		assert_lt(worst, 0.001, "the rim's %s are out of date: run tools/world/bake_terrain.gd" % part)
