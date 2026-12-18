class_name XoriaFarScreen
extends Control
## A friend far away (UX spec; canvas board "Phone: a friend far away"). Send
## an invite, Invite from Game Center (iPhone and iPad only), Have a code?,
## and Your games with friends far away, each with Continue. An invite still
## waiting for its friend shows as a row of its own. Fits a small phone
## (393 by 700) with no scrolling.

signal back_pressed
signal send_pressed
signal game_center_pressed
signal have_code_pressed
signal continue_pressed(game_id: String)
## The row of an invite still waiting for its friend was tapped.
signal waiting_pressed

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")
## How many games the card lists before the rest wait for later visits, so the
## screen never scrolls on a small phone.
const MAX_ROWS := 3

var back_button: Button
var send_button: Button
var game_center_button: Button
var have_code_button: Button
var games_card: PanelContainer
var games_rows: VBoxContainer
## A short line on the invite card: the relay is busy, or no internet.
var note_label: Label
## The code of an invite still waiting for its friend, or "".
var waiting_code := ""
var _col: VBoxContainer
var _cards: Array[PanelContainer] = []


func _init() -> void:
	name = "Far"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.accessibility_name = "Back"
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.offset_top = 72
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	centre.add_child(_col)
	var t := XoriaUI.title("A friend far away", 32)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_col.add_child(t)

	var invite := _card(12)
	var line := XoriaUI.label("Send a link. They tap it and play.", 15, PAL.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	invite.add_child(line)
	send_button = XoriaUI.icon_pill(XoriaIcon.SHARE, "Send an invite", true, 52)
	send_button.focus_mode = Control.FOCUS_ALL
	send_button.accessibility_name = "Send an invite"
	send_button.pressed.connect(func() -> void: send_pressed.emit())
	invite.add_child(send_button)
	game_center_button = XoriaUI.button("Invite from Game Center", true, false, 48)
	game_center_button.visible = false
	game_center_button.pressed.connect(func() -> void: game_center_pressed.emit())
	invite.add_child(game_center_button)
	have_code_button = XoriaUI.button("Have a code?", true, false, 44)
	have_code_button.flat = true
	have_code_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	have_code_button.pressed.connect(func() -> void: have_code_pressed.emit())
	invite.add_child(have_code_button)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.visible = false
	invite.add_child(note_label)

	var games := _card(10)
	games_card = games.get_parent() as PanelContainer
	games.add_child(XoriaUI.label("Your games", 16, PAL.CREAM, 600))
	games_rows = VBoxContainer.new()
	games_rows.add_theme_constant_override("separation", 8)
	games.add_child(games_rows)
	set_portrait(false)


func _card(gap: int) -> VBoxContainer:
	var panel := XoriaUI.glass_panel(24, 18, 18)
	_cards.append(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	panel.add_child(col)
	_col.add_child(panel)
	return col


## Phone portrait: the cards fill the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	for c in _cards:
		c.custom_minimum_size = Vector2(366 if on else 520, 0)


## Shows Invite from Game Center (only where Game Center is signed in).
func show_game_center(on: bool) -> void:
	game_center_button.visible = on


func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


## The games with friends far away (ones met through a far code), newest
## first, after the row of an invite still waiting for its friend.
static func far_games(lobby: XoriaNearbyLobby) -> Array:
	var known := lobby.transport.known_peers()
	var out := []
	for game_id in lobby.games.ids():
		if known.has(lobby.games.friend_of(game_id)):
			out.append(game_id)
	return out


## Fills Your games from the lobby.
func show_lobby(lobby: XoriaNearbyLobby) -> void:
	for row in games_rows.get_children():
		games_rows.remove_child(row)
		row.queue_free()
	var online := lobby.transport.peers()
	var rows := 0
	if not waiting_code.is_empty():
		var w := XoriaNearbyScreen.make_row(XoriaIcon.GLOBE, PAL.MUTED, "Invite sent", false,
			"Waiting for your friend")
		w.get_child(1).get_child(0).get_child(1).visible = false # no dot: nobody yet
		var show := XoriaUI.button("Show", true, false, 44)
		show.pressed.connect(func() -> void: waiting_pressed.emit())
		w.add_child(show)
		w.set_meta("waiting", show)
		games_rows.add_child(XoriaNearbyScreen.wrap_row(w))
		rows += 1
	for game_id in far_games(lobby):
		if rows >= MAX_ROWS:
			break
		var friend_id := lobby.games.friend_of(game_id)
		var theirs := R.RING if lobby.games.my_mark(game_id) == R.CROSS else R.CROSS
		var sub := "Your turn" if lobby.games.is_my_turn(game_id) else "Their turn"
		var row := XoriaNearbyScreen.make_row(XoriaIcon.CROSS if theirs == R.CROSS else XoriaIcon.RING,
			PAL.colour_of(theirs), lobby.games.friend_name(game_id), online.has(friend_id), sub)
		row.set_meta("game", game_id)
		var cont := XoriaUI.button("Continue", true, true, 44)
		cont.pressed.connect(func() -> void: continue_pressed.emit(game_id))
		row.add_child(cont)
		row.set_meta("continue", cont)
		games_rows.add_child(XoriaNearbyScreen.wrap_row(row))
		rows += 1
	games_card.visible = rows > 0


func on_shown() -> void:
	send_button.grab_focus()
