class_name XoriaAchievementsScreen
extends Control
## Achievements and win rates (issue #331; canvas boards "Achievements and win
## rates"), opened from the title. Back and the title at the top. On wide
## screens two glass cards side by side: the achievements as a grid of badges
## with the tapped one described under it, and the win rates. The ones from games
## and the ones from exploring take turns in the grid. In phone portrait these
## and the win rates are three tabs, so nothing scrolls on a small phone. A hidden
## achievement shows as Secret until it is earned.

signal back_pressed
signal leaderboards_pressed

## How win rate rows are named, in order: friends, then each computer level.
const RATE_ROWS := [
	["friends", "Friends", "Online"],
	["beginner", "Wisp", "Beginner"],
	["casual", "Mist", "Casual"],
	["strong", "Nimbus", "Strong"],
	["expert", "Thunderhead", "Impossible"],
	["mirrow", "Mirrow", ""],
]
const SECRET := "secret"
## A tile title's size, and the room kept beside it inside the tile.
const TILE_TITLE_SIZE := 13
## Kept clear either side of a tile's name, so it never touches the edge.
const TILE_PAD := 5.0
const TILE_TITLE_ROOM := 2.0 * TILE_PAD + 4.0
## The title's size on a phone, and the smallest it shrinks to so it clears
## the Back button with larger text (display type stays at 24 or above).
## Badge sizes: in the grid, and beside the description under it. The
## drawings need room to read, so they are larger where the screen allows.
const TILE_BADGE := 56
const TILE_BADGE_PHONE := 32
const DETAIL_BADGE := 64
const TILE_BADGE_SHORT := 32
## The narrowest a tile is on a wide screen: the longest name at 13 px.
const TILE_LEAST_WIDE := 92.0
const DETAIL_BADGE_PHONE := 48
const PHONE_TITLE_SIZE := 32
const PHONE_TITLE_MIN := 24

var achievements: XoriaAchievements

var back_button: Button
## Top right, only where the store has boards to open (show_leaderboards_button).
var leaderboards_button: Button
## Phone portrait only: Games, Exploring or Win rates.
var tabs: Array[Button] = []
## Elsewhere, at the top of the badges: Games or Exploring.
var group_tabs: Array[Button] = []
## Showing the ones earned by exploring, not the ones from games.
var exploring := false
var count_label: Label
## One button per achievement, in list order, by id.
var tiles := {}
var detail_badge: XoriaAchievementBadge
var detail_title: Label
var detail_text: Label
## One row per kind of opponent: {pct, of, bar} by kind.
var rate_rows := {}
## The space round each win rate row, closer on a phone held sideways.
var _rate_pads: Array[MarginContainer] = []
## The achievement described under the grid.
var selected := ""

var _title: Label
var _tabs_track: Control
var _scroll: ScrollContainer
var _margin: MarginContainer
var _body: BoxContainer
var _ach_panel: PanelContainer
var _rate_panel: PanelContainer
var _grid: GridContainer
var _ach_heading: Control
var _portrait := false
## A phone held sideways: a short screen, so everything sits closer.
var _short := false


func _init() -> void:
	name = "Achievements"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)

	_title = XoriaUI.title("Achievements", 44)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 22
	add_child(_title)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.accessibility_name = "Back"
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	leaderboards_button = XoriaUI.icon_button(XoriaIcon.PODIUM, "Leaderboards")
	leaderboards_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	leaderboards_button.visible = false
	leaderboards_button.pressed.connect(func() -> void: leaderboards_pressed.emit())
	add_child(leaderboards_button)

	_tabs_track = XoriaUI.segmented(["Games", "Exploring", "Win rates"])
	_tabs_track.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(_tabs_track)
	for b: Button in _tabs_track.get_meta("segments"):
		b.custom_minimum_size.y = 44
		tabs.append(b)
		b.pressed.connect(func() -> void: show_tab(tabs.find(b)))

	# The cards scroll where a screen is too short for them (larger text, a
	# short window), so nothing is cut off at the bottom.
	_scroll = ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 12
	_scroll.follow_focus = true
	add_child(_scroll)
	_margin = MarginContainer.new()
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_margin)
	_body = BoxContainer.new()
	_body.add_theme_constant_override("separation", 24)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(_body)
	_build_achievements()
	_build_rates()
	show_achievements(null) # names every tile for screen readers before the first fill
	set_portrait(false)


func _build_achievements() -> void:
	_ach_panel = XoriaUI.glass_panel(24, 22, 26)
	_ach_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_panel.size_flags_stretch_ratio = 1.35
	_ach_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_body.add_child(_ach_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_ach_panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_ach_heading = XoriaUI.segmented(["Games", "Exploring"])
	head.add_child(_ach_heading)
	for b: Button in _ach_heading.get_meta("segments"):
		group_tabs.append(b)
		b.pressed.connect(func() -> void: show_group(b == group_tabs[1]))
	count_label = XoriaUI.label("", 14, XoriaPalette.MUTED, 500)
	count_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(count_label)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	col.add_child(_grid)
	var group := ButtonGroup.new()
	for a in XoriaAchievements.LIST:
		var t := _tile(a.id, group)
		tiles[a.id] = t
		_grid.add_child(t)
	var line := ColorRect.new()
	line.color = XoriaPalette.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	detail_badge = XoriaAchievementBadge.new()
	detail_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(detail_badge)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	detail_title = XoriaUI.label("", 16, XoriaPalette.CREAM, 600)
	words.add_child(detail_title)
	detail_text = XoriaUI.label("", 14, XoriaPalette.MUTED)
	# Polite: a screen reader reads the new description after what it is saying.
	detail_text.accessibility_live = 1
	words.add_child(detail_text)


## One badge in the grid: the badge, its title and, for one with a goal, how
## far along it is.
func _tile(id: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 96)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	col.offset_left = TILE_PAD
	col.offset_right = -TILE_PAD
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var badge := XoriaAchievementBadge.new(id)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(badge)
	var t := XoriaUI.label("", TILE_TITLE_SIZE, XoriaPalette.CREAM, 600)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(t)
	var p := XoriaUI.label("", 12, XoriaPalette.MUTED, 500)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(p)
	b.set_meta("badge", badge)
	b.set_meta("title", t)
	b.resized.connect(func() -> void:
		_fit_tile_title(b)
		_fit_tile_height(b))
	# The column is not laid out by the button, so the button makes room for it.
	col.minimum_size_changed.connect(func() -> void: _fit_tile_height(b))
	b.set_meta("column", col)
	b.set_meta("progress", p)
	b.toggled.connect(func(on: bool) -> void:
		if on:
			_select(id))
	return b


## A tile's title shrinks a little when its longest word would not fit the
## tile (larger text on a phone), instead of breaking the word in two.
func _fit_tile_title(b: Button) -> void:
	var t: Label = b.get_meta("title")
	var size := XoriaUI.fit_words_size(t, b.size.x - TILE_TITLE_ROOM, TILE_TITLE_SIZE, 10)
	t.add_theme_font_size_override("font_size", size)
	# A long word on a narrow tile takes some of the side room back.
	var widest := 0.0
	for word in t.text.split(" ", false):
		widest = maxf(widest, t.get_theme_font("font").get_string_size(word,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var pad := clampf(floorf((b.size.x - widest) / 2.0) - 1.0, 0.0, TILE_PAD)
	var col: Control = b.get_meta("column")
	col.offset_left = pad
	col.offset_right = -pad


## A tile is as tall as its badge, name and count, and never under the
## layout's own height.
func _fit_tile_height(b: Button) -> void:
	var col: Control = b.get_meta("column")
	var least: float = b.get_meta("least", 96.0)
	b.custom_minimum_size.y = maxf(least, col.get_combined_minimum_size().y + 8.0)


func _build_rates() -> void:
	_rate_panel = XoriaUI.glass_panel(24, 22, 26)
	_rate_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rate_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_body.add_child(_rate_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_rate_panel.add_child(col)
	var heading := XoriaUI.section("Win rates")
	heading.custom_minimum_size = Vector2(0, 26)
	col.add_child(heading)
	for r in RATE_ROWS:
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_top", 10)
		pad.add_theme_constant_override("margin_bottom", 10)
		col.add_child(pad)
		_rate_pads.append(pad)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 6)
		pad.add_child(rows)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		rows.add_child(top)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 1)
		var who := XoriaUI.label(r[1], 16,
			XoriaPalette.CREAM if r[0] == "friends" else XoriaPalette.COMPUTER, 600)
		XoriaUI.keep_words(who)
		words.add_child(who)
		if not str(r[2]).is_empty():
			var level := XoriaUI.label(r[2], 13, XoriaPalette.MUTED, 500)
			XoriaUI.keep_words(level)
			words.add_child(level)
		top.add_child(words)
		var pct := XoriaUI.label("", 17, XoriaPalette.CREAM, 700)
		pct.autowrap_mode = TextServer.AUTOWRAP_OFF
		pct.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(pct)
		var of := XoriaUI.label("", 13, XoriaPalette.MUTED, 500)
		of.autowrap_mode = TextServer.AUTOWRAP_OFF
		of.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		of.custom_minimum_size.y = 24
		of.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(of)
		var bar := RateBar.new()
		rows.add_child(bar)
		rate_rows[r[0]] = {"pct": pct, "of": of, "bar": bar, "name": r[1]}
	var note := XoriaUI.label("A tie counts as a game not won.", 13, XoriaPalette.MUTED)
	note.custom_minimum_size = Vector2(0, 30)
	note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	col.add_child(note)


## Phone portrait: Back and a smaller title, the three tabs under them, one card
## at a time, three badges a row.
func set_portrait(on: bool) -> void:
	_portrait = on
	_lay_out()


## A phone held sideways: a smaller title and badges, more of them a row.
func set_short(on: bool) -> void:
	_short = on
	_lay_out()


func _lay_out() -> void:
	var on := _portrait
	var short := _short and not on
	_title.offset_top = 26 if on else 18 if short else 22
	_fit_title()
	back_button.position = Vector2(12, 22) if on else Vector2(28, 16 if short else 24)
	var across := leaderboards_button.get_combined_minimum_size()
	leaderboards_button.offset_right = -back_button.position.x
	leaderboards_button.offset_left = -back_button.position.x - across.x
	leaderboards_button.offset_top = back_button.position.y
	leaderboards_button.offset_bottom = back_button.position.y + across.y
	_tabs_track.visible = on
	for b in tabs:
		XoriaUI.slim_segment(b, on)
	_tabs_track.offset_left = 16
	_tabs_track.offset_right = -16
	_tabs_track.offset_top = 80
	_scroll.offset_top = 146 if on else 72 if short else 108
	_fit_margins()
	_margin.add_theme_constant_override("margin_bottom", 12 if on or short else 24)
	_ach_heading.visible = not on
	for id in tiles:
		var tile: Button = tiles[id]
		tile.set_meta("least", 70.0 if on else 72.0 if short else 118.0)
		var badge: XoriaAchievementBadge = tile.get_meta("badge")
		badge.custom_minimum_size = Vector2.ONE * (
			TILE_BADGE_SHORT if short else TILE_BADGE_PHONE if on else TILE_BADGE)
		(tile.get_meta("column") as Control).add_theme_constant_override(
			"separation", 2 if on or short else 4)
		_fit_tile_height(tile)
	detail_badge.custom_minimum_size = Vector2.ONE * (
		DETAIL_BADGE_PHONE if on or short else DETAIL_BADGE)
	for p in [_ach_panel, _rate_panel]:
		var box := p.get_theme_stylebox("panel") as StyleBoxFlat
		box.content_margin_left = 14 if on or short else 26
		box.content_margin_right = 14 if on or short else 26
		box.content_margin_top = 12 if short else 14 if on else 22
		box.content_margin_bottom = 12 if short else 14 if on else 22
	for pad in _rate_pads:
		pad.add_theme_constant_override("margin_top", 3 if short else 10)
		pad.add_theme_constant_override("margin_bottom", 3 if short else 10)
	_fit_columns()
	_show_tab()


## Three badges a row on an upright phone. Elsewhere as many as fit at a width
## their names stay whole in: four on a wide screen, five sideways.
func _fit_columns() -> void:
	var columns := 3
	if not _portrait:
		columns = 5 if _short else 4
		if size.x > 0.0:
			# The card's share of the width, less its padding.
			var card := size.x - 2.0 * 12.0
			if not _body.vertical:
				card = (card - _body.get_theme_constant("separation")) * 1.35 / 2.35
			columns = clampi(int((card - 28.0 + 8.0) / (TILE_LEAST_WIDE + 8.0)), 3, columns)
	_grid.columns = columns


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _title != null:
		_fit_title()
		_fit_margins()
		_fit_columns()


## The side margins: 12 on an upright phone, and up to 120 on a wider screen,
## less where the two panels need the room.
func _fit_margins() -> void:
	# The two cards go one above the other where they do not fit side by side.
	var side_by_side := _ach_panel.get_combined_minimum_size().x \
		+ _rate_panel.get_combined_minimum_size().x + _body.get_theme_constant("separation")
	_body.vertical = not _portrait and size.x > 0.0 and side_by_side > size.x - 24.0
	var side := 12
	if not _portrait:
		side = 120
		if size.x > 0.0:
			var spare := int((size.x - _body.get_combined_minimum_size().x) / 2.0) - 4
			side = clampi(spare, 12, 120)
	_margin.add_theme_constant_override("margin_left", side)
	_margin.add_theme_constant_override("margin_right", side)


## On a phone the title sits between the Back button and the same space on
## the right; with larger text it shrinks to fit there.
func _fit_title() -> void:
	if not _portrait:
		_title.offset_left = 0
		_title.offset_right = 0
		_title.add_theme_font_size_override("font_size", PHONE_TITLE_SIZE if _short else 44)
		return
	var side := back_button.position.x + back_button.get_combined_minimum_size().x + 4.0
	_title.offset_left = side
	_title.offset_right = -side
	_title.add_theme_font_size_override("font_size",
		XoriaUI.fit_words_size(_title, size.x - side * 2.0, PHONE_TITLE_SIZE, PHONE_TITLE_MIN))


func _show_tab() -> void:
	var rates := _portrait and tabs[2].button_pressed
	_ach_panel.visible = not _portrait or not rates
	_rate_panel.visible = not _portrait or rates


## Phone portrait: shows Games (0), Exploring (1) or Win rates (2).
func show_tab(i: int) -> void:
	tabs[clampi(i, 0, 2)].button_pressed = true
	if i < 2:
		show_group(i == 1)
	_show_tab()


## The badges in the grid: the ones earned by exploring, or in games.
func show_group(p_exploring: bool) -> void:
	exploring = p_exploring
	group_tabs[int(exploring)].button_pressed = true
	if not tabs[2].button_pressed:
		tabs[int(exploring)].button_pressed = true
	var first := ""
	for info in XoriaAchievements.LIST:
		var here: bool = info.get("walk", false) == exploring
		tiles[info.id].visible = here
		if here and first.is_empty():
			first = info.id
	if not (tiles[selected] as Button).visible:
		(tiles[first] as Button).button_pressed = true


## Shows or hides the way to the store's own leaderboards.
func show_leaderboards_button(on: bool) -> void:
	leaderboards_button.visible = on


## Fills the screen from the player's achievements and stats.
func show_achievements(a: XoriaAchievements) -> void:
	achievements = a
	var earned := 0
	var shown := 0
	for info in XoriaAchievements.LIST:
		var id: String = info.id
		var got := a != null and a.is_earned(id)
		var secret: bool = info.hidden and not got
		if got:
			earned += 1
		if not info.hidden or got:
			shown += 1
		var b: Button = tiles[id]
		var badge: XoriaAchievementBadge = b.get_meta("badge")
		badge.id = SECRET if secret else id
		badge.earned = got
		var title_text: String = "Secret" if secret else info.title
		(b.get_meta("title") as Label).text = title_text
		_fit_tile_title(b)
		(b.get_meta("title") as Label).add_theme_color_override("font_color",
			XoriaPalette.CREAM if got else XoriaPalette.SOFT)
		var prog := ""
		if not got and int(info.goal) > 0 and a != null:
			prog = "%d of %d" % [a.progress(id), int(info.goal)]
		(b.get_meta("progress") as Label).text = prog
		(b.get_meta("progress") as Label).visible = not prog.is_empty()
		_style_tile(b, got)
		var state := "earned" if got else ("not yet, " + prog if not prog.is_empty() else "not yet")
		b.accessibility_name = "%s, %s" % [title_text, state]
		b.tooltip_text = title_text
	count_label.text = "%d of %d earned" % [earned, shown]
	for kind in rate_rows:
		var r: Dictionary = rate_rows[kind]
		var n := a.games_against(kind) if a else 0
		if n == 0:
			r.pct.text = ""
			r.of.text = "No games yet"
			r.bar.share = 0.0
		else:
			var s := a.stat(kind)
			var share := float(s.wins) / n
			r.pct.text = "%d%%" % roundi(share * 100.0)
			r.of.text = "%d of %d won" % [s.wins, n]
			r.bar.share = share
		r.bar.accessibility_name = "%s: %s" % [r.name, r.of.text if n == 0 else r.pct.text + " won"]
	if selected.is_empty() or not tiles.has(selected):
		selected = XoriaAchievements.LIST[0].id
	(tiles[selected] as Button).set_pressed_no_signal(true)
	_select(selected)
	show_group(exploring)


func _style_tile(b: Button, got: bool) -> void:
	var fill := Color(XoriaPalette.PRIMARY, 0.14) if got else XoriaPalette.ROW
	var edge := Color(XoriaPalette.PRIMARY, 0.55) if got else XoriaPalette.ROW_EDGE
	for state in ["normal", "hover", "disabled"]:
		var box := XoriaUI.pill(fill if state != "hover" else Color(fill, fill.a + 0.06), edge, 6)
		box.set_corner_radius_all(18)
		b.add_theme_stylebox_override(state, box)
	for state in ["pressed", "hover_pressed"]:
		var box := XoriaUI.pill(fill, XoriaPalette.FOCUS, 6)
		box.set_border_width_all(2)
		box.set_corner_radius_all(18)
		b.add_theme_stylebox_override(state, box)
	var focus := XoriaUI.pill(Color(0, 0, 0, 0), XoriaPalette.FOCUS, 6)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(18)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)


## Describes an achievement under the grid: what earns it and how far along
## the player is. A secret one says only that it is a secret.
func _select(id: String) -> void:
	selected = id
	var info := XoriaAchievements.info(id)
	var got := achievements != null and achievements.is_earned(id)
	var secret: bool = info.hidden and not got
	detail_badge.id = SECRET if secret else id
	detail_badge.earned = got
	if secret:
		detail_title.text = "Secret"
		detail_text.text = "A hidden one. You'll know it when you earn it."
		return
	detail_title.text = info.title
	var text: String = info.text
	if got:
		text += " Earned."
	elif int(info.goal) > 0 and achievements != null:
		text += " %d of %d so far." % [achievements.progress(id), int(info.goal)]
	detail_text.text = text


func on_shown() -> void:
	if _portrait:
		show_tab(0)
	if tiles.has(selected):
		(tiles[selected] as Button).grab_focus()
	else:
		back_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		back_pressed.emit()
		get_viewport().set_input_as_handled()


## A win rate bar: a soft track, filled by the share of games won.
class RateBar:
	extends Control

	var share := 0.0:
		set(v):
			share = clampf(v, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := size.y * 0.5
		var track := StyleBoxFlat.new()
		track.bg_color = XoriaPalette.TRACK
		track.set_corner_radius_all(int(r))
		track.anti_aliasing = true
		draw_style_box(track, Rect2(Vector2.ZERO, size))
		if share > 0.0:
			var fill := track.duplicate() as StyleBoxFlat
			fill.bg_color = XoriaPalette.PRIMARY
			draw_style_box(fill, Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * share), size.y)))
