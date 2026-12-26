class_name XoriaSettingsScreen
extends Control
## Settings (feature 13; UX spec; mockup "Settings" on MJ's canvas): a Back
## button and the title at the top, then glass cards in two columns, one in
## phone portrait. Look: theme, reduced motion, camera flight. Sound: sound and
## music levels, vibration. Rules for new games: How to play, then the rule
## toggles (issue #9), the same switches as on New game.
## Mirrow: how many of your games it has learned from, and Forget (issue #43).
## Scoreboard: wins, losses and draws per opponent, and Reset (issue #150).
## About: opens the About screen (version, licence, privacy, credits).
## Every change saves at once.
##
## On a phone in portrait (decision, 17 Dec) the page is a short list of the
## sections instead, and each opens on its own page, so nothing needs
## scrolling; Back goes from a section to the list, then out.

signal back_pressed
## Show How to play again.
signal how_to_play_pressed
## The person confirmed Forget: delete Mirrow's profile.
signal forget_pressed
## The person confirmed Reset: clear the scoreboard.
signal reset_scoreboard_pressed
## Show the About screen.
signal about_pressed

const FORGET := "Forget"
const FORGET_SURE := "Tap again to forget"
const RESET := "Reset"
const RESET_SURE := "Tap again to reset"
const ABOUT := "About"

var settings: XoriaSettings

## The name friends nearby see.
var name_edit: LineEdit

var back_button: Button
var theme_segments: Array[Button] = []
var reduced_motion_switch: XoriaSwitch
var camera_flight_switch: XoriaSwitch
var sound_slider: HSlider
var music_slider: HSlider
var vibration_switch: XoriaSwitch
var battery_saver_switch: XoriaSwitch
var text_size_segments: Array[Button] = []
var high_contrast_switch: XoriaSwitch
## The rule switches by toggle name.
var rule_switches := {}
var how_to_play_button: Button
var mirrow_label: Label
var forget_button: Button
## One row per opponent, rebuilt by show_scoreboard().
var score_rows: VBoxContainer
var reset_button: Button
var about_button: Button

var _margin: MarginContainer
var _scroll: ScrollContainer
## Room after the last card, so it can scroll clear of the home bar.
var _home_bar: Control
var _grid: GridContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _title: Label
var _portrait := false
## The cards by section name, in the order of the list on a phone.
var _cards := {}
var _card_order: Array[String] = []
## A line under each section's name in the phone list.
const SECTION_LINES := {
	"You": "The name friends see",
	"Look": "Theme, motion and battery",
	"Sound": "Sound, music and vibration",
	"Accessibility": "Text size and contrast",
	"Rules for new games": "How to play and the rule switches",
	"Mirrow": "What it has learned from you",
	"Scoreboard": "Wins, losses and draws",
	"About": "Version, licence, privacy and credits",
}
## The list of sections on a phone, and its rows by section name.
var section_list: Control
var section_buttons := {}
## The section open on a phone, or "" for the list.
var open_section := ""
## Set while controls are being filled from the settings, so they don't save.
var _filling := false
var _short := false
var _head: Control
var _list_grid: GridContainer
var _list_lines: Array[ColorRect] = []


func _init() -> void:
	name = "Settings"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)

	var scroll := ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_scroll = scroll
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 18)
	scroll.add_child(page)

	# The title, centred, with Back at the top left.
	var head := Control.new()
	_head = head
	head.custom_minimum_size = Vector2(0, 84)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(head)
	_title = XoriaUI.title("Settings", 44)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 22
	head.add_child(_title)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(go_back)
	head.add_child(back_button)

	var list_pad := MarginContainer.new()
	list_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		list_pad.add_theme_constant_override("margin_" + side, 12)
	list_pad.add_theme_constant_override("margin_bottom", 24)
	list_pad.visible = false
	page.add_child(list_pad)
	section_list = list_pad

	_margin = MarginContainer.new()
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_margin.add_theme_constant_override("margin_bottom", 32)
	page.add_child(_margin)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	_margin.add_child(_grid)
	_home_bar = Control.new()
	_home_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_bar.visible = false
	page.add_child(_home_bar)
	_left = _column()
	_right = _column()

	_build_you()
	_build_look()
	_build_sound()
	_build_access()
	_build_rules()
	_build_mirrow()
	_build_scoreboard()
	_build_about()
	_build_section_list()
	_portrait = true
	set_portrait(false)
	resized.connect(_fit_across)


## The cards run on to the screen's bottom edge, px under this screen's own
## (under the home bar), instead of stopping in a line above it, and still
## scroll clear of it.
func set_home_bar(px: float) -> void:
	_scroll.offset_bottom = px
	_home_bar.visible = px > 0.0
	var gap := (_home_bar.get_parent() as VBoxContainer).get_theme_constant("separation")
	_home_bar.custom_minimum_size.y = maxf(px - gap, 0.0)


## The phone's list: one glass card, a row per section with its line and an
## arrow.
func _build_section_list() -> void:
	var panel := XoriaUI.glass_panel(24, 6, 6)
	section_list.add_child(panel)
	# One column upright; two side by side on a phone held sideways.
	var col := GridContainer.new()
	col.columns = 1
	col.add_theme_constant_override("h_separation", 12)
	col.add_theme_constant_override("v_separation", 0)
	panel.add_child(col)
	_list_grid = col
	for i in _card_order.size():
		var heading: String = _card_order[i]
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A line over every row but the first (the first two side by side).
		var line := ColorRect.new()
		line.color = XoriaPalette.DIVIDER
		line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		line.offset_bottom = 1
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.set_meta("row", i)
		b.add_child(line)
		_list_lines.append(line)
		b.custom_minimum_size = Vector2(0, 64)
		b.focus_mode = Control.FOCUS_ALL
		b.accessibility_name = heading
		b.accessibility_description = SECTION_LINES.get(heading, "")
		var clear := StyleBoxFlat.new()
		clear.bg_color = Color(0, 0, 0, 0)
		var hover := StyleBoxFlat.new()
		hover.bg_color = Color(XoriaPalette.CREAM, 0.06)
		hover.set_corner_radius_all(18)
		var focus := XoriaUI.pill(Color(0, 0, 0, 0), XoriaPalette.FOCUS)
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(18)
		focus.draw_center = false
		b.add_theme_stylebox_override("normal", clear)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", focus)
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 18
		row.offset_right = -14
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation", 2)
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := XoriaUI.label(heading, 16, XoriaPalette.CREAM, 600)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(name_label)
		var sub := XoriaUI.label(SECTION_LINES.get(heading, ""), 14, XoriaPalette.MUTED)
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(sub)
		row.add_child(words)
		var arrow := XoriaUI.label("›", 26, XoriaPalette.MUTED, 500)
		arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(arrow)
		# About is a screen of its own: its row opens it straight away.
		if heading == ABOUT:
			b.pressed.connect(func() -> void: about_pressed.emit())
		else:
			b.pressed.connect(func() -> void: open(heading))
		col.add_child(b)
		section_buttons[heading] = b


## On a phone: shows one section on its own page ("" for the list).
func open(heading: String) -> void:
	open_section = heading if _listed() else ""
	_show_sections()
	if open_section.is_empty():
		if _listed() and section_buttons.has(heading):
			section_buttons[heading].grab_focus()
		return
	var first := _first_focusable(_cards[heading])
	if first:
		first.grab_focus()


func _first_focusable(c: Node) -> Control:
	for ch in c.get_children():
		if ch is Control and (ch as Control).focus_mode == Control.FOCUS_ALL and (ch as Control).is_visible_in_tree():
			return ch
		var f := _first_focusable(ch)
		if f:
			return f
	return null


## Back: from a section to the list on a phone, else out of Settings.
func go_back() -> void:
	if _listed() and not open_section.is_empty():
		open("")
		return
	back_pressed.emit()


func _show_sections() -> void:
	var listed := _listed()
	var listing := listed and open_section.is_empty()
	section_list.visible = listing
	_margin.visible = not listing
	for heading in _cards:
		(_cards[heading] as Control).visible = not listed or heading == open_section
		# On its own page the title already names the section.
		((_cards[heading] as Control).get_meta("heading") as Control).visible = not listed
	_title.text = open_section if listed and not open_section.is_empty() else "Settings"
	# A long section name on a phone needs a smaller title to clear Back.
	var size := 44
	if _portrait:
		size = 36 if _title.text.length() <= 10 else 28
	elif _short:
		size = 32
	_title.add_theme_font_size_override("font_size", size)


func _column() -> VBoxContainer:
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 24)
	_grid.add_child(c)
	return c


## A glass card with a section label, added to a column. Returns its column of
## rows.
func card(column: VBoxContainer, heading: String) -> VBoxContainer:
	var panel := XoriaUI.glass_panel(24, 22, 26)
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	box.content_margin_bottom = 10
	column.add_child(panel)
	_cards[heading] = panel
	_card_order.append(heading)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(col)
	var lbl := XoriaUI.section(heading)
	lbl.custom_minimum_size = Vector2(0, 26)
	col.add_child(lbl)
	panel.set_meta("heading", lbl)
	return col


## A row under a faint line: a name, a line saying what it does, and a switch.
func switch_row(rows: VBoxContainer, title_text: String, sub: String, room: int = 12) -> XoriaSwitch:
	var row := _row(rows, room)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	words.add_child(XoriaUI.label(title_text, 16, XoriaPalette.CREAM, 600))
	words.add_child(XoriaUI.label(sub, 14, XoriaPalette.MUTED))
	row.add_child(words)
	var sw := XoriaSwitch.new()
	sw.tooltip_text = title_text
	row.add_child(sw)
	return sw


func _row(rows: VBoxContainer, room: int = 12) -> HBoxContainer:
	var line := ColorRect.new()
	line.color = XoriaPalette.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(line)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", room)
	pad.add_theme_constant_override("margin_bottom", room)
	rows.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	pad.add_child(row)
	return row


## The name friends nearby see; saved when the player presses Enter or moves on.
## An empty name puts the saved one back.
func _build_you() -> void:
	var rows := card(_left, "You")
	var row := _row(rows)
	var l := XoriaUI.label("Your name", 16, XoriaPalette.CREAM, 600)
	# One line: a wrapping label beside a filling box collapses to nothing.
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	name_edit = LineEdit.new()
	name_edit.max_length = XoriaPlayerNames.MAX_LENGTH
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.add_theme_constant_override("minimum_character_width", 2)
	name_edit.tooltip_text = "Your name"
	name_edit.accessibility_name = "Your name"
	name_edit.text_submitted.connect(func(_t: String) -> void: _save_name())
	name_edit.focus_exited.connect(_save_name)
	row.add_child(name_edit)


func _save_name() -> void:
	if _filling or settings == null:
		return
	var n := XoriaPlayerNames.clean(name_edit.text)
	if n.is_empty():
		name_edit.text = settings.player_name
		return
	name_edit.text = n
	if n != settings.player_name:
		settings.set_value("player_name", n)


func _build_look() -> void:
	var rows := card(_left, "Look")
	var seg := XoriaUI.segmented(["System", "Light", "Dark", "Sky"])
	for b in seg.get_meta("segments"):
		theme_segments.append(b)
		# Four choices: slimmer pills so they fit across a phone.
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var t := XoriaUI.theme()
			var type := "Segment" if t.has_stylebox(state, "Segment") else "Button"
			var box := t.get_stylebox(state, type).duplicate() as StyleBox
			box.content_margin_left = 10
			box.content_margin_right = 10
			b.add_theme_stylebox_override(state, box)
	for i in theme_segments.size():
		theme_segments[i].pressed.connect(func() -> void: _change("theme", i))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(seg)
	rows.add_child(pad)
	reduced_motion_switch = switch_row(rows, "Reduced motion",
		"Fades to the next land, no swaying or dips")
	reduced_motion_switch.toggled.connect(func(on: bool) -> void: _change("reduced_motion", on))
	camera_flight_switch = switch_row(rows, "Camera flight",
		"The drone flies between lands after each move")
	camera_flight_switch.toggled.connect(func(on: bool) -> void: _change("camera_flight", on))
	battery_saver_switch = switch_row(rows, "Battery saver",
		"Holds the game to 30 frames a second: cooler, and lasts longer")
	battery_saver_switch.toggled.connect(func(on: bool) -> void: _change("battery_saver", on))


func _build_sound() -> void:
	var rows := card(_left, "Sound")
	sound_slider = _slider_row(rows, "Sound")
	sound_slider.value_changed.connect(func(v: float) -> void: _change("sound", v / 100.0))
	music_slider = _slider_row(rows, "Music")
	music_slider.value_changed.connect(func(v: float) -> void: _change("music", v / 100.0))
	vibration_switch = switch_row(rows, "Vibration", "On phones, a light tap when a mark lands")
	vibration_switch.toggled.connect(func(on: bool) -> void: _change("vibration", on))


## Accessibility: text size and High contrast (Reduced motion sits in Look).
func _build_access() -> void:
	var rows := card(_left, "Accessibility")
	var head := XoriaUI.label("Text size", 16, XoriaPalette.CREAM, 600)
	rows.add_child(head)
	var seg := XoriaUI.segmented(["Normal", "Large", "Largest"])
	for b in seg.get_meta("segments"):
		text_size_segments.append(b)
	for i in text_size_segments.size():
		text_size_segments[i].accessibility_name = "Text size " + text_size_segments[i].text
		text_size_segments[i].pressed.connect(func() -> void: _change("text_size", i))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(seg)
	rows.add_child(pad)
	high_contrast_switch = switch_row(rows, "High contrast",
		"Solid panels, stronger lines and brighter small text")
	high_contrast_switch.toggled.connect(func(on: bool) -> void: _change("high_contrast", on))


## The rule toggles for new games, between two people and against the computer.
func _build_rules() -> void:
	var rows := card(_right, "Rules for new games")
	# How to play shows on its own once, before the first game; here it can be
	# seen again.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(row)
	rows.add_child(pad)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	words.add_child(XoriaUI.label("How to play", 16, XoriaPalette.CREAM, 600))
	words.add_child(XoriaUI.label("The rules in five short steps", 14, XoriaPalette.MUTED))
	row.add_child(words)
	how_to_play_button = XoriaUI.button("Show", true, false, 44)
	how_to_play_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	how_to_play_button.pressed.connect(func() -> void: how_to_play_pressed.emit())
	row.add_child(how_to_play_button)
	for r in XoriaNewGameScreen.RULES:
		var key: String = r[2]
		# A little closer together, so all four fit a small phone unscrolled.
		var sw := switch_row(rows, r[0], r[1], 10)
		sw.toggled.connect(func(on: bool) -> void: _change(key, on))
		rule_switches[key] = sw


## Mirrow learns on this device only; Forget asks once more, then starts it
## fresh (feature 9, Privacy).
func _build_mirrow() -> void:
	var rows := card(_right, "Mirrow")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(row)
	rows.add_child(pad)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	mirrow_label = XoriaUI.label("", 16, XoriaPalette.CREAM, 600)
	words.add_child(mirrow_label)
	words.add_child(XoriaUI.label("Mirrow learns on this device only. Forget starts it fresh.", 14,
		XoriaPalette.MUTED))
	row.add_child(words)
	forget_button = _danger_button(FORGET)
	forget_button.pressed.connect(_on_forget)
	row.add_child(forget_button)
	show_mirrow(0)


## Shows how many games Mirrow has learned from. Nothing to forget: Forget waits.
func show_mirrow(games: int) -> void:
	if games <= 0:
		mirrow_label.text = "Nothing learned yet"
	elif games == 1:
		mirrow_label.text = "Learned from 1 of your games"
	else:
		mirrow_label.text = "Learned from %d of your games" % games
	forget_button.text = FORGET
	forget_button.disabled = games <= 0


## The mockup's danger pill, as Forget uses: warm red words and edge.
static func _danger_button(text: String) -> Button:
	var b := XoriaUI.button(text, true, false, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, XoriaPalette.DANGER)
	b.add_theme_stylebox_override("normal",
		XoriaUI.pill(XoriaPalette.BUTTON, XoriaPalette.DANGER_EDGE, 20))
	b.add_theme_stylebox_override("hover",
		XoriaUI.pill(XoriaPalette.BUTTON_HOVER, XoriaPalette.DANGER_EDGE, 20))
	return b


## Wins, losses and draws against each opponent, kept on this device only;
## Reset asks once more, then clears it (issue #150).
func _build_scoreboard() -> void:
	var rows := card(_right, "Scoreboard")
	score_rows = VBoxContainer.new()
	score_rows.add_theme_constant_override("separation", 0)
	rows.add_child(score_rows)
	var row := _row(rows)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(XoriaUI.label("Kept on this device only. Reset starts it fresh.", 14,
		XoriaPalette.MUTED))
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	reset_button = _danger_button(RESET)
	reset_button.pressed.connect(_on_reset)
	row.add_child(reset_button)
	show_scoreboard(null)


## Fills the Scoreboard card: one row per opponent, the score on the right.
func show_scoreboard(sb: XoriaScoreboard) -> void:
	for c in score_rows.get_children():
		score_rows.remove_child(c)
		c.queue_free()
	var list: Array[Dictionary] = []
	if sb:
		list = sb.entries()
	reset_button.text = RESET
	reset_button.disabled = list.is_empty()
	if list.is_empty():
		_score_row("No games yet", "Wins, losses and draws show here after each game", "")
		return
	for e in list:
		var key: String = e.key
		var who := str(e.name)
		var kind := "Computer"
		var score := "%d – %d" % [e.wins, e.losses]
		if key == XoriaScoreboard.LOCAL:
			who = "Player 1 – Player 2"
			kind = "On this device"
		elif key.begins_with(XoriaScoreboard.FRIEND_PREFIX):
			kind = "Friend nearby"
		var bits: Array[String] = [kind]
		var ties: int = e.ties
		bits.append("1 draw" if ties == 1 else "%d draws" % ties)
		if key != XoriaScoreboard.LOCAL and e.best >= 2:
			bits.append("best run %d" % e.best)
		_score_row(who, " · ".join(bits), score, kind == "Computer")


func _score_row(who: String, sub: String, score: String, computer := false) -> void:
	var line := ColorRect.new()
	line.color = XoriaPalette.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_rows.add_child(line)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	score_rows.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	pad.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	words.add_child(XoriaUI.label(who, 16,
		XoriaPalette.COMPUTER if computer else XoriaPalette.CREAM, 600))
	words.add_child(XoriaUI.label(sub, 14, XoriaPalette.MUTED))
	row.add_child(words)
	if not score.is_empty():
		var s := XoriaUI.label(score, 20, XoriaPalette.CREAM, 600)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(s)


## About: the version on one line, and Show to open the About screen.
func _build_about() -> void:
	var rows := card(_right, ABOUT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(row)
	rows.add_child(pad)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	words.add_child(XoriaUI.label("Xoria", 16, XoriaPalette.CREAM, 600))
	words.add_child(XoriaUI.label(XoriaAboutScreen.version_text() + " · licence, privacy and credits", 14,
		XoriaPalette.MUTED))
	row.add_child(words)
	about_button = XoriaUI.button("Show", true, false, 44)
	about_button.accessibility_name = "Show About"
	about_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	about_button.pressed.connect(func() -> void: about_pressed.emit())
	row.add_child(about_button)


func _on_reset() -> void:
	if reset_button.text != RESET_SURE:
		reset_button.text = RESET_SURE
		return
	reset_scoreboard_pressed.emit()
	show_scoreboard(null)


func _on_forget() -> void:
	if forget_button.text != FORGET_SURE:
		forget_button.text = FORGET_SURE
		return
	forget_pressed.emit()
	show_mirrow(0)


func _slider_row(rows: VBoxContainer, title_text: String) -> HSlider:
	var row := _row(rows)
	row.custom_minimum_size = Vector2(0, XoriaUI.MIN_TOUCH)
	var l := XoriaUI.label(title_text, 16, XoriaPalette.CREAM, 600)
	l.custom_minimum_size = Vector2(120, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(0, XoriaUI.MIN_TOUCH)
	s.focus_mode = Control.FOCUS_ALL
	s.tooltip_text = title_text
	s.accessibility_name = title_text
	_style_slider(s)
	row.add_child(s)
	return s


## The mockup's slider: a 6 px track, cream where it's filled, a 22 px knob.
static func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = XoriaPalette.SWITCH_OFF
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var filled := track.duplicate() as StyleBoxFlat
	filled.bg_color = XoriaPalette.PRIMARY
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", filled)
	s.add_theme_stylebox_override("grabber_area_highlight", filled)
	var knob := _knob(XoriaPalette.CREAM)
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", knob)
	s.add_theme_icon_override("grabber_disabled", knob)


static var _knob_tex: Texture2D


static func _knob(colour: Color) -> Texture2D:
	if _knob_tex:
		return _knob_tex
	var n := 22
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			img.set_pixel(x, y, Color(colour, clampf(n * 0.5 - d, 0.0, 1.0)))
	_knob_tex = ImageTexture.create_from_image(img)
	return _knob_tex


## Phone portrait: the list of sections, each opening alone in one column,
## 12 px from each side, with a smaller title.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	_lay_out()


## A phone held sideways: the list of sections, two side by side, each
## opening on its own page, so nothing needs to scroll on a short screen.
func set_short(on: bool) -> void:
	if on == _short:
		return
	_short = on
	_lay_out()


## The narrowest screen for the two columns of cards, and how wide the list
## and its sections are on a narrower one that isn't a phone.
const TWO_COLUMNS := 900.0
const LIST_WIDTH := 560.0
var _was_listed := false


## The list of sections (each opening alone) on any phone and on a tablet held
## upright; every card at once on wider screens.
func _listed() -> bool:
	return _portrait or _short or (size.x > 0.0 and size.x < TWO_COLUMNS)


## The section whose control has the focus, or "".
func _section_in_use() -> String:
	var at := get_viewport().gui_get_focus_owner() if is_visible_in_tree() else null
	for heading: String in _cards:
		if at != null and (_cards[heading] as Control).is_ancestor_of(at):
			return heading
	return ""


## The two columns of cards sit 120 in from the sides where there is room, and
## closer to them on a narrower screen. The list and the section it opens keep
## to a panel in the middle on a tablet held upright.
func _fit_across() -> void:
	if _listed() != _was_listed:
		# Larger text or a turned tablet goes from cards to the list: the
		# section in use stays open.
		var using := _section_in_use()
		_lay_out()
		if _listed() and not using.is_empty():
			open_section = using
			_show_sections()
		return
	var side := 12 if _portrait else 150 if _short else 120
	var list_side := 12 if _portrait else 90
	if not (_portrait or _short) and size.x > 0.0:
		var wide := LIST_WIDTH if _listed() else 962.0
		side = clampi(int((size.x - wide) / 2.0), 24, 120 if not _listed() else 400)
		list_side = side
	_margin.add_theme_constant_override("margin_left", side)
	_margin.add_theme_constant_override("margin_right", side)
	for edge in ["left", "right"]:
		section_list.add_theme_constant_override("margin_" + edge, list_side)


func _lay_out() -> void:
	var on := _portrait
	var short := _short and not on
	_was_listed = _listed()
	_grid.columns = 1 if _listed() else 2
	_fit_across()
	_margin.add_theme_constant_override("margin_bottom", 16 if short else 32)
	section_list.add_theme_constant_override("margin_bottom", 16 if short else 24)
	_list_grid.columns = 2 if short else 1
	for line in _list_lines:
		line.visible = line.get_meta("row") >= _list_grid.columns
	_head.custom_minimum_size.y = 60 if short else 84
	_title.offset_top = 12 if short else 22
	back_button.position = Vector2(12, 22) if on else Vector2(28, 12) if short else Vector2(28, 24)
	open_section = ""
	_show_sections()


## Fills the controls from the settings. Changes save as they're made.
func show_settings(s: XoriaSettings) -> void:
	settings = s
	_filling = true
	name_edit.text = s.player_name
	for i in theme_segments.size():
		theme_segments[i].button_pressed = i == s.theme
	reduced_motion_switch.on = s.reduced_motion
	camera_flight_switch.on = s.camera_flight
	sound_slider.value = roundi(s.sound * 100)
	music_slider.value = roundi(s.music * 100)
	vibration_switch.on = s.vibration
	battery_saver_switch.on = s.battery_saver
	for i in text_size_segments.size():
		text_size_segments[i].button_pressed = i == s.text_size
	high_contrast_switch.on = s.high_contrast
	for key in rule_switches:
		rule_switches[key].on = bool(s.get(key))
	_filling = false


func _change(key: String, value: Variant) -> void:
	if _filling or settings == null:
		return
	settings.set_value(key, value)


func on_shown() -> void:
	if settings:
		show_settings(settings)
	# Coming back from How to play keeps its section open.
	_show_sections()
	if _listed() and open_section.is_empty():
		section_buttons[_card_order[0]].grab_focus()
	elif _listed():
		open(open_section)
	else:
		theme_segments[settings.theme if settings else 0].grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		go_back()
		get_viewport().set_input_as_handled()
