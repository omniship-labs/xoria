extends GutTest
## The connection log: what it says, that it stays short, and that it gives
## away no whole code.


func before_each() -> void:
	XoriaNetLog.clear()


func test_a_message_in_a_few_words() -> void:
	assert_eq(XoriaNetLog.brief({"t": "move", "game": "abcdef12", "n": 4, "move": 3}), "move game abc… n=4")


func test_it_keeps_the_newest_lines() -> void:
	for i in XoriaNetLog.MAX_LINES + 5:
		XoriaNetLog.add("line %d" % i)
	assert_eq(XoriaNetLog.lines().size(), XoriaNetLog.MAX_LINES)
	assert_string_contains(XoriaNetLog.text(), "line %d" % (XoriaNetLog.MAX_LINES + 4))


func test_the_panel_shows_where_things_stand_then_the_newest_first() -> void:
	var panel := XoriaConnectionLogPanel.new()
	add_child_autofree(panel)
	panel.status = func() -> String: return "one game"
	XoriaNetLog.add("first")
	XoriaNetLog.add("second")
	panel.open()
	assert_true(panel.visible)
	assert_true(panel.words.text.begins_with("one game"))
	assert_lt(panel.words.text.find("second"), panel.words.text.find("first"))
	watch_signals(panel)
	panel.share_button.pressed.emit()
	assert_signal_emitted(panel, "share_pressed")
	panel.close_button.pressed.emit()
	assert_false(panel.visible)
