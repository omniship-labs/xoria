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
	assert_true(meter.pauses_button.visible)
	main.session.play(R.move_of(4, 4))
	await wait_process_frames(4)
	assert_true(log.spent.has("A mark landing"))
	meter.pauses_pressed.emit()
	assert_eq(main.screens.current, log)
	var counted: int = log.spent["A mark landing"].frames
	await wait_process_frames(3)
	assert_eq(log.spent["A mark landing"].frames, counted, "its own panel doesn't count")
	var copied: Array[String] = []
	main.share.has_plugin = func() -> bool: return false
	main.share.is_web = func() -> bool: return false
	main.share.copy = func(text: String) -> void: copied.append(text)
	log.share_button.pressed.emit()
	assert_eq(copied.size(), 1)
	assert_string_contains(copied[0], "A mark landing | ")
	assert_eq(log.share_button.text, "Copied")
	log.done_button.pressed.emit()
	assert_null(main.screens.current, "back in the game")
	meter.toggle()
	assert_false(log.recording)


func test_a_full_panel_fits_one_screenshot() -> void:
	var log := _log()
	for what in ["Title", "Menus", "Flying", "A mark landing", "Between marks", "Exploring"]:
		for k in 30:
			log.add_frame(16.0, 2.0, what, "", 0.0, 0)
		for k in 2:
			log.add_frame(120.0, 80.0, what, "the end of standing stones", 754.0, 1)
	for tall: bool in [true, false]:
		log.set_portrait(tall)
		log.on_shown()
		await wait_process_frames(2)
		var room := Vector2(393, 700) if tall else Vector2(854, 480)
		var panel: Control = log._holder.get_child(0)
		assert_lte(panel.size.x, room.x, "fits across, tall: %s" % tall)
		assert_lte(panel.size.y, room.y, "fits down, tall: %s" % tall)


