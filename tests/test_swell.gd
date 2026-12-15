extends GutTest
## Fields that ride the swell (issue #55): rafts, marks and taps move together.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")


func test_still_fields_do_not_move() -> void:
	assert_eq(XoriaSwell.motion(Vector3(4, 0, 4), 3.0, 0.0), Transform3D.IDENTITY)
	var l := XoriaFieldLayout.new()
	l.swell_time = 12.3
	for mv in 81:
		assert_eq(l.center(mv), G.field_center(mv))
	assert_false(l.has_swell())


func test_a_field_rises_and_rocks_within_its_amplitude() -> void:
	var l := XoriaFieldLayout.new()
	var mv := R.move_of(5, 4)
	l.set_swell(mv, 0.2)
	var rest := l.rest_pose(mv).origin
	var top := 0.0
	var moved := false
	for i in 200:
		l.swell_time = i * 0.05
		var c := l.center(mv)
		top = maxf(top, absf(c.y - rest.y))
		assert_lt(Vector2(c.x - rest.x, c.z - rest.z).length(), 0.001, "rises in place, no drift")
		assert_lt(l.pose(mv).basis.y.angle_to(Vector3.UP), deg_to_rad(15), "a gentle rock")
		moved = moved or l.pose(mv).basis.y.angle_to(Vector3.UP) > 0.01
	assert_gt(top, 0.1, "it does rise")
	assert_lt(top, 0.2001, "never past its amplitude")
	assert_true(moved, "it does rock")


func test_taps_follow_a_riding_field() -> void:
	var l := XoriaFieldLayout.new()
	var mv := R.move_of(5, 2)
	l.set_swell(mv, 0.3)
	for i in 20:
		l.swell_time = i * 0.37
		var c := l.center(mv)
		var origin := c + Vector3(0, 25, 14)
		assert_eq(l.pick_ray(origin, (c - origin).normalized()), mv)


func test_marks_ride_with_their_field() -> void:
	var l := XoriaFieldLayout.new()
	var mv := R.move_of(5, 0)
	l.set_swell(mv, 0.25)
	var marks := XoriaMarks.new()
	marks.layout = l
	add_child_autofree(marks)
	var m := marks.place(mv, R.CROSS)
	l.swell_time = 2.2
	marks._process(0.016)
	assert_almost_eq(m.position, l.center(mv), Vector3.ONE * 0.0001)
	m.set_meta("held", true)
	l.swell_time = 4.0
	marks._process(0.016)
	assert_ne(m.position, l.center(mv), "a held mark is left alone")


func test_fields_on_rafts_ride_by_default() -> void:
	var land := Node3D.new()
	for f in 9:
		var parent: Node3D = land
		if f < 3:
			var raft := Node3D.new()
			raft.name = "raft_%d" % f
			raft.position = Vector3((f % 3 - 1) * 4.0, 0, -4)
			land.add_child(raft)
			parent = raft
		var e := Node3D.new()
		e.name = "field_%d" % f
		if f >= 3:
			e.position = Vector3((f % 3 - 1) * 4.0, 0, (f / 3 - 1) * 4.0)
		if f == 2:
			e.set_meta("extras", {"field_swell": 0.0})
		parent.add_child(e)
	var l := XoriaFieldLayout.new()
	l.read_land(5, land, Transform3D(Basis(), G.land_center(5)))
	assert_almost_eq(l.swell(R.move_of(5, 0)), XoriaSwell.RAFT_AMPLITUDE, 0.0001)
	assert_eq(l.swell(R.move_of(5, 2)), 0.0, "field_swell 0 holds a raft still")
	assert_eq(l.swell(R.move_of(5, 4)), 0.0, "fields on land stay still")
	assert_almost_eq(l.rest_pose(R.move_of(5, 1)).origin, G.field_center(R.move_of(5, 1)), Vector3.ONE * 0.001)
	land.free()


func test_the_shader_include_has_the_same_waves() -> void:
	var src := FileAccess.get_file_as_string("res://game/world/swell.gdshaderinc")
	for w in XoriaSwell.WAVES:
		var term := "%s * sin(%s * p.x + %s * p.y + %s * t + %s)" % [_n(w[0]), _n(w[1]), _n(w[2]), _n(w[3]), _n(w[4])]
		assert_string_contains(src, term)


func _n(v: float) -> String:
	return "%.1f" % v if is_equal_approx(v, roundf(v)) else str(v)


func test_the_world_moves_a_raft_with_its_field() -> void:
	var world: XoriaWorld = preload("res://game/world/world.tscn").instantiate()
	add_child_autofree(world)
	var land := Node3D.new()
	land.name = "Cove"
	land.position = G.land_center(7)
	var raft := Node3D.new()
	raft.name = "raft_4"
	land.add_child(raft)
	var e := Node3D.new()
	e.name = "field_4"
	raft.add_child(e)
	world.lands.add_child(land)
	world.fields.read_land(7, land, world.lands.transform * land.transform)
	world._find_rafts(7, land)
	var mv := R.move_of(7, 4)
	world._process(1.7)
	var raft_in_board := world.lands.transform * land.transform * raft.transform
	assert_almost_eq(raft_in_board.origin, world.fields.center(mv), Vector3.ONE * 0.0001)
	assert_ne(world.fields.center(mv), world.fields.rest_pose(mv).origin, "it moved")
