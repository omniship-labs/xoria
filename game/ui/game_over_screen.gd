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
## The headline or the panel changed size, so the world between them needs
## framing again (header_px, panel_px).
signal room_changed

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
## A computer's name takes its own colour, so this is rich text.
var tally_label: RichTextLabel
var tally_note: Label
var map: XoriaMiniMap
var rematch_button: Button
## Play again online: after a game between two players on this device.
var play_far_button: Button
var _top: MarginContainer
var _dock: MarginContainer
var _panel: PanelContainer
var _col: VBoxContainer
## Play again online and Menu: one above the other, side by side when low.
var _more: BoxContainer


func _init() -> void:
	name = "GameOver"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := MarginContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("margin_top", 44)
	_top = top
	top.resized.connect(room_changed.emit)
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
	result_label.add_theme_font_size_override("normal_font_size", HEADLINE)
	result_label.add_theme_color_override("default_color", PAL.CREAM)
	result_label.add_theme_constant_override("shadow_outline_size", HALO)
	head.add_child(result_label)
	detail_label = XoriaUI.label("", 19, PAL.CREAM, 500)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_label.add_theme_constant_override("shadow_outline_size", 6)
	detail_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_halo()
	head.add_child(detail_label)

	var dock := MarginContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.add_theme_constant_override("margin_bottom", 28)
	_dock = dock
	dock.resized.connect(room_changed.emit)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	var panel := XoriaUI.glass_panel(28, 20, 26)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel = panel
	# Nearly solid: the score has to read over the busiest land.
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	box.bg_color = Color(PAL.GLASS, maxf(PAL.GLASS.a, PANEL_ALPHA))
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
	tally_label = RichTextLabel.new()
	tally_label.bbcode_enabled = true
	tally_label.fit_content = true
	tally_label.scroll_active = false
	tally_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tally_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tally_label.add_theme_font_override("normal_font", PAL.reading(600))
	tally_label.add_theme_font_size_override("normal_font_size", TALLY)
	tally_label.add_theme_color_override("default_color", PAL.CREAM)
	tally_label.resized.connect(_fit_tally)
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
	_more = BoxContainer.new()
	_more.vertical = true
	_more.add_theme_constant_override("separation", 8)
	col.add_child(_more)
	_more.add_child(play_far_button)
	var menu := XoriaUI.button("Menu", true, false, 48)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more.add_child(menu)
	resized.connect(_fit_width)


## Phone portrait: a smaller headline and detail, and the panel full
## width along the bottom, 12 px from each side.
func set_portrait(on: bool) -> void:
	_portrait = on
	for side in ["left", "right"]:
		_top.add_theme_constant_override("margin_" + side, 16 if on else 0)
		_dock.add_theme_constant_override("margin_" + side, 12 if on else 0)
	_panel.size_flags_horizontal = Control.SIZE_FILL if on else Control.SIZE_SHRINK_CENTER
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 16 if on else 26
		box.content_margin_right = 16 if on else 26
	_col.custom_minimum_size = Vector2(0 if on else 220, 0)
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_fit_width()


## The headline's size, wide, on a low wide screen and on a phone, and the smallest it shrinks to on
## one line. A longer name goes on a line of its own above "wins", no larger
## than that.
const HEADLINE := 104
const HEADLINE_LOW := 72
const HEADLINE_PHONE := 54
const HEADLINE_MIN := 28
## The line under it, wide and on a phone, and the smallest it shrinks to
## before it wraps.
const DETAIL := 19
const DETAIL_PHONE := 15
const DETAIL_MIN := 13
## The soft halo round the headline's letters, in UI pixels.
const HALO := 24
## The score's size, and the smallest a long name shrinks it to.
const TALLY := 18
const TALLY_MIN := 14
const PANEL_ALPHA := 0.93
## Narrower than this, in UI pixels, a phone's panel shrinks its map.
const NARROW := 350.0
## A wide screen lower than this, in UI pixels (a tablet or an opened foldable
## held sideways), has a smaller headline and a flatter panel, so the island
## between them stays large.
const LOW := 900.0

## The seats' names: Player 1 and 2, or You and the computer player's name
## (set by main).
var seat_names: Array = ["Player 1", "Player 2"]
## The seat a computer plays, or -1: its name takes the computers' colour.
var computer_seat := -1
var _portrait := false
## The headline in two parts, the winner's name and the rest, and the name's
## palette colour (COMPUTER, CROSS or RING).
var _name_part := ""
var _rest_part := ""
var _name_colour := "CROSS"
var _tally_parts: Array = ["", "", ""]


## How far down the headline and its line reach, from the top of this screen,
## in UI pixels.
func header_px() -> float:
	return _top.get_combined_minimum_size().y


## How far up the panel reaches, from the bottom of this screen, in UI pixels.
func panel_px() -> float:
	return _dock.get_combined_minimum_size().y


func _is_low() -> bool:
	return not _portrait and size.y > 0.0 and size.y < LOW


## Leaves the world between the headline and the panel as much height as there
## is: the headline sits right under the clock on a phone, and higher up on a
## low screen, where the panel's two smaller buttons go side by side.
func _fit_height() -> void:
	var low := _is_low()
	_top.add_theme_constant_override("margin_top", 12 if _portrait else 20 if low else 44)
	_dock.add_theme_constant_override("margin_bottom", 16 if _portrait or low else 28)
	_more.vertical = not low


## Fits everything to the screen's width. With larger text a phone has fewer
## UI pixels across, so the map gives room to the words beside it.
func _fit_width() -> void:
	_fit_height()
	var narrow := _portrait and size.x > 0.0 and size.x < NARROW
	map.custom_minimum_size = Vector2.ONE * (88.0 if narrow else 120.0 if _portrait else 150.0)
	(map.get_parent() as HBoxContainer).add_theme_constant_override("separation",
		12 if narrow else 16 if _portrait else 26)
	_fit_head()


## Writes the headline as large as fits the screen's width, so it never runs
## off the edge or pushes the line under it off centre: smaller first, then
## the name on its own line. The line under it wraps when it has to.
func _fit_head() -> void:
	var side := float(_top.get_theme_constant("margin_left"))
	var room := size.x - side * 2.0
	if room <= 0.0:
		return
	var words := " ".join([_name_part, _rest_part].filter(func(s: String) -> bool: return s != ""))
	var full := HEADLINE_PHONE if _portrait else HEADLINE_LOW if _is_low() else HEADLINE
	var px := _size_to_fit(PAL.DISPLAY_FONT_BOLD, words, room - HALO, full, 1)
	var between := " "
	var who := _name_part
	if px < HEADLINE_MIN and _name_part != "":
		between = "\n"
		px = _size_to_fit(PAL.DISPLAY_FONT_BOLD, _name_part, room - HALO, HEADLINE_MIN, PAL.DISPLAY_MIN_SIZE)
		who = _trimmed(PAL.DISPLAY_FONT_BOLD, who, room - HALO, px)
	result_label.add_theme_font_size_override("normal_font_size", px)
	var text := _escape(_rest_part)
	if _name_part != "":
		text = "[color=#%s]%s[/color]%s%s" % [_colour(_name_colour), _escape(who), between, text]
	result_label.text = "[center]%s[/center]" % text
	var font := detail_label.get_theme_font("font")
	var pad := detail_label.get_theme_stylebox("normal").get_minimum_size().x
	var font_px := DETAIL_PHONE if _portrait else DETAIL
	for line in detail_label.text.split("\n"):
		font_px = mini(font_px, _size_to_fit(font, line, room - pad - 1.0, font_px, DETAIL_MIN))
	detail_label.add_theme_font_size_override("font_size", font_px)
	var wide := 0.0
	for line in detail_label.text.split("\n"):
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x)
	detail_label.custom_minimum_size.x = minf(ceilf(wide + pad) + 1.0, room)


## The score on one line, a little smaller when a name is long.
func _fit_tally() -> void:
	var px := TALLY
	if tally_label.size.x > 1.0:
		px = _size_to_fit(PAL.reading(600), "".join(_tally_parts), tally_label.size.x, TALLY, TALLY_MIN)
	if tally_label.get_theme_font_size("normal_font_size") != px:
		tally_label.add_theme_font_size_override("normal_font_size", px)


## The largest size, from full down to least, at which text fits width.
static func _size_to_fit(font: Font, text: String, width: float, full: int, least: int) -> int:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, full).x
	if wide <= width:
		return full
	return clampi(floori(full * width / wide), least, full)


## Text cut short with "…" where even this size is too wide for it.
static func _trimmed(font: Font, text: String, width: float, px: int) -> String:
	var out := text
	while out.length() > 1 and font.get_string_size(out, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		text = text.left(-1)
		out = text + "…"
	return out


static func _colour(token: String) -> String:
	return (PAL.tokens(PAL.dark)[token] as Color).to_html(false)


## Someone's name as plain words: a "[" in it is never a tag.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


## Writes the names again in the theme's colours, after Light or Dark changes.
func recolour() -> void:
	_apply_halo()
	_fit_head()
	_write_tally()


## Shows the result. seat is the winning seat (0 or 1), or -1 for a draw.
## board is the final position, for the map and the winning line, and
## next_seat the seat (0 or 1) that starts the rematch.
func show_result(winner: int, seat: int, lands_won: Array[int], board: XoriaBoard = null,
		next_seat: int = 1) -> void:
	_apply_halo()
	map.board = board
	_name_part = ""
	if winner == R.TIED:
		_rest_part = "A draw"
		detail_label.text = "Every land is full, no three in a row"
		if board != null and board.ended_early():
			detail_label.text = "Nobody can make three lands in a row"
		if lands_won.size() == 2 and (lands_won[0] > 0 or lands_won[1] > 0):
			detail_label.text += "\nLands won: %d to %d" % [lands_won[0], lands_won[1]]
	else:
		var who: String = seat_names[seat]
		_name_part = who
		_rest_part = "win" if who == "You" else "wins"
		_name_colour = "COMPUTER" if seat == computer_seat \
			else "CROSS" if winner == R.CROSS else "RING"
		var where := ""
		if board != null:
			where = LINES.get(board.winning_lands, "")
		detail_label.text = "Three lands in a row%s" % (", " + where if where != "" else "")
		if board != null and board.is_over() and board.winning_lands == 0:
			# Most boards wins: ahead on lands, with no line of them.
			detail_label.text = "Most lands won: %d to %d" % [lands_won[seat], lands_won[1 - seat]]
	var first: String = seat_names[next_seat]
	note_label.text = "%s %s next time" % [first, "start" if first == "You" else "starts"]
	_fit_head()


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
	# Wide spaces, so the score stands apart from the 1 in "Player 1".
	_tally_parts = [me, "\u2003%d – %d\u2003" % [t.wins, t.losses], them]
	_write_tally()
	var bits: Array[String] = []
	var ties: int = t.ties
	bits.append("1 draw" if ties == 1 else "%d draws" % ties)
	# Runs of wins are the person's own against the computer or a friend.
	if t.streak >= 2 and me == "You":
		bits.append("%d wins in a row" % t.streak)
	tally_note.text = " · ".join(bits)


func _write_tally() -> void:
	var them := _escape(_tally_parts[2])
	if computer_seat == 1:
		them = "[color=#%s]%s[/color]" % [_colour("COMPUTER"), them]
	tally_label.text = "[center]%s%s%s[/center]" % [_escape(_tally_parts[0]), _tally_parts[1], them]
	_fit_tally()


func on_shown() -> void:
	rematch_button.grab_focus()
