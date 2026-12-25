extends GutTest
## Where villagers can stand (XoriaWalkMap, issue #54): the baked map matches
## the lands, every land has room for its people, and the real world's
## villagers stand on the ground instead of inside it.

const G = preload("res://game/world/board_geometry.gd")
const R = preload("res://core/rules.gd")

var world: XoriaWorld


func before_all() -> void:
	world = preload("res://game/world/world.tscn").instantiate()
	world.batch_props = false
	add_child(world)


func after_all() -> void:
	world.free()


func _villagers() -> XoriaVillagers:
	var v := XoriaVillagers.new()
	v.world = world
	world.board.add_child(v)
	v.set_process(false)
	autofree(v)
	v.populate(6)
	return v


func test_the_baked_map_matches_the_lands() -> void:
	var baked := XoriaWalkMap.new()
	assert_true(baked.load_baked(), "baked map is there")
	var fresh := XoriaWalkMap.new()
	fresh.build(world)
	var differ := 0
	for i in fresh.stretches.size():
		if (fresh.stretches[i] == 0) != (baked.stretches[i] == 0) \
				or (fresh.stretches[i] != 0 and absf(fresh.heights[i] - baked.heights[i]) > 0.01):
			differ += 1
	assert_lt(differ, 20, "baked walk map is out of date: run tools/world/bake_walk.gd")
	assert_eq(baked.links.size(), fresh.links.size(), "baked links are out of date: run tools/world/bake_walk.gd")


func test_every_land_has_room_for_its_people() -> void:
	var baked := XoriaWalkMap.new()
	baked.load_baked()
	for l in 9:
		var cells := 0
		for i in baked.stretches.size():
			if baked.stretches[i] != 0 and XoriaWalkMap.on_the_board(XoriaWalkMap.middle(i)) \
					and XoriaWalkMap.land_at(XoriaWalkMap.middle(i)) == l:
				cells += 1
		assert_gt(cells * XoriaWalkMap.CELL * XoriaWalkMap.CELL, 10.0, "square metres in land %d" % l)


func test_they_stand_on_the_ground_near_a_field() -> void:
	var v := _villagers()
	for t in 100:
		v.advance(0.1)
	for i in v.brains.size():
		var b = v.brains[i]
		# On the ground, or on the way over a bridge, a jump or a ladder.
		if not b.is_crossing() and not v.is_aboard(i):
			assert_ne(v.walk.stretch_at(b.position), 0, "land %d" % b.land)
		assert_true(v.figures[i].visible)
		# Cliff falls' fields are metres up, and so is whoever stands among them.
		if not b.is_crossing() and v.whereabouts(i) == 2 and XoriaWalkMap.on_the_board(b.position):
			assert_gt(v.figures[i].position.y, 1.0)


func test_they_walk_without_climbing_or_dropping() -> void:
	var v := _villagers()
	var before: Array = v.figures.map(func(f) -> Vector3: return f.position)
	for t in 200:
		v.advance(0.05)
		for i in v.figures.size():
			var step: Vector3 = v.figures[i].position - before[i]
			assert_lt(absf(step.y), 0.3, "land %d" % v.brains[i].land)
			before[i] = v.figures[i].position


func test_sent_off_a_field_they_leap_instead_of_jumping_there_at_once() -> void:
	var v := _villagers()
	var mv := R.move_of(4, 4)
	var c := world.fields.rest_pose(mv).origin
	for i in v.brains.size():
		if v.brains[i].land == 4:
			v.brains[i].position = Vector2(c.x, c.z)
			v.advance(1.0)
			var from: Vector3 = v.figures[i].position
			v.set_chosen(mv)
			v.advance(0.05)
			var far := Vector2(v.brains[i].position.x - from.x, v.brains[i].position.y - from.z).length()
			var moved := Vector2(v.figures[i].position.x - from.x, v.figures[i].position.z - from.z).length()
			assert_gt(far, 1.0)
			assert_lt(moved, far * 0.5, "partway through the leap")
			break


func test_the_open_water_is_mapped_for_swimmers() -> void:
	var baked := XoriaWalkMap.new()
	baked.load_baked()
	var fresh := XoriaWalkMap.new()
	fresh.build(world)
	var cells := PackedInt32Array()
	cells.resize(9)
	var differ := 0
	for i in baked.waters.size():
		differ += int((baked.waters[i] == 0) != (fresh.waters[i] == 0))
		if baked.waters[i] != 0:
			assert_eq(baked.stretches[i], 0, "nobody walks where fish swim")
			cells[maxi(XoriaWalkMap.land_at(XoriaWalkMap.middle(i)), 0)] += 1
	assert_lt(differ, 20, "baked walk map is out of date: run tools/world/bake_walk.gd")
	for l: int in [4, 5, 6, 7, 8]:
		assert_gt(cells[l], 16, "water in land %d" % l)
