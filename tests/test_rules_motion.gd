extends GutTest
## How to play in motion: each step's picture plays as a short loop that
## builds up to the finished picture, and stays still under Reduced motion.


func _diagram() -> XoriaRulesDiagram:
	var d := XoriaRulesDiagram.new()
	d.size = Vector2(300, 300)
	add_child_autofree(d)
	return d


func test_parts_build_up_over_the_loop() -> void:
	var d := _diagram()
	d.elapsed = 0.0
	assert_eq(d.progress(1.0, 0.5), 0.0, "not started")
	assert_eq(d.pop(0.3), 0.0, "mark not placed yet")
	d.elapsed = 1.25
	assert_almost_eq(d.progress(1.0, 0.5), 0.5, 0.01, "half way, eased")
	d.elapsed = 2.0
	assert_eq(d.progress(1.0, 0.5), 1.0, "done")
	assert_almost_eq(d.pop(0.3), 1.0, 0.001, "mark settled")


func test_a_placed_mark_overshoots_then_settles() -> void:
	var d := _diagram()
	var most := 0.0
	for i in 40:
		d.elapsed = 0.3 + 0.32 * i / 39.0
		most = maxf(most, d.pop(0.3))
	assert_gt(most, 1.05, "pops a little too big")


func test_the_loop_runs_and_wraps() -> void:
	var d := _diagram()
	d._process(1.0)
	assert_almost_eq(d.elapsed, 1.0, 0.001)
	d._process(XoriaRulesDiagram.LOOP)
	assert_almost_eq(d.elapsed, 1.0, 0.001, "wraps round to play again")


func test_a_new_step_starts_from_the_beginning() -> void:
	var d := _diagram()
	d.elapsed = 3.0
	d.step = 2
	assert_eq(d.elapsed, 0.0)


func test_still_shows_the_finished_picture() -> void:
	var d := _diagram()
	d.still = true
	d.elapsed = 0.0
	assert_eq(d.progress(3.0, 0.6), 1.0)
	assert_eq(d.pop(2.0), 1.0)
	d._process(1.0)
	assert_eq(d.elapsed, 0.0, "no loop")


func test_reduced_motion_setting_stills_how_to_play() -> void:
	var main: Node = preload("res://game/main.tscn").instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = "user://test_rules_motion.cfg"
	add_child_autofree(main)
	main.settings.set_value("reduced_motion", true)
	assert_true(main.screens.rules.diagram().still)
	main.settings.set_value("reduced_motion", false)
	assert_false(main.screens.rules.diagram().still)
	DirAccess.remove_absolute("user://test_rules_motion.cfg")
