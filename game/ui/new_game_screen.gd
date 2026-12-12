class_name XoriaNewGameScreen
extends Control
## New game: who you're playing, who starts and the rule toggles (UX spec,
## mockup "New game"). Play mode 1 offers two players on this device; the
## computer (play mode 2), a friend nearby (play mode 4) and the rule toggles
## (issue #9) show but wait. The computer's levels show with play mode 2.

signal start_pressed(first_seat: int)
signal back_pressed

const RULES := [
	["Most boards wins", "On a draw, whoever won more lands wins"],
	["Open won boards", "A won land stays open until it is full"],
	["Swap rule", "After the first cross, the other player may swap sides"],
]

## 0 or 1 for that player, or -1 to toss a coin.
var _first_seat := 0
var _seat_buttons: Array[Button] = []
var start_button: Button
var back_button: Button
var _centre: CenterContainer
var _scroll: ScrollContainer
var _scroll_box: MarginContainer
var _panel: PanelContainer
var _who: PanelContainer
var _grid: GridContainer
var _title: Label
var _portrait := false
var _seats: PanelContainer
var _buttons: HBoxContainer
var _col: VBoxContainer
## On a phone, Back and Start sit pinned in this bar at the bottom.
var _pin: MarginContainer


func _init() -> void:
	name = "NewGame"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.55)

	var back_icon := XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_icon.position = Vector2(28, 24)
	back_icon.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_icon)

	var centre := CenterContainer.new()
	_centre = centre
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	# On a phone in portrait the panel moves into a full-height scroll.
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 80
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.visible = false
	add_child(_scroll)
	_scroll_box = MarginContainer.new()
	_scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "bottom"]:
		_scroll_box.add_theme_constant_override("margin_" + side, 12)
	_scroll.add_child(_scroll_box)
	var panel := XoriaUI.glass_panel(28, 30, 36)
	_panel = panel
	panel.custom_minimum_size = Vector2(820, 0)
	centre.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	_col = col
	_title = XoriaUI.title("New game", 44)
	col.add_child(_title)
	col.add_child(_gap(6))

	col.add_child(XoriaUI.section("Who are you playing"))
	var who := XoriaUI.segmented(["Two players on this device", "The computer", "A friend nearby"])
	_who = who
	var who_segments: Array = who.get_meta("segments")
	who_segments[1].disabled = true
	who_segments[1].tooltip_text = "Comes with play mode 2"
	who_segments[2].disabled = true
	who_segments[2].tooltip_text = "Comes with nearby play"
	col.add_child(who)
	col.add_child(_gap(8))

	col.add_child(XoriaUI.section("Who starts"))
	var seats := XoriaUI.segmented(["Player 1", "Player 2", "Toss a coin"])
	_seats = seats
	var seat_segments: Array = seats.get_meta("segments")
	for i in 3:
		var b: Button = seat_segments[i]
		var seat := i if i < 2 else -1
		b.pressed.connect(func() -> void:
			_first_seat = seat
			_show_seat_marks())
		if i < 2:
			XoriaUI.add_mark_to_segment(b, XoriaRules.CROSS if i == 0 else XoriaRules.RING)
			_seat_buttons.append(b)
	col.add_child(seats)
	_show_seat_marks()
	col.add_child(_gap(8))

	var rules_head := HBoxContainer.new()
	rules_head.add_theme_constant_override("separation", 10)
	rules_head.add_child(XoriaUI.section("Rules"))
	var note := XoriaUI.label("(all off for a classic game)", 13, XoriaPalette.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	rules_head.add_child(note)
	col.add_child(rules_head)
	var grid := GridContainer.new()
	_grid = grid
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 0)
	for r in RULES:
		grid.add_child(_rule_cell(r[0], r[1]))
	col.add_child(grid)
	col.add_child(_gap(10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	back_button = XoriaUI.button("Back", true, false, 52)
	back_button.custom_minimum_size.x = 120
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	start_button = XoriaUI.button("Start", true, true, 52)
	start_button.custom_minimum_size.x = 150
	start_button.pressed.connect(func() -> void: start_pressed.emit(first_seat()))
	row.add_child(back_button)
	row.add_child(start_button)
	col.add_child(row)
	_buttons = row

	_pin = MarginContainer.new()
	_pin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_pin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		_pin.add_theme_constant_override("margin_" + side, 12)
	_pin.visible = false
	add_child(_pin)
	var pin_bar := XoriaUI.glass_panel(26, 12, 12)
	_pin.add_child(pin_bar)


## Phone portrait: a full-width panel in a full-height scroll, the choices
## stacked, the rules in one column.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	_panel.get_parent().remove_child(_panel)
	if on:
		_scroll_box.add_child(_panel)
	else:
		_centre.add_child(_panel)
	_scroll.visible = on
	# Back and Start stay pinned at the bottom while the choices scroll.
	_buttons.get_parent().remove_child(_buttons)
	if on:
		_pin.get_child(0).add_child(_buttons)
		_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
		back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_col.add_child(_buttons)
		_buttons.alignment = BoxContainer.ALIGNMENT_END
		back_button.size_flags_horizontal = Control.SIZE_FILL
		start_button.size_flags_horizontal = Control.SIZE_FILL
	_pin.visible = on
	_scroll.offset_bottom = -(12 + 12 + 52 + 12 + 10) if on else 0.0
	_panel.custom_minimum_size = Vector2(0, 0) if on else Vector2(820, 0)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 20 if on else 36
		box.content_margin_right = 20 if on else 36
		box.content_margin_top = 22 if on else 30
	_title.add_theme_font_size_override("font_size", 36 if on else 44)
	(_who.get_meta("row") as BoxContainer).vertical = on
	(_seats.get_meta("row") as BoxContainer).vertical = on
	_grid.columns = 1 if on else 3
	_grid.add_theme_constant_override("v_separation", 12 if on else 0)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _rule_cell(name_text: String, desc: String) -> Control:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 10)
	var line := ColorRect.new()
	line.color = XoriaPalette.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	cell.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	words.add_child(XoriaUI.label(name_text, 15, XoriaPalette.CREAM, 600))
	var d := XoriaUI.label(desc, 13, XoriaPalette.MUTED)
	d.custom_minimum_size = Vector2(160, 0)
	words.add_child(d)
	row.add_child(words)
	var sw := XoriaSwitch.new()
	sw.disabled = true
	sw.tooltip_text = "Rule toggles come later"
	row.add_child(sw)
	cell.add_child(row)
	return cell


## Whoever starts plays cross, so their segment shows the X and the other the
## O; with a coin toss neither is known yet (MJ, 12 Dec).
func _show_seat_marks() -> void:
	for seat in _seat_buttons.size():
		for child in _seat_buttons[seat].get_children():
			if child is XoriaIcon:
				var icon := child as XoriaIcon
				if _first_seat < 0:
					icon.kind = XoriaIcon.UNKNOWN
					icon.colour = XoriaPalette.MUTED
				else:
					var mark := XoriaRules.CROSS if seat == _first_seat else XoriaRules.RING
					icon.kind = XoriaIcon.CROSS if mark == XoriaRules.CROSS else XoriaIcon.RING
					icon.colour = XoriaPalette.colour_of(mark)


## The seat that plays first: 0 or 1, tossing a coin if that was chosen.
func first_seat() -> int:
	return _first_seat if _first_seat >= 0 else randi() % 2


func on_shown() -> void:
	start_button.grab_focus()
