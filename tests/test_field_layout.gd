extends GutTest
## Fields where the land puts them (issues #185 and #203): any spot, height,
## tilt or shape, read from the land's field empties, and picked where drawn.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const P = preload("res://game/world/field_picker.gd")
const WORLD := preload("res://game/world/world.tscn")


func test_grey_layout_is_the_grid() -> void:
	var l := XoriaFieldLayout.new()
	for mv in 81:
		assert_eq(l.center(mv), G.field_center(mv))
		assert_false(l.is_round(mv))


func test_picking_the_grid_matches_the_old_picker() -> void:
	var l := XoriaFieldLayout.new()
	var board := Transform3D(Basis().rotated(Vector3.UP, 0.7).scaled(Vector3.ONE * 0.02), Vector3(1.2, 0.75, -0.4))
	for mv in 81:
		var c := G.field_center(mv) + Vector3(0.7, 0, -1.1)
		var origin := c + Vector3(-6, 20, 11)
		var dir := (c - origin).normalized()
		assert_eq(l.pick_ray(origin, dir), G.move_at_point(c))
		var w_origin := board * origin
		var w_dir := (board * c - w_origin).normalized()
		assert_eq(P.pick(w_origin, w_dir, board, l), P.pick(w_origin, w_dir, board), "same as the grid picker")


## A land scene with field empties as a land from Blender has them.
func _land(fields: Array) -> Node3D:
	var root := Node3D.new()
	for i in fields.size():
		var m := Node3D.new()
		m.name = "field_%d" % i
		var f: Dictionary = fields[i]
		m.transform = f.get("transform", Transform3D(Basis(), Vector3((i % 3 - 1) * 4.0, 0, (i / 3 - 1) * 4.0)))
		if f.has("extras"):
			m.set_meta("extras", f["extras"])
		root.add_child(m)
	return root


func test_field_height_extra_raises_the_field() -> void:
	var fields := []
	for i in 9:
		fields.append({"extras": {"field_height": 1.0 + i}})
	var node := _land(fields)
	var l := XoriaFieldLayout.new()
	l.read_land(2, node, Transform3D(Basis(), G.land_center(2)))
	for i in 9:
		var mv := R.move_of(2, i)
		assert_almost_eq(l.center(mv).y, 1.0 + i, 0.001)
		assert_almost_eq(l.center(mv).x, G.field_center(mv).x, 0.001)
	assert_almost_eq(l.land_top(2), 9.0, 0.001)
	assert_eq(l.land_top(0), 0.0, "other lands untouched")
	node.free()


func test_field_offset_is_in_blender_axes() -> void:
	var fields := []
	for i in 9:
		fields.append({})
	fields[0] = {"extras": {"field_offset": [0.5, 0.25]}}
	fields[1] = {"extras": {"field_offset": [-0.5, 0.0, 0.3]}}
	var node := _land(fields)
	var l := XoriaFieldLayout.new()
	l.read_land(4, node, Transform3D.IDENTITY)
	assert_almost_eq(l.center(R.move_of(4, 0)), Vector3(-3.5, 0, -4.25), Vector3.ONE * 0.001, "east and north")
	assert_almost_eq(l.center(R.move_of(4, 1)), Vector3(-0.5, 0.3, -4), Vector3.ONE * 0.001, "up")
	node.free()


func test_round_fields_and_gaps() -> void:
	# A shrunk land: round 1.4 m fields 3 m apart with gaps between them.
	var fields := []
	for i in 9:
		var p := Vector3((i % 3 - 1) * 3.0, 0, (i / 3 - 1) * 3.0)
		fields.append({"transform": Transform3D(Basis(), p), "extras": {"field_radius": 1.4}})
	var node := _land(fields)
	var l := XoriaFieldLayout.new()
	l.read_land(4, node, Transform3D.IDENTITY)
	assert_true(l.is_round(R.move_of(4, 0)))
	assert_almost_eq(l.reach(R.move_of(4, 0)), 1.4, 0.001)
	for i in 9:
		var c := l.center(R.move_of(4, i))
		assert_eq(l.pick_ray(c + Vector3(0, 30, 0), Vector3.DOWN), R.move_of(4, i))
		# Just outside the round edge, on the land's outer side, but within
		# the slack: still that field.
		if i % 3 != 1:
			var out := -1.6 if i % 3 == 0 else 1.6
			assert_eq(l.pick_ray(c + Vector3(out, 30, 0), Vector3.DOWN), R.move_of(4, i))
	# The middle of a gap between four round fields picks nothing.
	assert_eq(l.pick_ray(Vector3(1.5, 30, 1.5), Vector3.DOWN), -1)
	node.free()


func test_a_raised_field_is_picked_on_its_top() -> void:
	var fields := []
	for i in 9:
		fields.append({})
	fields[4] = {"extras": {"field_height": 6.0}}
	var node := _land(fields)
	var l := XoriaFieldLayout.new()
	l.read_land(4, node, Transform3D.IDENTITY)
	var top := l.center(R.move_of(4, 4))
	# From the 30 degree play view, south of the land and high up.
	var origin := top + Vector3(0, 30, 30 * tan(deg_to_rad(30)))
	var dir := (top + Vector3(0.5, 0, 0.5) - origin).normalized()
	assert_eq(l.pick_ray(origin, dir), R.move_of(4, 4), "the pillar top, not the ground behind it")
	assert_ne(G.move_at_point(origin + dir * (-origin.y / dir.y)), R.move_of(4, 4),
		"the ground picker would have missed it")
	node.free()


func test_a_tilted_field() -> void:
	var fields := []
	for i in 9:
		fields.append({})
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(30))
	fields[5] = {"transform": Transform3D(tilt, Vector3(4, 1, 0))}
	var node := _land(fields)
	var l := XoriaFieldLayout.new()
	l.read_land(4, node, Transform3D.IDENTITY)
	var pose := l.pose(R.move_of(4, 5))
	assert_almost_eq(pose.basis.y.angle_to(Vector3.UP), deg_to_rad(30), 0.001)
	var on_slope := pose * Vector3(0, 0, 1.5)
	assert_eq(l.pick_ray(on_slope + Vector3(0, 20, 0), Vector3.DOWN), R.move_of(4, 5))
	node.free()


func test_world_reads_cliff_falls_stacks() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var land := 2
	var heights := []
	for f in 9:
		heights.append(world.fields.center(R.move_of(land, f)).y)
	assert_gt(heights.max(), 2.0, "cliff falls fields stand on their stacks")
	assert_almost_eq(world.land_field_top(land), heights.max(), 0.001)
	assert_eq(world.field_world_position(R.move_of(land, 1)),
		world.board.global_transform * world.fields.center(R.move_of(land, 1)))
	# every land is painted now: a low land's top is its highest field, not a stack
	assert_lt(world.land_field_top(8), 1.0, "the standing stones' slabs lie low")


func test_marks_sit_on_the_field_top() -> void:
	var l := XoriaFieldLayout.new()
	var mv := R.move_of(4, 4)
	l.set_field(mv, Transform3D(Basis(), Vector3(0.3, 4.5, -0.2)))
	var marks := XoriaMarks.new()
	marks.layout = l
	add_child_autofree(marks)
	assert_eq(marks.place(mv, R.CROSS).position, Vector3(0.3, 4.5, -0.2))
