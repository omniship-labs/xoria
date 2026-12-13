extends GutTest
## Grey marks (issue #17): built from pieces with a colour seam, and placed
## where the rules say.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")


func test_marks_are_pieces_with_a_seam_and_glow() -> void:
	for player in [R.CROSS, R.RING]:
		var m := XoriaMarks.build(player)
		var pieces := 0
		for c in m.get_children():
			if c.name.begins_with("piece_"):
				pieces += 1
		assert_gt(pieces, 3)
		assert_not_null(m.get_node_or_null("seam"))
		assert_not_null(m.get_node_or_null("glow"))
		m.free()


func test_ghost_has_no_seam() -> void:
	var g := XoriaMarks.build(R.RING, true)
	assert_null(g.get_node_or_null("seam"))
	g.free()


func test_place_and_sync() -> void:
	var marks := XoriaMarks.new()
	add_child_autofree(marks)
	var rec := XoriaRecord.new_game()
	for mv in [R.move_of(4, 4), R.move_of(4, 0), R.move_of(0, 4)]:
		rec.play(mv)
	marks.sync_to(rec.board())
	assert_eq(marks.count(), 3)
	assert_eq(marks.mark_at(R.move_of(4, 0)).get_meta("player"), R.RING)
	assert_eq(marks.mark_at(R.move_of(0, 4)).position, G.field_center(R.move_of(0, 4)))
	rec.undo()
	marks.sync_to(rec.board())
	assert_eq(marks.count(), 2)
	assert_false(marks.has_mark(R.move_of(0, 4)))


func test_rise_settles_pieces_at_rest() -> void:
	var marks := XoriaMarks.new()
	add_child_autofree(marks)
	var m := marks.place(R.move_of(2, 2), R.CROSS, true)
	var piece := m.get_node("piece_0") as Node3D
	assert_lt(piece.position.y, -0.1, "starts below the ground")
	await wait_seconds(XoriaMarks.RISE_SECONDS + 0.3)
	assert_almost_eq(piece.position.y, 0.0, 0.001, "and settles on it")
