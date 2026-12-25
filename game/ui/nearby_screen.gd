class_name XoriaNearbyScreen
extends Control
## Play online (UX spec; canvas board "Phone: play online"). One screen for
## every game with a friend on their own device: Ready to play lists the
## friends the game can reach right now, each with Play; Your games lists the
## games with friends, each with Continue while its friend can be reached (and
## a row for an invite still waiting); Invite a friend sends a link, and Have a
## code? opens the code screen. Whether a friend is on the same network or
## reached over the internet is never shown (Decision, 18 Dec). Everyone on
## this screen is visible to friends close by: there is no Host or Join. Fits
## a small phone (393 by 700) with no scrolling.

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
## Ready to play: one row per friend, with its Play button in meta "play".
var friend_rows: VBoxContainer
var games_rows: VBoxContainer
## Friends reminded since Play online opened (friend id -> true): their
## Remind button says Reminded.
var reminded := {}
var looking_label: Label
## A short line on the friends card: nobody yet, or an answer to an invite.
var note_label: Label
var friends_card: PanelContainer
var games_card: PanelContainer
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

	friends_card = _card()
	var head := HBoxContainer.new()
	var h := XoriaUI.label("Ready to play", 16, PAL.CREAM, 600)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h)
	looking_label = XoriaUI.label("Looking…", 13, PAL.MUTED, 500)
	# One line: a wrapping label in a row shrinks to a letter a line.
	looking_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	looking_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(looking_label)
	friends_card.get_child(0).add_child(head)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	friends_card.get_child(0).add_child(note_label)
	friend_rows = VBoxContainer.new()
	friend_rows.add_theme_constant_override("separation", 8)
	friends_card.get_child(0).add_child(friend_rows)

	games_card = _card()
	games_card.get_child(0).add_child(XoriaUI.label("Your games", 16, PAL.CREAM, 600))
	games_rows = VBoxContainer.new()
	games_rows.add_theme_constant_override("separation", 8)
	games_card.get_child(0).add_child(games_rows)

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
	resized.connect(_fit_rows)


## Phone portrait: the cards fill the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	_panel_width = 366.0 if on else 560.0
	_size_cards()
	_fit_rows()


## Moves a row's buttons to a line of their own where the name and the buttons
## do not fit side by side (Remind and Continue on a narrow phone), and back
## where they do.
func _fit_rows() -> void:
	# The card's width less its padding and the row's.
	var wide := minf(_panel_width, size.x - 24.0) if size.x > 0.0 else _panel_width
	var room := wide - 36.0 - 22.0
	for box in friend_rows.get_children() + games_rows.get_children():
		if box.is_queued_for_deletion() or not box.has_meta("under"):
			continue
		var row: HBoxContainer = box.get_meta("row")
		var under: HFlowContainer = box.get_meta("under")
		var buttons := row.get_children().filter(func(c: Node) -> bool: return c is Button) \
			+ under.get_children()
		var need := 0.0
		for c: Control in row.get_children().filter(func(c: Node) -> bool: return not c is Button) + buttons:
			need += c.get_combined_minimum_size().x + 12.0
		var home: Container = under if need - 12.0 > room else row
		for b: Button in buttons:
			if b.get_parent() != home:
				b.get_parent().remove_child(b)
				home.add_child(b)
		under.visible = home == under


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
			play.accessibility_name = "Play with %s" % f[1]
			play.pressed.connect(func() -> void: play_pressed.emit(id))
			row.add_child(play)
			row.set_meta("play", play)
		row.set_meta("friend", id)
		friend_rows.add_child(wrap_row(row))
	if list.is_empty() and note_label.text.is_empty():
		note_label.text = NOBODY
	elif not list.is_empty() and note_label.text == NOBODY:
		note_label.text = ""
	note_label.visible = not note_label.text.is_empty()

	for row in games_rows.get_children():
		games_rows.remove_child(row)
		row.queue_free()
	var rows := 0
	if not waiting_code.is_empty():
		var w := make_row(XoriaIcon.SHARE, PAL.MUTED, "Invite sent", false, "Waiting for your friend")
		w.get_child(1).get_child(0).get_child(1).visible = false # no dot: nobody yet
		var show := XoriaUI.button("Show", true, false, 44)
		show.accessibility_name = "Show the invite"
		show.pressed.connect(func() -> void: waiting_pressed.emit())
		w.add_child(show)
		w.set_meta("waiting", show)
		games_rows.add_child(wrap_row(w))
		rows += 1
	var online := lobby.transport.peers()
	for game_id in lobby.games.ids():
		if rows >= MAX_GAMES:
			break
		var friend_id := lobby.games.friend_of(game_id)
		var here := lobby.is_near(friend_id) or online.has(friend_id)
		var theirs := R.RING if lobby.games.my_mark(game_id) == R.CROSS else R.CROSS
		var gap := lobby.version_gap(friend_id) if here else 0
		var reach := lobby.can_reach(friend_id) and gap == 0
		var sub := away_line(Time.get_unix_time_from_system() - lobby.games.last_played(game_id))
		if gap != 0:
			sub = update_line(gap)
		elif reach:
			sub = "Your turn" if lobby.games.is_my_turn(game_id) else "Their turn"
		var row := make_row(XoriaIcon.CROSS if theirs == R.CROSS else XoriaIcon.RING,
			PAL.colour_of(theirs), lobby.games.friend_name(game_id), here and gap == 0, sub)
		row.set_meta("game", game_id)
		if reach:
			var cont := XoriaUI.button("Continue", true, true, 44)
			cont.accessibility_name = "Continue with %s" % lobby.games.friend_name(game_id)
			cont.pressed.connect(func() -> void: continue_pressed.emit(game_id))
			row.add_child(cont)
			row.set_meta("continue", cont)
			if not here and lobby.transport.known_peers().has(friend_id):
				_add_remind(row, friend_id, lobby.games.friend_name(game_id))
		elif not here:
			# A friend who is away can't be reached, so the game can only wait
			# or go.
			var remove := XoriaUI.button("Remove", false, false, 44)
			remove.accessibility_name = "Remove the game with %s" % lobby.games.friend_name(game_id)
			remove.pressed.connect(func() -> void: remove_pressed.emit(game_id))
			row.add_child(remove)
			row.set_meta("remove", remove)
		games_rows.add_child(wrap_row(row))
		rows += 1
	games_card.visible = rows > 0
	_fit_rows()


## Remind before Continue for a friend far away who is away.
func _add_remind(row: HBoxContainer, friend_id: String, friend_name: String) -> void:
	var done := reminded.has(friend_id)
	var remind := XoriaUI.button("Reminded" if done else "Remind", not done, false, 44)
	remind.accessibility_name = ("%s was reminded" if done else "Remind %s") % friend_name
	remind.pressed.connect(func() -> void: remind_pressed.emit(friend_id))
	row.add_child(remind)
	row.move_child(remind, row.get_child_count() - 2)
	row.set_meta("remind", remind)


## The line on Ready to play while nobody can be reached yet.
const NOBODY := "Friends close by show up here when they open Play online too. Far away? Invite them below."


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


## Shows a line on the friends card (an answer to an invite), or clears it.
func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


## Shows a line under Invite a friend (no internet, the relay busy), or clears it.
func show_invite_note(text: String) -> void:
	invite_note.text = text
	invite_note.visible = not text.is_empty()


func on_shown() -> void:
	invite_button.grab_focus()


## One row: the mark (or a dotted ring), the name with a dot (green when the
## friend can be reached now), a line under it, then the button the caller adds.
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
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 6)
	box.add_child(lines)
	lines.add_child(row)
	var under := HFlowContainer.new()
	under.alignment = FlowContainer.ALIGNMENT_END
	under.add_theme_constant_override("h_separation", 8)
	under.add_theme_constant_override("v_separation", 6)
	under.visible = false
	lines.add_child(under)
	box.set_meta("row", row)
	box.set_meta("under", under)
	return box


## A small round dot.
class _Dot:
	extends Control
	var colour := Color.WHITE

	func _draw() -> void:
		XoriaCrisp.circle(self, size * 0.5, minf(size.x, size.y) * 0.5, colour)
