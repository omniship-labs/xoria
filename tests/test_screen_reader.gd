extends GutTest
## Screen readers: every control says what it is, and the play view reads out
## each move and whose turn it is.

var main: Node


func before_each() -> void:
	main = preload("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)


func _spoken_name(c: Control) -> String:
	if not c.accessibility_name.is_empty():
		return c.accessibility_name
	if c is Button and not (c as Button).text.strip_edges().is_empty():
		return (c as Button).text
	if c is XoriaSwitch:
		return c.tooltip_text
	return ""


func _nameless(c: Node, out: Array[String]) -> void:
	if c is CanvasItem and not (c as CanvasItem).is_visible_in_tree():
		return
	if c is BaseButton or c is XoriaSwitch or c is Slider or c is LineEdit:
		if _spoken_name(c).is_empty():
			out.append("%s (%s)" % [c.get_class(), c.get_path()])
		return
	for ch in c.get_children():
		_nameless(ch, out)


func _check_every_screen(portrait: bool) -> Array[String]:
	var sc: XoriaScreens = main.screens
	sc.set_portrait(portrait)
	var out: Array[String] = []
	for s in sc.all_screens() + [sc.hud]:
		s.visible = true
		_nameless(s, out)
		if s == sc.settings:
			for h in sc.settings.section_buttons:
				sc.settings.open(h)
				_nameless(s, out)
			sc.settings.open("")
		if s == sc.new_game:
			sc.new_game.set_vs_computer(true)
			sc.new_game.open_rules_sheet()
			_nameless(s, out)
			sc.new_game.close_rules_sheet()
		s.visible = false
	return out


func test_every_control_has_a_name_on_wide_screens() -> void:
	assert_eq(_check_every_screen(false), [] as Array[String])


func test_every_control_has_a_name_on_phones() -> void:
	assert_eq(_check_every_screen(true), [] as Array[String])


func test_icon_buttons_say_what_they_do() -> void:
	var hud: XoriaHud = main.screens.hud
	assert_eq(hud.menu_button.accessibility_name, "Menu")
	assert_eq(hud.moves_button.accessibility_name, "Moves so far")
	assert_eq(hud.undo_button.accessibility_name, "Undo", "the word is read even when a phone hides it")


func test_each_move_is_read_out() -> void:
	main.start_game(0)
	var hud: XoriaHud = main.screens.hud
	assert_eq(hud.announcer.accessibility_live, AccessibilityServer.LIVE_POLITE)
	assert_eq(hud.announcer.text, "Player 1 to move, anywhere.")
	main.session.play(40) # middle land, middle field
	hud.refresh(main.session, false)
	assert_eq(hud.announcer.text, "Player 1 played middle land, middle. Player 2 to move, in the middle land.")
