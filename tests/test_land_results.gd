extends GutTest
## Winning or tying a land (issue #18) and undo after a land win (feature 11).

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")

var main: Node
var view: XoriaPlayView
var session: XoriaGameSession


func before_each() -> void:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	add_child_autofree(main)
	view = main.get_node("PlayView")
	session = main.session
	main.get_node("CameraRig").flights_enabled = false


func test_land_win_locks_input_for_its_animation_only() -> void:
	# Use a direct sequence: cross takes land 4's column 1-4-7.
	var seq := [R.move_of(4, 1), R.move_of(1, 4), R.move_of(4, 4), R.move_of(4, 0),
		R.move_of(0, 3), R.move_of(3, 4), R.move_of(4, 7)]
	var closed: Array[int] = [] # lambdas capture by value, so collect in an array
	session.land_closed.connect(func(l, _o, _li, _b) -> void: closed.append(l))
	for mv in seq:
		await wait_until(func() -> bool: return not view.locked, 5.0)
		assert_true(session.play(mv), "move %d" % mv)
	assert_eq(closed, [4] as Array[int])
	assert_eq(session.board().land_owner[4], R.CROSS)
	assert_true(view.locked, "input locked while the land win plays")
	assert_not_null(view.land_results.great_mark(4))
	await wait_seconds(XoriaLandResults.WIN_SECONDS + 0.2)
	assert_false(view.locked, "and no longer than the animation")


func test_undo_after_a_land_win_restores_the_land() -> void:
	var seq := [R.move_of(4, 1), R.move_of(1, 4), R.move_of(4, 4), R.move_of(4, 0),
		R.move_of(0, 3), R.move_of(3, 4), R.move_of(4, 7)]
	for mv in seq:
		session.play(mv)
		view.release_hold()
	assert_not_null(view.land_results.great_mark(4))
	session.undo()
	assert_null(view.land_results.great_mark(4), "the great mark is gone")
	assert_eq(view.world.get_land_state(4).z, 0.0, "the land's tint is gone")
	for f in [0, 1, 4]:
		var m := view.marks.mark_at(R.move_of(4, f))
		assert_not_null(m)
		assert_true(m.visible, "small mark on field %d is back" % f)
	assert_false(view.marks.has_mark(R.move_of(4, 7)))
