class_name XoriaGameOverScreen
extends Control
## Game over: the headline at the top, and a bottom panel with a small map of
## the final lands, the scoreboard against this opponent (issue #150), Rematch
## and Menu (UX spec, feature 6, mockup "Game over").
## The camera shows the whole world above the panel, with the winning lands
## joined by light. There is no Replay button until replay exists (feature 11,
## play mode 2).

signal rematch_pressed
signal menu_pressed
## The next game with a friend far away.
signal play_far_pressed

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")

## Where three lands in a row run, for the line under the headline.
const LINES := {
	0b000000111: "across the top", 0b000111000: "across the middle", 0b111000000: "across the bottom",
	0b001001001: "down the left side", 0b010010010: "down the middle", 0b100100100: "down the right side",
	0b100010001: "corner to corner", 0b001010100: "corner to corner",
}

var result_label: RichTextLabel
var detail_label: Label
var note_label: Label
## The scoreboard against this opponent (issue #150): "You 3 – 1 Casual",
## and under it the draws and any run of wins.
var tally_label: Label
var tally_note: Label
var map: XoriaMiniMap
var rematch_button: Button
## Play again online: after a game between two players on this device.
var play_far_button: Button
var _top: MarginContainer
var _dock: MarginContainer
var _panel: PanelContainer
var _col: VBoxContainer


func _init() -> void:
	name = "GameOver"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := MarginContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("margin_top", 44)
	_top = top
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var head := VBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 2)
	top.add_child(head)
	result_label = RichTextLabel.new()
	result_label.bbcode_enabled = true
	result_label.fit_content = true
	result_label.scroll_active = false
	result_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_label.add_theme_font_override("normal_font", PAL.DISPLAY_FONT_BOLD)
	result_label.add_theme_font_size_override("normal_font_size", 104)
	result_label.add_theme_color_override("default_color", PAL.CREAM)
	result_label.add_theme_constant_override("shadow_outline_size", 24)
	head.add_child(result_label)
	detail_label = XoriaUI.label("", 19, PAL.CREAM, 500)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_label.add_theme_constant_override("shadow_outline_size", 6)
	detail_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	detail_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_apply_halo()
	head.add_child(detail_label)

	var dock := MarginContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.add_theme_constant_override("margin_bottom", 28)
	_dock = dock
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	var panel := XoriaUI.glass_panel(28, 20, 26)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel = panel
	dock.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	panel.add_child(row)
	map = XoriaMiniMap.new(150)
	map.show_win = true
	row.add_child(map)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(220, 0)
	_col = col
	row.add_child(col)
	var tally := VBoxContainer.new()
	tally.add_theme_constant_override("separation", 0)
	col.add_child(tally)
	tally_label = XoriaUI.label("", 18, PAL.CREAM, 600)
	tally_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tally.add_child(tally_label)
	tally_note = XoriaUI.label("", 13, PAL.MUTED)
	tally_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tally.add_child(tally_note)
	tally.visible = false
	rematch_button = XoriaUI.button("Rematch", true, true, 52)
	rematch_button.pressed.connect(func() -> void: rematch_pressed.emit())
	col.add_child(rematch_button)
	note_label = XoriaUI.label("", 13, PAL.MUTED)
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note_label)
	play_far_button = XoriaUI.icon_pill(XoriaIcon.GLOBE, "Play again online", false, 48)
	play_far_button.focus_mode = Control.FOCUS_ALL
	play_far_button.accessibility_name = "Play again online"
	play_far_button.visible = false
	play_far_button.pressed.connect(func() -> void: play_far_pressed.emit())
	col.add_child(play_far_button)
	var menu := XoriaUI.button("Menu", true, false, 48)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	col.add_child(menu)


## Phone portrait: a smaller headline and detail, and the panel full
## width along the bottom, 12 px from each side.
func set_portrait(on: bool) -> void:
	result_label.add_theme_font_size_override("normal_font_size", 54 if on else 104)
	detail_label.add_theme_font_size_override("font_size", 15 if on else 19)
	for side in ["left", "right"]:
		_top.add_theme_constant_override("margin_" + side, 16 if on else 0)
		_dock.add_theme_constant_override("margin_" + side, 12 if on else 0)
	_top.add_theme_constant_override("margin_top", 64 if on else 44)
	_dock.add_theme_constant_override("margin_bottom", 16 if on else 28)
	_panel.size_flags_horizontal = Control.SIZE_FILL if on else Control.SIZE_SHRINK_CENTER
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 16 if on else 26
		box.content_margin_right = 16 if on else 26
	map.custom_minimum_size = Vector2.ONE * (120.0 if on else 150.0)
	_col.custom_minimum_size = Vector2(0 if on else 220, 0)
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	(map.get_parent() as HBoxContainer).add_theme_constant_override("separation", 16 if on else 26)


## The seats' names: Player 1 and 2, or You and The computer (set by main).
var seat_names: Array = ["Player 1", "Player 2"]


## Shows the result. seat is the winning seat (0 or 1), or -1 for a draw.
## board is the final position, for the map and the winning line, and
## next_seat the seat (0 or 1) that starts the rematch.
func show_result(winner: int, seat: int, lands_won: Array[int], board: XoriaBoard = null,
		next_seat: int = 1) -> void:
	_apply_halo()
	map.board = board
	if winner == R.TIED:
		result_label.text = "[center]A draw[/center]"
		detail_label.text = "Every land is full, no three in a row"
		if board != null and board.ended_early():
			detail_label.text = "Nobody can make three lands in a row"
		if lands_won.size() == 2 and (lands_won[0] > 0 or lands_won[1] > 0):
			detail_label.text += "\nLands won: %d to %d" % [lands_won[0], lands_won[1]]
	else:
		var who: String = seat_names[seat]
		result_label.text = "[center][color=#%s]%s[/color] %s[/center]" % [
			PAL.colour_of(winner).to_html(false), who, "win" if who == "You" else "wins"]
		var where := ""
		if board != null:
			where = LINES.get(board.winning_lands, "")
		detail_label.text = "Three lands in a row%s" % (", " + where if where != "" else "")
		if board != null and board.is_over() and board.winning_lands == 0:
			# Most boards wins: ahead on lands, with no line of them.
			detail_label.text = "Most lands won: %d to %d" % [lands_won[seat], lands_won[1 - seat]]
	var first: String = seat_names[next_seat]
	note_label.text = "%s %s first next time" % [first, "go" if first == "You" else "goes"]


## The soft halo round the headline and its line takes the theme's backdrop
## colour, so the words stand out from the sky: dark round cream letters at
## night, light round dark letters in the morning (a dark halo round dark
## letters left the Light headline unreadable on a bright sky). The line
## under it sits on a soft pill of the same colour, since its small letters
## crossed the island's busy middle.
func _apply_halo() -> void:
	result_label.add_theme_color_override("default_color", PAL.CREAM)
	result_label.add_theme_color_override("font_shadow_color", Color(PAL.BACKDROP, 0.7 if PAL.dark else 0.85))
	detail_label.add_theme_color_override("font_color", PAL.CREAM)
	detail_label.add_theme_color_override("font_shadow_color", Color(PAL.BACKDROP, 0.75 if PAL.dark else 0.9))
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(PAL.BACKDROP, 0.72 if PAL.dark else 0.8)
	pill.set_corner_radius_all(999)
	pill.content_margin_left = 16
	pill.content_margin_right = 16
	pill.content_margin_top = 5
	pill.content_margin_bottom = 6
	detail_label.add_theme_stylebox_override("normal", pill)


## Shows the scoreboard against this opponent: me is seat 0's name (You or
## Player 1), them the opponent's. An empty tally hides it.
func show_tally(t: Dictionary, me: String = "", them: String = "") -> void:
	var box := tally_label.get_parent() as Control
	box.visible = not t.is_empty()
	if t.is_empty():
		return
	tally_label.text = "%s %d – %d %s" % [me, t.wins, t.losses, them]
	var bits: Array[String] = []
	var ties: int = t.ties
	bits.append("1 draw" if ties == 1 else "%d draws" % ties)
	# Runs of wins are the person's own against the computer or a friend.
	if t.streak >= 2 and me == "You":
		bits.append("%d wins in a row" % t.streak)
	tally_note.text = " · ".join(bits)


func on_shown() -> void:
	rematch_button.grab_focus()
