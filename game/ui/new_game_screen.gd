class_name XoriaNewGameScreen
extends Control
## New game: who you're playing, who starts and the rule toggles (UX spec,
## canvas boards "New game: the computer or a friend, offline or online" and
## "Phone: new game, a friend online"). The computer (play mode 2, issue #41)
## with its level cards, Mirrow among them; or a friend, Offline (taking turns
## on this device) or Online (each on their own device), where Start becomes
## Find a friend and opens Play online (issue #403). The rule toggles are the same as in Settings
## (Rules for new games) and change them there too, for games between two
## people and against the computer alike.

signal start_pressed(first_seat: int)
signal back_pressed
## A friend, Online, then Find a friend: Play online.
signal online_pressed

const RULES := [
	["Most boards wins", "On a draw, whoever won more lands wins", "most_boards_wins"],
	["Open won boards", "A won land stays open until it is full", "open_won_boards"],
	["Swap rule", "Sides may be swapped after the first cross", "swap_rule"],
	["Early draw", "A draw is called once nobody can win", "early_draw"],
]

## The level cards: the character's name, a line about how it plays, and
## the level. The card shows the name with the level's word under it
## (XoriaComputerLevels.NAMES and LEVEL_WORDS); the line shows under the cards.
const LEVELS := [
	["Wisp", "Learning the rules", XoriaComputerLevels.Level.BEGINNER],
	["Mist", "A relaxed game", XoriaComputerLevels.Level.CASUAL],
	["Nimbus", "Plays to win", XoriaComputerLevels.Level.STRONG],
	["Thunderhead", "Rarely slips", XoriaComputerLevels.Level.EXPERT],
	["Mirrow", "Learns from your games", XoriaComputerLevels.Level.MIRROW],
]
## Room kept on each side of a level's name inside its card, in UI pixels.
const LEVEL_NAME_ROOM := 4.0
const SEAT_WORDS_LOCAL := ["Player 1", "Player 2"]
## With a friend online: you on this device, your friend on theirs.
const SEAT_WORDS_ONLINE := ["You", "Your friend"]
## Who are you playing, in full and in the short words a phone's row fits.
const WHO_WORDS := ["The computer", "A friend"]
const WHO_SHORT := ["Computer", "A friend"]
## How you play a friend: its name, its line and its icon.
const HOW := [
	["Offline", "Take turns on this device", XoriaIcon.DEVICE],
	["Online", "Each on your own device", XoriaIcon.GLOBE],
]
## Start's words with a friend online.
const FIND_WORDS := "Find a friend"

## 0 or 1 for that player, or -1 to toss a coin.
var _first_seat := 0
## True when playing the computer.
var vs_computer := false
## With a friend: true for Online (their own device), false for Offline.
var online := false
## The Offline and Online cards.
var how_cards: Array[Button] = []
var _how_head: Control
var _how_row: BoxContainer
var _how_gap: Control
var _seats_head: Control
## The player's settings, where the rule toggles are kept (set by main).
var settings: XoriaSettings:
	set(v):
		settings = v
		_show_rules()
## The rule switches by toggle name.
var rule_switches := {}
## The chosen XoriaComputerLevels.Level (Strong, as on the mockup).
var level: int = XoriaComputerLevels.Level.STRONG
var level_cards: Array[Button] = []
var who_segments: Array = []
var _level_head: Control
## The level cards. A flow, so on a narrow screen (or with larger text) the
## cards that do not fit move to a second row instead of squeezing a long
## name such as Thunderhead into its neighbour.
var _level_row: HFlowContainer
var _level_gap: Control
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
var _short := false
var _seats: PanelContainer
var _buttons: BoxContainer
var _col: VBoxContainer
## On a phone, Back and Start sit pinned in this bar at the bottom.
var _pin: MarginContainer
var _back_icon: Button
## On a phone the rule switches live on a sheet that opens from one row:
## the row shows which rules are on.
var rules_row: Control
var rules_summary: Label
var rules_change_button: Button
var rules_sheet: Control
var _rules_head: Control
var _rules_sheet_box: VBoxContainer
var _rules_done: Button


func _init() -> void:
	name = "NewGame"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.55)

	var back_icon := XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_icon.position = Vector2(28, 24)
	back_icon.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_icon)
	_back_icon = back_icon

	var centre := CenterContainer.new()
	_centre = centre
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	# A short screen (a phone sideways with larger text) scrolls it; the corner
	# Back stays above the scroll, so it still takes taps.
	move_child(back_icon, XoriaUI.scroll_when_tall(centre).get_index())
	# On a phone in portrait the panel moves into a full-height scroll.
	_scroll = ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(_scroll)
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
	var panel := XoriaUI.glass_panel(28, 22, 36)
	_panel = panel
	centre.add_child(panel)
	XoriaUI.keep_within(self, panel, 820.0)
	resized.connect(func() -> void:
		_fit_pin.call_deferred()
		_show_corner()
		for card in level_cards:
			_fit_card_width(card, _portrait or _short))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	_col = col
	_title = XoriaUI.title("New game", 44)
	col.add_child(_title)
	col.add_child(_gap(6))

	col.add_child(XoriaUI.section("Who are you playing"))
	var who := XoriaUI.segmented(WHO_WORDS)
	_who = who
	who_segments = who.get_meta("segments")
	who_segments[0].pressed.connect(func() -> void: set_vs_computer(true))
	who_segments[1].pressed.connect(func() -> void: set_vs_computer(false))
	col.add_child(who)
	col.add_child(_gap(8))

	# How you play a friend, shown only for a friend.
	_how_head = XoriaUI.section("How")
	col.add_child(_how_head)
	_how_row = BoxContainer.new()
	_how_row.add_theme_constant_override("separation", 12)
	var how_group := ButtonGroup.new()
	for i in HOW.size():
		var card := _how_card(HOW[i][0], HOW[i][1], HOW[i][2], i == 1, how_group)
		_how_row.add_child(card)
		how_cards.append(card)
	col.add_child(_how_row)
	_how_gap = _gap(8)
	col.add_child(_how_gap)

	# The computer's levels, shown only when playing the computer.
	_level_head = XoriaUI.section("Computer level")
	col.add_child(_level_head)
	_level_row = HFlowContainer.new()
	_level_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_set_level_gaps(10)
	var group := ButtonGroup.new()
	for entry in LEVELS:
		var card := _level_card(entry[0], entry[1], entry[2], group)
		_level_row.add_child(card)
		level_cards.append(card)
	col.add_child(_level_row)
	# Each card shows only its character's name, easiest to hardest from left
	# to right (decision, 20 Dec): no level word and no line under the row.
	# Screen readers still hear the level and its line.
	_level_gap = _gap(8)
	col.add_child(_level_gap)

	_seats_head = XoriaUI.section("Who starts")
	col.add_child(_seats_head)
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
	set_vs_computer(false)
	col.add_child(_gap(8))

	var rules_head := HBoxContainer.new()
	rules_head.add_theme_constant_override("separation", 10)
	rules_head.add_child(XoriaUI.section("Rules"))
	var note := XoriaUI.label("(classic with the first three off)", 13, XoriaPalette.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	rules_head.add_child(note)
	col.add_child(rules_head)
	_rules_head = rules_head
	rules_row = _make_rules_row()
	rules_row.visible = false
	col.add_child(rules_row)
	var grid := GridContainer.new()
	_grid = grid
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	# Clear of the next row's line when a description takes two lines.
	grid.add_theme_constant_override("v_separation", 8)
	for r in RULES:
		grid.add_child(_rule_cell(r[0], r[1], r[2]))
	col.add_child(grid)
	col.add_child(_gap(10))

	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	back_button = XoriaUI.button("Back", true, false, 52)
	back_button.custom_minimum_size.x = 120
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	start_button = XoriaUI.button("Start", true, true, 52)
	start_button.custom_minimum_size.x = 150
	start_button.pressed.connect(func() -> void:
		if is_online():
			online_pressed.emit()
		else:
			start_pressed.emit(first_seat()))
	row.add_child(back_button)
	row.add_child(start_button)
	col.add_child(row)
	_buttons = row
	_show_mode()

	_pin = MarginContainer.new()
	_pin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_pin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		_pin.add_theme_constant_override("margin_" + side, 12)
	_pin.visible = false
	add_child(_pin)
	var pin_bar := XoriaUI.glass_panel(26, 12, 12)
	_pin.add_child(pin_bar)
	_build_rules_sheet()


## The row that stands for the rules on a phone: which are on, and Change.
func _make_rules_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var head := XoriaUI.section("Rules")
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(head)
	rules_summary = XoriaUI.label("", 15, XoriaPalette.CREAM, 500)
	rules_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rules_summary)
	rules_change_button = XoriaUI.button("Change", true, false, 44)
	rules_change_button.pressed.connect(open_rules_sheet)
	row.add_child(rules_change_button)
	return row


## A sheet over New game on a phone, holding the rule switches.
func _build_rules_sheet() -> void:
	rules_sheet = Control.new()
	rules_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rules_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	rules_sheet.visible = false
	add_child(rules_sheet)
	# The choices give way to the sheet, so nothing shows through its glass.
	rules_sheet.visibility_changed.connect(func() -> void:
		for c: Control in [_scroll, _centre, _pin]:
			c.modulate.a = 0.0 if rules_sheet.visible else 1.0)
	var dock := MarginContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		dock.add_theme_constant_override("margin_" + side, 12)
	rules_sheet.add_child(dock)
	var panel := XoriaUI.glass_panel(26, 22, 20)
	dock.add_child(panel)
	_rules_sheet_box = VBoxContainer.new()
	_rules_sheet_box.add_theme_constant_override("separation", 12)
	panel.add_child(_rules_sheet_box)
	_rules_sheet_box.add_child(XoriaUI.title("Rules", 28))
	var note := XoriaUI.label("Classic with the first three off", 14, XoriaPalette.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules_sheet_box.add_child(note)
	_rules_done = XoriaUI.button("Done", true, true, 52)
	_rules_done.pressed.connect(close_rules_sheet)
	_rules_sheet_box.add_child(_rules_done)


func open_rules_sheet() -> void:
	rules_sheet.visible = true
	XoriaUI.fade_in(rules_sheet)
	_rules_done.grab_focus()


func close_rules_sheet() -> void:
	rules_sheet.visible = false
	_show_rules_summary()
	if rules_change_button.is_visible_in_tree():
		rules_change_button.grab_focus()


## "Classic" when every rule that changes the game is off, else the ones that
## are on. Early draw isn't named: it ends a game sooner but is no other game.
func rules_summary_text() -> String:
	var on: Array[String] = []
	for r in RULES:
		if r[2] != "early_draw" and rule_switches.has(r[2]) and (rule_switches[r[2]] as XoriaSwitch).on:
			on.append(r[0])
	if on.is_empty():
		return "Classic"
	if on.size() == 1:
		return on[0]
	return "%d rules on" % on.size()


func _show_rules_summary() -> void:
	if rules_summary:
		rules_summary.text = rules_summary_text()
		XoriaUI.keep_words(rules_summary)


## Phone portrait: a compact panel that fits without scrolling (decision,
## 17 Dec): the choices stay side by side with short words, the level cards
## shrink to a picture and a name, the rules fold into one row that opens a
## sheet, and Back and Start sit pinned at the bottom. The top Back arrow
## goes, since the pinned Back does the same. The panel still sits in a
## scroll, which only moves if larger text makes it taller than the screen.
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
	# Back and Start stay pinned at the bottom.
	_buttons.get_parent().remove_child(_buttons)
	if on:
		_pin.get_child(0).add_child(_buttons)
		_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
		back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back_button.custom_minimum_size.x = 0
		start_button.custom_minimum_size.x = 0
		# Fixed widths would push Start off a narrow screen with larger text.
	else:
		_col.add_child(_buttons)
		_buttons.alignment = BoxContainer.ALIGNMENT_END
		back_button.size_flags_horizontal = Control.SIZE_FILL
		start_button.size_flags_horizontal = Control.SIZE_FILL
		back_button.custom_minimum_size.x = 120
		start_button.custom_minimum_size.x = 150
	_pin.visible = on
	_scroll.offset_top = 12 if on else 80.0
	_scroll.offset_bottom = -(12 + 12 + 52 + 12 + 10) if on else 0.0
	_fit_pin.call_deferred()
	XoriaUI.keep_within(self, _panel, 0.0 if on else 820.0)
	_apply_compact()


## Back and Start sit side by side, or one above the other where larger text
## on a narrow phone leaves no room for both. The scroll ends above them.
func _fit_pin() -> void:
	if not _portrait or size.x <= 0.0:
		_buttons.vertical = false
		return
	var need := back_button.get_combined_minimum_size().x \
		+ start_button.get_combined_minimum_size().x + 12.0
	# The pinned bar's margin and padding, 12 each at both sides.
	_buttons.vertical = need > size.x - 48.0
	_scroll.offset_bottom = -(12 + 12 + 52 + 12 + 10) - (64 if _buttons.vertical else 0)


## A phone held sideways: the wide layout, with the phone's compact pieces
## (rules row and sheet, small level cards) so it fits a short screen.
func set_short(on: bool) -> void:
	if on == _short:
		return
	_short = on
	_apply_compact()


## The corner's Back arrow shows only where it stands clear of the panel:
## Back sits beside Start as well.
const CORNER_CLEAR := 980.0


func _show_corner() -> void:
	_back_icon.visible = not (_portrait or _short) and (size.x <= 0.0 or size.x >= CORNER_CLEAR)


## The pieces a phone shares in both ways of holding it. Short words and slim
## segments are for upright phones only; sideways there is room for the words.
func _apply_compact() -> void:
	var on := _portrait
	var compact := _portrait or _short
	_show_corner()
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 12 if on else 36
		box.content_margin_right = 12 if on else 36
		box.content_margin_top = 18 if on else 12 if compact else 22
		box.content_margin_bottom = 18 if on else 12 if compact else 22
	_col.add_theme_constant_override("separation", 6 if _short and not on else 10)
	_title.add_theme_font_size_override("font_size", 32 if compact else 44)
	var who_words: Array = WHO_SHORT if on else WHO_WORDS
	for i in who_segments.size():
		var b: Button = who_segments[i]
		b.text = who_words[i]
		b.accessibility_name = WHO_WORDS[i]
	_seats.get_meta("segments")[2].text = "Coin toss" if on else "Toss a coin"
	_set_level_gaps(6 if compact else 10)
	_how_row.vertical = on
	_how_row.add_theme_constant_override("separation", 8 if compact else 12)
	for card in how_cards:
		card.custom_minimum_size.y = 60 if compact else 68
	for card in level_cards:
		_compact_card(card, compact)
	_set_vs_words()
	fit_text()
	# The rules: one row and a sheet on a phone, a grid otherwise.
	_grid.get_parent().remove_child(_grid)
	if compact:
		_rules_sheet_box.add_child(_grid)
		_rules_sheet_box.move_child(_grid, _rules_sheet_box.get_child_count() - 1 - 1)
	else:
		_col.add_child(_grid)
		_col.move_child(_grid, rules_row.get_index() + 1)
		rules_sheet.visible = false
	_rules_head.visible = not compact
	rules_row.visible = compact
	_show_rules_summary()
	_grid.columns = 1 if on else 2
	# Sideways, Back and Start share the rules row, which saves a row.
	if not on:
		var home: Control = rules_row if _short else _col
		if _buttons.get_parent() != home:
			_buttons.get_parent().remove_child(_buttons)
			home.add_child(_buttons)


## On a phone the choices use short words; where even those do not fit side
## by side (larger text), the segmented control stacks them by itself and the
## panel may then scroll.
func fit_text() -> void:
	var who_words: Array = WHO_SHORT if _portrait else WHO_WORDS
	for i in who_segments.size():
		who_segments[i].text = who_words[i]


## A level card on a phone: its picture and name only; the chosen level's
## line shows once, under the row.
func _compact_card(card: Button, on: bool) -> void:
	var pic: TextureRect = card.get_meta("pic") if card.has_meta("pic") else null
	var head: Label = card.get_meta("head")
	var mirrow: bool = card.get_meta("mirrow")
	if pic:
		pic.custom_minimum_size = Vector2(40, 40) if on else Vector2(56, 56)
	card.custom_minimum_size.y = (40 + 22 + 12 if pic else 52) if on else (64 + (60 if pic else 0))
	card.size_flags_stretch_ratio = 1.0 if on or not mirrow else 1.35
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := card.get_theme_stylebox(state) as StyleBoxFlat
		if box:
			box.content_margin_left = 2 if on else 10
			box.content_margin_right = 2 if on else 10
			box.content_margin_top = 6 if on else 12
			box.content_margin_bottom = 6 if on else 12
	if mirrow:
		if on:
			head.add_theme_font_override("font", XoriaPalette.reading(600))
			head.add_theme_font_size_override("font_size", 13)
		else:
			head.add_theme_font_override("font", XoriaPalette.DISPLAY_FONT_BOLD)
			head.add_theme_font_size_override("font_size", 24)
	else:
		head.add_theme_font_size_override("font_size", 13 if on else 15)
	_fit_card_width(card, on)


## A compact card is at least as wide as its name, so the longest name
## (Thunderhead) never runs into the next card; the row shares what is left
## evenly, and wraps to a second row when even that does not fit. So on a narrow
## tablet or window. The wide layout keeps its even cards, which have room for
## every name.
func _fit_card_width(card: Button, compact: bool) -> void:
	if not compact and (size.x <= 0.0 or size.x >= CORNER_CLEAR):
		card.custom_minimum_size.x = 0.0
		return
	var head: Label = card.get_meta("head")
	var box := card.get_theme_stylebox("normal")
	var pad := (box.content_margin_left + box.content_margin_right) if box else 0.0
	var pic: TextureRect = card.get_meta("pic") if card.has_meta("pic") else null
	var inner := maxf(head.get_minimum_size().x, pic.custom_minimum_size.x if pic else 0.0)
	card.custom_minimum_size.x = ceilf(inner + pad + LEVEL_NAME_ROOM * 2.0)


func _set_level_gaps(gap: int) -> void:
	_level_row.add_theme_constant_override("h_separation", gap)
	_level_row.add_theme_constant_override("v_separation", gap)


## The computer with its level cards, or a friend with Offline and Online.
func set_vs_computer(on: bool) -> void:
	vs_computer = on
	_show_rules()
	who_segments[0 if on else 1].button_pressed = true
	var appearing: Array = [_level_head, _level_row] if on else [_how_head, _how_row]
	appearing = appearing.filter(func(c: Control) -> bool: return not c.visible)
	_level_head.visible = on
	_level_row.visible = on
	_level_gap.visible = on
	_how_head.visible = not on
	_how_row.visible = not on
	_how_gap.visible = not on
	# The part that comes in fades in, rather than popping up.
	for c: Control in appearing:
		XoriaUI.fade_in(c)
	_set_vs_words()
	_show_mode()


## A friend Offline (taking turns on this device) or Online (each on their
## own device).
func set_online(on: bool) -> void:
	online = on
	how_cards[1 if on else 0].button_pressed = true
	_show_mode()


## True when Start opens Play online: a friend, Online.
func is_online() -> bool:
	return online and not vs_computer


## Online keeps Who starts (You, Your friend or a coin toss; the invite
## carries it), and Start finds a friend instead.
func _show_mode() -> void:
	var find := is_online()
	if _seats:
		_set_vs_words()
	if start_button:
		start_button.text = FIND_WORDS if find else "Start"
		start_button.accessibility_name = start_button.text
		_fit_pin.call_deferred()
		start_button.custom_minimum_size.x = 190 if find else 150


## An Offline or Online card: an icon, the name and a line; the chosen one is
## cream, like the level cards.
func _how_card(name_text: String, line: String, icon_kind: int, is_online: bool,
		group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 68)
	b.button_pressed = is_online == online
	var boxes := _card_boxes(b)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	b.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var icon := XoriaIcon.new(icon_kind)
	icon.custom_minimum_size = Vector2(26, 26)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var head := XoriaUI.label(name_text, 16, XoriaPalette.CREAM, 700)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(head)
	var sub := XoriaUI.label(line, 13, XoriaPalette.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(sub)
	b.accessibility_name = "%s, %s" % [name_text, line]
	# t eases from 0 (resting) to 1 (chosen), so the card fills in smoothly.
	var paint := func(v: Variant) -> void:
		var t := float(v)
		_shade_card(boxes, XoriaPalette.TRACK_EDGE, t)
		var ink := XoriaUI.mix(XoriaPalette.CREAM, XoriaPalette.INK, t)
		head.add_theme_color_override("font_color", ink)
		sub.add_theme_color_override("font_color", Color(ink, 0.8))
		icon.colour = ink
	b.toggled.connect(func(on: bool) -> void:
		XoriaUI.ease_value(b, "chosen", 1.0 if on else 0.0, paint)
		if on and online != is_online:
			online = is_online
			_show_mode())
	b.set_meta("chosen", 1.0 if b.button_pressed else 0.0)
	paint.call(b.button_pressed)
	b.set_meta("paint", paint)
	return b


func _set_vs_words() -> void:
	var full: Array = ["You", XoriaComputerLevels.character_name(level)] if vs_computer \
		else SEAT_WORDS_ONLINE if is_online() else SEAT_WORDS_LOCAL
	for seat in _seat_buttons.size():
		_seat_buttons[seat].text = "     " + full[seat]
		_seat_buttons[seat].accessibility_name = full[seat]
		_seat_buttons[seat].resized.emit() # re-centre the mark icon


## Who starts as chosen: 0 the first seat (you, or Player 1), 1 the other,
## -1 a coin toss. Online, the invite carries it.
func chosen_first() -> int:
	return _first_seat


func set_level(lv: int) -> void:
	level = lv
	for i in LEVELS.size():
		if LEVELS[i][2] == lv:
			level_cards[i].button_pressed = true


## A level card: a rounded tile with the level's name and a line under it; the
## chosen one is cream. Mirrow has its own name type and an amber edge.
func _level_card(name_text: String, line: String, lv: int, group: ButtonGroup) -> Button:
	var mirrow := lv == XoriaComputerLevels.Level.MIRROW
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.35 if mirrow else 1.0
	b.custom_minimum_size = Vector2(0, 64)
	b.button_pressed = lv == level
	var boxes := _card_boxes(b)
	var words := VBoxContainer.new()
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head: Label
	if mirrow:
		head = XoriaUI.title(name_text, 24)
	else:
		head = XoriaUI.label(name_text, 15, XoriaPalette.CREAM, 600)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	var word := XoriaComputerLevels.level_word(lv)
	var tex := XoriaPortraits.for_level(lv)
	if tex:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.custom_minimum_size = Vector2(56, 56)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(pic)
		b.set_meta("pic", pic)
		b.custom_minimum_size.y = 64 + 60
	words.add_child(head)
	b.add_child(words)
	# t eases from 0 (resting) to 1 (chosen), so the card fills in smoothly.
	var paint := func(v: Variant) -> void:
		var t := float(v)
		_shade_card(boxes, Color(XoriaPalette.RING, 0.5) if mirrow else XoriaPalette.TRACK_EDGE, t)
		var rest := _mirrow_colour() if mirrow else XoriaPalette.CREAM
		head.add_theme_color_override("font_color", XoriaUI.mix(rest, XoriaPalette.INK, t))
	b.set_meta("head", head)
	b.set_meta("mirrow", mirrow)
	b.accessibility_name = "%s, %s" % [name_text, line] if word.is_empty() \
		else "%s, %s, %s" % [name_text, word, line]
	b.toggled.connect(func(on: bool) -> void:
		XoriaUI.ease_value(b, "chosen", 1.0 if on else 0.0, paint)
		if on:
			level = lv
			_set_vs_words())
	b.set_meta("chosen", 1.0 if b.button_pressed else 0.0)
	paint.call(b.button_pressed)
	b.set_meta("paint", paint)
	return b


## Mirrow's name when not chosen: a soft amber on the dark glass; on the
## light glass, and in High contrast, the strong text colour, since amber on
## cream is too faint to read.
static func _mirrow_colour() -> Color:
	if XoriaPalette.dark and not XoriaPalette.high_contrast:
		return Color("ffc58f")
	return XoriaPalette.CREAM


## A card's two boxes: one fill for resting, chosen and disabled, and one for
## hover, both recoloured as the card eases between resting and chosen
## (_shade_card), so choosing a card never jumps.
func _card_boxes(b: Button) -> Array[StyleBoxFlat]:
	var fill := _card_box(Color(0, 0, 0, 0.25), XoriaPalette.TRACK_EDGE)
	var lit := _card_box(Color(0, 0, 0, 0.38), XoriaPalette.TRACK_EDGE)
	for state in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, fill)
	for state in ["hover", "hover_pressed"]:
		b.add_theme_stylebox_override(state, lit)
	b.add_theme_stylebox_override("focus", _card_box(Color(0, 0, 0, 0), XoriaPalette.FOCUS))
	var out: Array[StyleBoxFlat] = [fill, lit]
	return out


## Colours a card's boxes for t: 0 resting (faint fill, its edge), 1 chosen.
static func _shade_card(boxes: Array[StyleBoxFlat], edge: Color, t: float) -> void:
	boxes[0].bg_color = XoriaUI.mix(Color(0, 0, 0, 0.25), XoriaPalette.PRIMARY, t)
	boxes[1].bg_color = XoriaUI.mix(Color(0, 0, 0, 0.38), XoriaPalette.PRIMARY_HOVER, t)
	for box in boxes:
		box.border_color = XoriaUI.mix(edge, XoriaPalette.PRIMARY, t)


func _card_box(fill: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(16)
	box.corner_detail = 8
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	box.anti_aliasing = true
	return box


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _rule_cell(name_text: String, desc: String, key: String) -> Control:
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
	sw.tooltip_text = name_text
	sw.toggled.connect(func(on: bool) -> void:
		if settings:
			settings.set_value(key, on)
		_show_rules_summary())
	rule_switches[key] = sw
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


## The rule switches follow the settings, whoever you play.
func _show_rules() -> void:
	for key in rule_switches:
		var sw: XoriaSwitch = rule_switches[key]
		sw.disabled = false
		sw.on = settings != null and bool(settings.get(key))
		sw.tooltip_text = _rule_name(key)
	_show_rules_summary()


static func _rule_name(key: String) -> String:
	for r in RULES:
		if r[2] == key:
			return r[0]
	return key


func on_shown() -> void:
	_show_rules()
	# The theme or High contrast may have changed since: repaint the names.
	for card in level_cards + how_cards:
		card.set_meta("chosen", 1.0 if card.button_pressed else 0.0)
		(card.get_meta("paint") as Callable).call(card.button_pressed)
	rules_sheet.visible = false
	start_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and rules_sheet.visible and event.pressed and event.keycode == KEY_ESCAPE:
		close_rules_sheet()
		get_viewport().set_input_as_handled()
