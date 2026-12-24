extends GutTest
## Villagers (issue #50, feature 14), they live in their
## own land, come round a new mark and cheer, cheer when their land is won,
## never stand on a field being chosen or a marked field, and never stand in
## front of a mark in the play view.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")


func _villagers(per_land: int = 6) -> XoriaVillagers:
	var v := XoriaVillagers.new()
	add_child_autofree(v)
	v.populate(per_land)
	return v


func run(v: XoriaVillagers, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		v.advance(0.1)
		t += 0.1


func in_land(l: int, p: Vector2) -> bool:
	var c := G.land_center(l)
	return absf(p.x - c.x) <= G.LAND_SIZE * 0.5 and absf(p.y - c.z) <= G.LAND_SIZE * 0.5


func test_every_land_has_its_own_people_who_stay_in_it() -> void:
	var v := _villagers()
	assert_eq(v.brains.size(), 54)
	assert_eq(v.figures.size(), 54)
	run(v, 30.0)
	for b in v.brains:
		assert_true(in_land(b.land, b.position), "land %d" % b.land)


func test_phones_stay_under_the_cap() -> void:
	var v := _villagers(XoriaVillagers.PER_LAND_PHONE)
	assert_lte(v.brains.size(), 40)


func test_the_same_people_every_time() -> void:
	var a := _villagers()
	var b := _villagers()
	for i in a.brains.size():
		assert_eq(a.brains[i].position, b.brains[i].position)


func test_they_walk_about() -> void:
	var v := _villagers()
	var before: Array = v.brains.map(func(b) -> Vector2: return b.position)
	run(v, 10.0)
	var moved := 0
	for i in v.brains.size():
		if v.brains[i].position.distance_to(before[i]) > 0.5:
			moved += 1
	assert_gt(moved, 20)


func test_nobody_stands_on_a_field_being_chosen() -> void:
	var v := _villagers()
	for b in v.brains:
		if b.land == 4:
			# Put someone right on the middle field.
			b.position = Vector2(G.field_center(R.move_of(4, 4)).x, G.field_center(R.move_of(4, 4)).z)
			break
	var mv := R.move_of(4, 4)
	v.set_chosen(mv)
	for t in 50:
		for b in v.brains:
			assert_false(_on_field(b.position, mv), "stepped off at once")
		v.advance(0.1)


func _on_field(p: Vector2, mv: int) -> bool:
	var c := G.field_center(mv)
	return absf(p.x - c.x) <= G.FIELD_SIZE * 0.5 and absf(p.y - c.z) <= G.FIELD_SIZE * 0.5


func test_a_new_mark_draws_a_small_crowd_that_cheers() -> void:
	var v := _villagers()
	var mv := R.move_of(2, 4)
	v.on_mark(mv)
	var coming := v.brains.filter(func(b) -> bool:
		return b.state == XoriaVillagerBrain.State.GATHER)
	assert_eq(coming.size(), XoriaVillagers.GATHERERS)
	for b in coming:
		assert_eq(b.land, 2, "only that land's people")
		var c := G.field_center(mv)
		assert_lte(b.target.y, c.z + 0.001, "they stand round the back and sides, not in front")
	var cheered := false
	for t in 200:
		v.advance(0.1)
		for b in coming:
			cheered = cheered or b.state == XoriaVillagerBrain.State.CHEER
	assert_true(cheered, "and cheer once there")


func test_nobody_hides_a_mark_or_stands_on_one() -> void:
	var v := _villagers()
	var marked := [R.move_of(0, 0), R.move_of(0, 4), R.move_of(4, 4), R.move_of(7, 1), R.move_of(8, 8)]
	for mv in marked:
		v.on_mark(mv)
	for t in 300:
		v.advance(0.1)
		for b in v.brains:
			for mv in marked:
				var c := G.field_center(mv)
				var d: Vector2 = b.position - Vector2(c.x, c.z)
				var half := G.FIELD_SIZE * 0.5
				assert_false(absf(d.x) <= half and absf(d.y) <= half, "on a marked field")
				assert_false(absf(d.x) <= half and d.y > 0.0 and d.y <= half + 2.0,
					"in front of a mark in the play view")


func test_a_won_land_cheers() -> void:
	var v := _villagers()
	v.on_land_won(6)
	for b in v.brains:
		if b.land == 6:
			assert_eq(b.state, XoriaVillagerBrain.State.CHEER)
			assert_gte(b.hop(), 0.0)


func test_reduced_motion_calms_them() -> void:
	var v := _villagers()
	v.reduced_motion = true
	v.on_land_won(1)
	for b in v.brains:
		if b.land == 1:
			b.timer = 0.3
			assert_eq(b.hop(), 0.0, "no hopping")
			assert_lt(b.speed(), XoriaVillagerBrain.WALK)


func test_a_new_game_lets_them_back_onto_the_fields() -> void:
	var v := _villagers()
	v.on_mark(R.move_of(3, 3))
	assert_false(v.is_free(3, Vector2(G.field_center(R.move_of(3, 3)).x, G.field_center(R.move_of(3, 3)).z)))
	v.sync(XoriaBoard.new_game())
	assert_true(v.is_free(3, Vector2(G.field_center(R.move_of(3, 3)).x, G.field_center(R.move_of(3, 3)).z)))


func test_the_game_wires_them_up() -> void:
	var main: Node = load("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = "user://test_villagers.cfg"
	add_child_autofree(main)
	await wait_process_frames(2)
	assert_gt(main.villagers.brains.size(), 0)
	assert_eq(main.villagers.get_parent(), main.world.board, "in board space")
	main.start_game(0)
	var mv: int = main.session.board().legal_moves()[0]
	main.play_view.set_preview(mv)
	assert_eq(main.villagers.chosen, mv)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_villagers.cfg"))


func test_a_mark_moves_only_the_people_of_its_own_land() -> void:
	var v := _villagers()
	var before: Array = v.brains.map(func(b) -> Vector2: return b.position)
	v.on_mark(R.move_of(3, 4))
	for i in v.brains.size():
		if v.brains[i].land != 3:
			assert_eq(v.brains[i].position, before[i], "land %d" % v.brains[i].land)
		else:
			assert_true(v.is_free(3, v.brains[i].position), "nobody left on the mark")


## Late in a game most of a land is under marks. Looking for free ground there is
## a pass over what is left of it, never a search that grows with the marks.
func test_free_ground_is_kept_up_with_the_marks() -> void:
	var v := _villagers(1)
	for field in 9:
		v.on_mark(R.move_of(3, field))
		var kept: PackedVector2Array = v._open_ground(3)
		for p in kept:
			assert_true(v.is_free(3, p))
		v._forget_ground()
		assert_eq(v._open_ground(3), kept, "the same as worked out afresh, %d marks" % (field + 1))
	var c := G.land_center(3)
	var middle := Vector2(c.x, c.z)
	var nearest := v.nearest_free(3, middle)
	for p in v._open_ground(3):
		assert_gte(p.distance_to(middle), nearest.distance_to(middle))
	v.clear_marks()
	assert_true(v.is_free(3, middle), "all of it free again")
