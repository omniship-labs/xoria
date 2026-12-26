class_name XoriaMenuScreen
extends Control
## Menu, titled Paused: a small map of the game, who is playing and whose move
## it is, then Resume, Restart, Rules, Settings and Leave game (UX spec, mockup
## "Menu"). Opens from the play view at any time; closing it resumes.

signal resume_pressed
signal restart_pressed
signal rules_pressed
signal settings_pressed
signal leave_pressed
## A game on this device goes on with a friend far away.
signal send_far_pressed

var resume_button: Button
## Hidden in a nearby game: one side can't start it over alone.
var restart_button: Button
var map: XoriaMiniMap
var subtitle: Label


## Scrolls the panel where the screen is too short for it.
var scroll: ScrollContainer
var _panel: PanelContainer
var _col: VBoxContainer
## The buttons: one column, two on a phone stood like a laptop.
var _grid: GridContainer
var _buttons: Array[Button] = []
var _portrait := false
var _short := false


## Phone portrait: the panel fits the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	_portrait = on
	_lay_out()


## A phone stood like a laptop gives the menu its lower half only: the buttons
## go two across.
func set_tabletop(on: bool) -> void:
	_grid.columns = 2 if on else 1
	_lay_out()


## A phone held sideways: a tighter panel, so it fits without scrolling.
func set_short(on: bool) -> void:
	_short = on
	_lay_out()


func _lay_out() -> void:
	var on := _portrait
	var short := _short and not on
	XoriaUI.keep_within(self, _panel, 366.0 if on else 420.0)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 22 if on else 32
		box.content_margin_right = 22 if on else 32
		box.content_margin_top = 16 if short else 30
		box.content_margin_bottom = 16 if short else 30
	_col.add_theme_constant_override("separation", 8 if short else 12)
	_grid.add_theme_constant_override("v_separation", 8 if short else 12)
	for b in _buttons:
		b.custom_minimum_size.y = 48 if short else 52


## Go online: shown for two players on this device.
var send_far_button: Button


func _init() -> void:
	name = "Menu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.55)
	# The panel sits in the middle; where the screen is too short for it (a
	# phone held sideways) it scrolls, by a drag of the finger too.
	scroll = ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	add_child(scroll)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(centre)
	var panel := XoriaUI.glass_panel(28, 30, 32)
	_panel = panel
	panel.custom_minimum_size = Vector2(420, 0)
	centre.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	_col = col
	var head := HBoxContainer.new()
	var t := XoriaUI.title("Paused", 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	map = XoriaMiniMap.new(76)
	head.add_child(map)
	col.add_child(head)
	subtitle = XoriaUI.label("", 15, XoriaPalette.MUTED, 500)
	col.add_child(subtitle)
	resume_button = XoriaUI.button("Resume", true, true, 52)
	resume_button.pressed.connect(func() -> void: resume_pressed.emit())
	var restart := XoriaUI.button("Restart", true, false, 52)
	restart_button = restart
	restart.pressed.connect(func() -> void: restart_pressed.emit())
	var rules := XoriaUI.button("Rules", true, false, 52)
	rules.pressed.connect(func() -> void: rules_pressed.emit())
	var settings := XoriaUI.button("Settings", true, false, 52)
	settings.pressed.connect(func() -> void: settings_pressed.emit())
	send_far_button = XoriaUI.icon_pill(XoriaIcon.GLOBE, "Go online", false, 52)
	send_far_button.focus_mode = Control.FOCUS_ALL
	send_far_button.accessibility_name = "Go online"
	send_far_button.pressed.connect(func() -> void: send_far_pressed.emit())
	var leave := XoriaUI.button("Leave game", true, false, 52)
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	col.add_child(_grid)
	for b in [resume_button, send_far_button, restart, rules, settings, leave]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(b)
		_buttons.append(b)


## Shows the game being paused: its map and whose move it is.
func show_game(session: XoriaGameSession) -> void:
	var b := session.board()
	map.board = b
	var mover := XoriaHud.seat_name(session, session.seat_of(b.to_move))
	restart_button.visible = not session.is_nearby()
	# Only a game between two players on this device can go far away.
	send_far_button.visible = not session.is_nearby() and not session.is_vs_computer()
	if session.is_nearby():
		subtitle.text = "You against %s. %s to move. Leaving keeps the game saved." % [
			session.friend_name, mover]
	elif session.is_vs_computer():
		subtitle.text = "You against %s. %s to move." % [
			XoriaComputerLevels.character_name(session.computer_level), mover]
	else:
		subtitle.text = "Player 1 against Player 2. %s to move." % mover


func on_shown() -> void:
	resume_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		resume_pressed.emit()
		get_viewport().set_input_as_handled()
