class_name XoriaNearbyScreen
extends Control
## Play online (UX spec; canvas board "Phone: play online"). One list of
## friends: the games going on with them, this player's turns first, then the
## friends who are ready for a new game. Each row says in words how things
## stand, and opens with one button. Under the list, Invite a friend sends a
## link, and Have a code? opens the code screen. How a friend is reached is
## never shown (Decision, 18 Dec), and there is no dot or searching line to
## read (Decision, 25 Dec). Everyone on this screen is visible to friends
## close by: there is no Host or Join.

signal back_pressed
signal play_pressed(friend_id: String)
signal continue_pressed(game_id: String)
## Remove next to a game with a friend who is away: forget that game.
signal remove_pressed(game_id: String)
## Remind next to a game with a friend far away who is away: a notification
## on their phone (Technical design, Online play, Reminders).
signal remind_pressed(friend_id: String)
## Invite a friend: send a link with the share sheet.
signal invite_pressed
## Have a code?: the code screen.
signal have_code_pressed
## The row of an invite still waiting for its friend was tapped.
signal waiting_pressed

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")
## How many rows Your games lists, so the screen never scrolls on a small
## phone; the rest wait for later visits.
const MAX_GAMES := 3

var back_button: Button
## Friends ready for a new game, each row's Play button in meta "play".
var friend_rows: VBoxContainer
## Games going on with friends, each row's button in meta "continue".
var games_rows: VBoxContainer
## Friends reminded since Play online opened (friend id -> true): their
## Remind button says Reminded.
var reminded := {}
## The line while the list is empty.
var empty_label: Label
## A short line under the list: an answer to an invite or a reminder.
var note_label: Label
var list_card: PanelContainer
var invite_button: Button
var have_code_button: Button
## A short line under Invite a friend: no internet, or the relay is busy.
var invite_note: Label
## The code of an invite still waiting for its friend, or "".
var waiting_code := ""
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
	back_button.accessibility_name = "Back"
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)

	# Larger text may make it taller than a small phone: then it scrolls.
	var scroll := ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 72
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 12)
	centre.add_child(_col)
	var t := XoriaUI.title("Play online", 32)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_col.add_child(t)

	list_card = _card()
	var col := list_card.get_child(0)
	empty_label = XoriaUI.label(NOBODY, 14, PAL.MUTED)
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(empty_label)
	games_rows = VBoxContainer.new()
	games_rows.add_theme_constant_override("separation", 8)
	col.add_child(games_rows)
	friend_rows = VBoxContainer.new()
	friend_rows.add_theme_constant_override("separation", 8)
	col.add_child(friend_rows)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.visible = false
	col.add_child(note_label)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 2)
	_col.add_child(actions)
	invite_button = XoriaUI.icon_pill(XoriaIcon.SHARE, "Invite a friend", true, 52)
	invite_button.focus_mode = Control.FOCUS_ALL
	invite_button.accessibility_name = "Invite a friend"
	invite_button.pressed.connect(func() -> void: invite_pressed.emit())
	actions.add_child(invite_button)
	invite_note = XoriaUI.label("", 14, PAL.MUTED)
	invite_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	invite_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	invite_note.visible = false
	actions.add_child(invite_note)
	have_code_button = XoriaUI.button("Have a code?", true, false, 44)
	have_code_button.flat = true
	have_code_button.accessibility_name = "Have a code?"
	have_code_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	have_code_button.pressed.connect(func() -> void: have_code_pressed.emit())
	actions.add_child(have_code_button)
	_size_cards()


## Phone portrait: the cards fill the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	_panel_width = 366.0 if on else 560.0
	_size_cards()


func _size_cards() -> void:
	for c in _cards:
		XoriaUI.keep_within(self, c, _panel_width)
	invite_button.custom_minimum_size.y = 52
	XoriaUI.keep_within(self, invite_button, _panel_width)


func _card() -> PanelContainer:
	var panel := XoriaUI.glass_panel(24, 18, 18)
	_cards.append(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	_col.add_child(panel)
	return panel


## Fills the list from the lobby.
func show_lobby(lobby: XoriaNearbyLobby) -> void:
	for list: VBoxContainer in [games_rows, friend_rows]:
		for row in list.get_children():
			list.remove_child(row)
			row.queue_free()
	if not waiting_code.is_empty():
		var w := make_row(XoriaIcon.SHARE, PAL.MUTED, "Invite sent", "Waiting for your friend")
		var show := XoriaUI.button("Show", true, false, 44)
		show.accessibility_name = "Show the invite"
		show.pressed.connect(func() -> void: waiting_pressed.emit())
		w.add_child(show)
		w.set_meta("waiting", show)
		games_rows.add_child(wrap_row(w))
	var playing := {}
	for game_id in games_in_order(lobby):
		playing[lobby.games.friend_of(game_id)] = true
		if games_rows.get_child_count() < MAX_GAMES:
			games_rows.add_child(wrap_row(_game_row(lobby, game_id)))
	for f in lobby.friend_list():
		if not playing.has(f[0]):
			friend_rows.add_child(wrap_row(_friend_row(lobby, f[0], f[1])))
	games_rows.visible = games_rows.get_child_count() > 0
	friend_rows.visible = friend_rows.get_child_count() > 0
	empty_label.visible = not games_rows.visible and not friend_rows.visible


## The games that wait on this player (or have ended) first, then the rest,
## each most recently played first.
static func games_in_order(lobby: XoriaNearbyLobby) -> PackedStringArray:
	var mine := PackedStringArray()
	var rest := PackedStringArray()
	for id in lobby.games.ids():
		if lobby.games.is_my_turn(id) or not lobby.games.ending(id).is_empty():
			mine.append(id)
		else:
			rest.append(id)
	mine.append_array(rest)
	return mine


func _game_row(lobby: XoriaNearbyLobby, game_id: String) -> HBoxContainer:
	var friend_id := lobby.games.friend_of(game_id)
	var who := lobby.games.friend_name(game_id)
	var here := lobby.is_near(friend_id) or lobby.transport.peers().has(friend_id)
	var theirs := R.RING if lobby.games.my_mark(game_id) == R.CROSS else R.CROSS
	var gap := lobby.version_gap(friend_id) if here else 0
	var ended := not lobby.games.ending(game_id).is_empty()
	var opens := ended or (lobby.can_reach(friend_id) and gap == 0)
	var my_turn := lobby.games.is_my_turn(game_id) and not ended
	var sub := away_line(Time.get_unix_time_from_system() - lobby.games.last_played(game_id))
	if ended:
		sub = "Finished"
	elif gap != 0:
		sub = update_line(gap)
	elif opens:
		sub = "Your turn" if my_turn else "Their turn"
	var row := make_row(XoriaIcon.CROSS if theirs == R.CROSS else XoriaIcon.RING,
		PAL.colour_of(theirs), who, sub, my_turn and opens)
	row.set_meta("game", game_id)
	if opens:
		if not here and not my_turn and not ended:
			_add_remind(row, friend_id, who)
		var go := XoriaUI.button("Play" if my_turn else "Open", true, my_turn, 44)
		go.custom_minimum_size.x = 84
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		go.accessibility_name = ("Play your turn with %s" if my_turn else "Open the game with %s") % who
		go.pressed.connect(func() -> void: continue_pressed.emit(game_id))
		row.add_child(go)
		row.set_meta("continue", go)
	elif not here:
		# No way to reach this friend, so the game can only wait or go.
		var remove := XoriaUI.button("Remove", false, false, 44)
		remove.accessibility_name = "Remove the game with %s" % who
		remove.pressed.connect(func() -> void: remove_pressed.emit(game_id))
		row.add_child(remove)
		row.set_meta("remove", remove)
	return row


func _friend_row(lobby: XoriaNearbyLobby, id: String, who: String) -> HBoxContainer:
	var waiting := asking == id
	var gap := lobby.version_gap(id)
	var sub := "Asking…" if waiting else "Ready to play" if gap == 0 else update_line(gap)
	var row := make_row(XoriaIcon.UNKNOWN, PAL.MUTED, who, sub)
	if gap == 0:
		var play := XoriaUI.button("Play", not waiting, true, 44)
		play.custom_minimum_size.x = 84
		play.accessibility_name = "Play with %s" % who
		play.pressed.connect(func() -> void: play_pressed.emit(id))
		row.add_child(play)
		row.set_meta("play", play)
	row.set_meta("friend", id)
	return row


## Remind beside Their turn, for a friend who isn't there: a quiet word on
## the row's second line, so the name keeps its room on a phone.
func _add_remind(row: HBoxContainer, friend_id: String, friend_name: String) -> void:
	var done := reminded.has(friend_id)
	var remind := XoriaUI.button("Reminded" if done else "Remind", not done, false, 44)
	remind.accessibility_name = ("%s was reminded" if done else "Remind %s") % friend_name
	remind.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var bare := StyleBoxEmpty.new()
		bare.content_margin_left = 8
		bare.content_margin_right = 8
		remind.add_theme_stylebox_override(state, bare)
	remind.pressed.connect(func() -> void: remind_pressed.emit(friend_id))
	var words := row.get_child(1)
	var says := words.get_child(1) as Label
	says.autowrap_mode = TextServer.AUTOWRAP_OFF
	says.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 4)
	words.remove_child(says)
	line.add_child(says)
	line.add_child(remind)
	words.add_child(line)
	words.add_theme_constant_override("separation", -8)
	row.set_meta("remind", remind)


const NOBODY := "No games yet. Invite a friend, or have them open Play online next to you."
## The same in a build that only reaches friends through an invite or a code.
const NOBODY_ONLINE := "No games yet. Invite a friend to start one."


## The line under a friend who is away: when the game was last played, so
## two games with away friends can be told apart.
static func away_line(seconds_ago: float) -> String:
	if seconds_ago < 0.0 or seconds_ago > 3650.0 * 86400.0:
		return "Away"
	var days := int(seconds_ago / 86400.0)
	if days < 1:
		return "Away · played today"
	if days == 1:
		return "Away · played yesterday"
	if days < 14:
		return "Away · played %d days ago" % days
	if days < 60:
		return "Away · played %d weeks ago" % (days / 7)
	return "Away · played %d months ago" % (days / 30)


## The line under a friend whose game is another version: the older side
## updates.
static func update_line(gap: int) -> String:
	if gap > 0:
		return "Update Xoria to play together"
	if gap < 0:
		return "They need to update Xoria"
	return ""


## Shows a line under the list (an answer to an invite), or clears it.
func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


## Shows a line under Invite a friend (no internet, the relay busy), or clears it.
func show_invite_note(text: String) -> void:
	invite_note.text = text
	invite_note.visible = not text.is_empty()


func on_shown() -> void:
	invite_button.grab_focus()


## One row: the friend's mark (or a dotted ring), the name, a line under it
## (bright when it is this player's turn), then the button the caller adds.
static func make_row(icon_kind: int, icon_colour: Color, who: String, sub: String,
		bright: bool = false) -> HBoxContainer:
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
	var name_label := XoriaUI.label(who, 16, PAL.CREAM, 600)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_label)
	if not sub.is_empty():
		words.add_child(XoriaUI.label(sub, 13, PAL.CREAM if bright else PAL.MUTED, 600 if bright else 400))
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
