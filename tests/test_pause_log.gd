extends GutTest
## The recorder that finds the pauses in real play (issue #71).

const P := preload("res://game/ui/pause_log.gd")
const R := preload("res://core/rules.gd")


func _log() -> XoriaPauseLog:
	var log := P.new()
	add_child_autofree(log)
	return log


func _main() -> Node:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_pause_log.cfg"
	add_child_autofree(main)
	await wait_until(func() -> bool: return not main.get_viewport().disable_3d and main.boot_cover == null, 15)
	return main


func test_a_long_frame_among_short_ones_is_a_pause() -> void:
	var log := _log()
	for i in 20:
		log.add_frame(20.0, 2.0, "Between marks", "", i * 0.02, 0)
	log.add_frame(90.0, 70.0, "A mark landing", "a mark, jungle falls", 62.0, 0)
	assert_eq(log.pauses.size(), 1)
	assert_eq(log.spent["Between marks"].pauses, 0)
	assert_eq(log.spent["A mark landing"].pauses, 1)
	assert_eq(P.pause_rows(log.pauses)[1], ["After a mark, jungle falls", "1:02", "90 ms", "70 ms"])
	assert_eq(P.spent_rows(log.spent)[1], ["A mark landing", "90.0 ms", "90 ms", "1"], "the longest first")


func test_a_slow_device_is_not_one_long_pause() -> void:
	var log := _log()
	for i in 30:
		log.add_frame(60.0, 2.0, "Between marks", "", 0.0, 0)
	assert_eq(log.pauses.size(), 0)
	assert_eq(P.pause_rows(log.pauses), [["No pauses so far"]])


func test_only_the_longest_are_kept() -> void:
	var log := _log()
	for i in 20:
		for k in 30:
			log.add_frame(16.0, 2.0, "Flying", "", 0.0, 0)
		log.add_frame(100.0 + i, 2.0, "Flying", "", 0.0, int(i == 19))
	assert_eq(log.pauses.size(), P.KEPT)
	assert_eq(log.pauses[0].ms, 119.0)
	assert_eq(log.spent["Flying"].pauses, 20)
	assert_string_ends_with(P.pause_rows(log.pauses)[1][0], "*", "a shader was made then")


func test_it_records_while_the_meter_shows() -> void:
	var main := await _main()
	var meter: XoriaFrameMeter = main.screens.frame_meter
	var log: XoriaPauseLog = main.screens.pause_log
	assert_false(log.recording, "nothing runs until asked")
	assert_false(log.is_processing())
	main.start_game(0, {})
	main.play_view.finish_now()
	main.rig.skip_flight()
	meter.toggle()
	assert_true(log.recording)
	main.session.play(R.move_of(4, 4))
	await wait_process_frames(4)
	assert_true(log.spent.has("A mark landing"))
	assert_eq(log.watched(), "0:00")
	await wait_until(main.can_check_performance, 10)
	main.rig.flights_enabled = false
	main.rig.skip_flight()
	main.start_performance_check()
	assert_true(main.screens.performance_check.running)
	await wait_process_frames(2)
	var counted := log.spent.duplicate(true)
	await wait_process_frames(3)
	assert_eq(log.spent, counted, "the performance check doesn't count as play")
	main.screens.performance_check.stop()
	await wait_until(func() -> bool: return not main.screens.performance_check.running, 10)
	meter.toggle()
	assert_false(log.recording)
