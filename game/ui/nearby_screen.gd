class_name XoriaNearbyScreen
extends Control
## A friend nearby (UX spec, Play with a friend nearby; canvas board "Phone: a
## friend nearby"). Friends close by, each with Play, and your saved games,
## each with Continue while its friend is close by. Everyone on this screen is
## visible to friends nearby: there is no Host or Join.

signal back_pressed
signal play_pressed(friend_id: String)
signal continue_pressed(game_id: String)
signal cant_find_pressed

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")

var back_button: Button
## Friends nearby: one row per friend, with its Play button in meta "play".
var friend_rows: VBoxContainer
var games_rows: VBoxContainer
var looking_label: Label
## A short line on the friends card: nobody yet, or an answer to an invite.
var note_label: Label
var games_card: PanelContainer
var cant_find_button: Button
var _col: VBoxContainer
var _panel_width := 560.0
var _cards: Array[PanelContainer] = []
## The friend this player asked, while waiting for their answer.
var asking := ""


func _init() -> void:
	name = "Nearby"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 80
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	centre.add_child(_col)
	var t := XoriaUI.title("A friend nearby", 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_col.add_child(t)

	var friends_card := _card()
	var head := HBoxContainer.new()
	var h := XoriaUI.label("Friends nearby", 16, PAL.CREAM, 600)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h)
	looking_label = XoriaUI.label("Looking…", 13, PAL.MUTED, 500)
	# One line: a wrapping label in a row shrinks to a letter a line.
	looking_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	looking_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(looking_label)
	friends_card.get_child(0).add_child(head)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	friends_card.get_child(0).add_child(note_label)
	friend_rows = VBoxContainer.new()
	friend_rows.add_theme_constant_override("separation", 8)
	friends_card.get_child(0).add_child(friend_rows)

	games_card = _card()
	games_card.get_child(0).add_child(XoriaUI.label("Your games", 16, PAL.CREAM, 600))
	games_rows = VBoxContainer.new()
	games_rows.add_theme_constant_override("separation", 8)
	games_card.get_child(0).add_child(games_rows)
	cant_find_button = XoriaUI.button("Can't find them?", true, false, 44)
	cant_find_button.flat = true
	cant_find_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cant_find_button.pressed.connect(func() -> void: cant_find_pressed.emit())
	_col.add_child(cant_find_button)
	_size_cards()


## Phone portrait: the cards fill the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	_panel_width = 366.0 if on else 560.0
	_size_cards()


func _size_cards() -> void:
	for c in _cards:
		c.custom_minimum_size = Vector2(_panel_width, 0)


func _card() -> PanelContainer:
	var panel := XoriaUI.glass_panel(24, 18, 18)
	_cards.append(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	_col.add_child(panel)
	return panel


## Fills both cards from the lobby.
func show_lobby(lobby: XoriaNearbyLobby) -> void:
	for row in friend_rows.get_children():
		friend_rows.remove_child(row)
		row.queue_free()
	var list := lobby.friend_list()
	for f in list:
		var id: String = f[0]
		var waiting := asking == id
		var gap := lobby.version_gap(id)
		var sub := "Asking…" if waiting else update_line(gap)
		var row := make_row(XoriaIcon.UNKNOWN, PAL.MUTED, f[1], true, sub)
		if gap == 0:
			var play := XoriaUI.button("Play", not waiting, true, 44)
			play.custom_minimum_size.x = 84
			play.pressed.connect(func() -> void: play_pressed.emit(id))
			row.add_child(play)
			row.set_meta("play", play)
		row.set_meta("friend", id)
		friend_rows.add_child(wrap_row(row))
	if list.is_empty() and note_label.text.is_empty():
		note_label.text = "Nobody close by yet. Ask your friend to open A friend nearby too."
	elif not list.is_empty() and note_label.text.begins_with("Nobody"):
		note_label.text = ""
	note_label.visible = not note_label.text.is_empty()

	for row in games_rows.get_children():
		games_rows.remove_child(row)
		row.queue_free()
	var ids := lobby.games.ids()
	for game_id in ids:
		var friend_id := lobby.games.friend_of(game_id)
		var near := lobby.is_near(friend_id)
		var theirs := R.RING if lobby.games.my_mark(game_id) == R.CROSS else R.CROSS
		var sub := "Away"
		if near and lobby.version_gap(friend_id) != 0:
			sub = update_line(lobby.version_gap(friend_id))
			near = false
		elif near:
			sub = "Your turn" if lobby.games.is_my_turn(game_id) else "Their turn"
		var row := make_row(XoriaIcon.CROSS if theirs == R.CROSS else XoriaIcon.RING,
			PAL.colour_of(theirs), lobby.games.friend_name(game_id), near, sub)
		row.set_meta("game", game_id)
		if near:
			var cont := XoriaUI.button("Continue", true, true, 44)
			cont.pressed.connect(func() -> void: continue_pressed.emit(game_id))
			row.add_child(cont)
			row.set_meta("continue", cont)
		games_rows.add_child(wrap_row(row))
	games_card.visible = not ids.is_empty()


## The line under a friend whose game is another version: the older side
## updates.
static func update_line(gap: int) -> String:
	if gap > 0:
		return "Update Xoria to play together"
	if gap < 0:
		return "They need to update Xoria"
	return ""


## Shows a line on the friends card (an answer to an invite), or clears it.
func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


## One row: the mark (or a dotted ring), the name with a dot (green when close
## by), a line under it, then the button the caller adds.
static func make_row(icon_kind: int, icon_colour: Color, who: String, near: bool, sub: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var badge := PanelContainer.new()
	var round := XoriaUI.pill(Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 0)
	round.set_content_margin_all(9)
	badge.add_theme_stylebox_override("panel", round)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icon := XoriaIcon.new(icon_kind)
	icon.colour = icon_colour
	icon.custom_minimum_size = Vector2(22, 22)
	badge.add_child(icon)
	row.add_child(badge)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var name_label := XoriaUI.label(who, 16, PAL.CREAM, 600)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(name_label)
	var dot := _Dot.new()
	dot.colour = PAL.NEAR if near else PAL.AWAY
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(dot)
	words.add_child(line)
	if not sub.is_empty():
		words.add_child(XoriaUI.label(sub, 13, PAL.MUTED))
	row.add_child(words)
	row.set_meta("name", name_label)
	return row


## A soft rounded box around a row, as on the board.
static func wrap_row(row: HBoxContainer) -> PanelContainer:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PAL.ROW
	style.border_color = PAL.ROW_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.content_margin_left = 12
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(0, 60)
	box.add_child(row)
	box.set_meta("row", row)
	return box


## A small round dot.
class _Dot:
	extends Control
	var colour := Color.WHITE

	func _draw() -> void:
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.5, colour)
