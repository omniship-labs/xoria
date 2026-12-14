class_name XoriaHud
extends Control
## The play view's controls in local play (issue #22, features 7 and 11), laid
## out as on the mockup "Play view": a chip for each player at the top corners,
## the overview map at the top centre, a confirm bar at the bottom centre while
## a move is previewed, the menu button at the bottom left, and a column of
## round buttons at the bottom right (whole world, fly to your land, undo, the
## move list). Every other tap passes through to the board.

signal undo_pressed
signal menu_pressed
signal place_pressed
signal cancel_pressed
signal world_pressed
signal recentre_pressed
## Swap rule: the player to move chose to switch sides.
signal swap_pressed

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")

## Where a land is, for the confirm bar. Place names are for the team only.
const LAND_WORDS := ["the top left", "the top", "the top right", "the left", "the middle",
	"the right", "the bottom left", "the bottom", "the bottom right"]

var chips: Array[_Chip] = []
var map: XoriaMiniMap
var confirm_bar: PanelContainer
var confirm_label: Label
var place_button: Button
var cancel_button: Button
var menu_button: Button
var world_button: Button
var recentre_button: Button
var undo_button: Button
var moves_button: Button
## Swap rule: "Swap sides", at the bottom centre right after cross's first
## move, while no move is being placed.
var swap_button: Button
var _can_swap := false
var move_list: ItemList
var _list_panel: PanelContainer
var map_box: PanelContainer
var column: BoxContainer
var _dock: MarginContainer
var _bar_row: BoxContainer
var _portrait := false
var _turn_text := ""


func _init() -> void:
	name = "Hud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Player chips in the top corners.
	for seat in 2:
		var chip := _Chip.new(seat)
		chip.resized.connect(_layout)
		add_child(chip)
		chips.append(chip)

	# The overview map at the top centre.
	map_box = PanelContainer.new()
	map_box.add_theme_stylebox_override("panel", XoriaUI.glass(16, 10))
	map_box.resized.connect(_layout)
	map_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = XoriaMiniMap.new(116)
	map_box.add_child(map)
	add_child(map_box)

	# The confirm bar at the bottom centre: what the move does, Cancel, Place.
	var dock := MarginContainer.new()
	_dock = dock
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.add_theme_constant_override("margin_bottom", 24)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	confirm_bar = PanelContainer.new()
	var bar_box := XoriaUI.glass(20, 16)
	bar_box.content_margin_left = 22
	bar_box.content_margin_right = 18
	confirm_bar.add_theme_stylebox_override("panel", bar_box)
	confirm_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	confirm_bar.visible = false
	dock.add_child(confirm_bar)
	var bar_row := BoxContainer.new()
	_bar_row = bar_row
	bar_row.add_theme_constant_override("separation", 20)
	confirm_bar.add_child(bar_row)
	confirm_label = XoriaUI.label("", 16, PAL.CREAM, 500)
	confirm_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	confirm_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_row.add_child(confirm_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	bar_row.add_child(buttons)
	cancel_button = XoriaUI.button("Cancel", true, false, 44)
	cancel_button.custom_minimum_size.x = 104
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.pressed.connect(func() -> void: cancel_pressed.emit())
	place_button = XoriaUI.button("Place", true, true, 44)
	place_button.custom_minimum_size.x = 104
	place_button.focus_mode = Control.FOCUS_NONE
	place_button.pressed.connect(func() -> void: place_pressed.emit())
	buttons.add_child(cancel_button)
	buttons.add_child(place_button)
	swap_button = XoriaUI.button("Swap sides", true, false, 48)
	swap_button.custom_minimum_size.x = 160
	swap_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	swap_button.focus_mode = Control.FOCUS_NONE
	swap_button.tooltip_text = "Take the cross and its first mark; the other player plays the ring"
	swap_button.visible = false
	swap_button.pressed.connect(func() -> void: swap_pressed.emit())
	dock.add_child(swap_button)

	# The menu button at the bottom left.
	menu_button = XoriaUI.icon_button(XoriaIcon.MENU, "Menu")
	menu_button.pressed.connect(func() -> void: menu_pressed.emit())
	add_child(menu_button)

	# The round buttons at the bottom right.
	column = BoxContainer.new()
	column.vertical = true
	column.add_theme_constant_override("separation", 10)
	column.resized.connect(_layout)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	world_button = XoriaUI.icon_button(XoriaIcon.ZOOM_OUT, "Zoom out to the whole world")
	world_button.pressed.connect(func() -> void: world_pressed.emit())
	recentre_button = XoriaUI.icon_button(XoriaIcon.TARGET, "Fly to the land you play in")
	recentre_button.pressed.connect(func() -> void: recentre_pressed.emit())
	undo_button = XoriaUI.icon_button(XoriaIcon.UNDO, "Undo the last move")
	undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	moves_button = XoriaUI.icon_button(XoriaIcon.LIST, "The moves so far")
	moves_button.toggle_mode = true
	moves_button.toggled.connect(func(on: bool) -> void: _list_panel.visible = on)
	for b in [world_button, recentre_button, undo_button, moves_button]:
		column.add_child(b)

	# The move list: a panel on the right, under Player 2's chip.
	_list_panel = XoriaUI.glass_panel(20, 16, 18)
	_list_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_list_panel.offset_left = -360
	_list_panel.offset_right = -24
	_list_panel.offset_top = 104
	_list_panel.offset_bottom = -260
	_list_panel.visible = false
	add_child(_list_panel)
	var col := VBoxContainer.new()
	_list_panel.add_child(col)
	col.add_child(XoriaUI.title("Moves", 28))
	move_list = ItemList.new()
	move_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	move_list.focus_mode = Control.FOCUS_NONE
	move_list.add_theme_font_override("font", PAL.reading(500))
	move_list.add_theme_font_size_override("font_size", 15)
	move_list.add_theme_color_override("font_color", PAL.CREAM)
	move_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	col.add_child(move_list)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


## Places the corner pieces 24 px in from the edges.
func _layout() -> void:
	if chips.size() < 2 or column == null:
		return
	var w := size.x
	var h := size.y
	var m := 12.0 if _portrait else 24.0
	chips[0].position = Vector2(m, m)
	chips[1].position = Vector2(w - chips[1].size.x - m, m)
	# In portrait the map sits under the chips; on wide screens between them.
	var map_y := m + chips[0].size.y + 10.0 if _portrait else m
	map_box.position = Vector2((w - map_box.size.x) * 0.5, map_y)
	menu_button.position = Vector2(m, h - m - menu_button.size.y)
	column.position = Vector2(w - m - column.size.x, h - m - column.size.y)
	if _portrait:
		_list_panel.offset_top = map_y + map_box.size.y + 10.0


## Phone portrait (UX spec, Layout; canvas board PhoneTop): chips across the
## top with the map under them, and everything you press in the bottom third,
## within thumb reach: the confirm bar full width above a row with the menu on
## the left and the round buttons on the right.
func set_portrait(on: bool) -> void:
	_portrait = on
	map.custom_minimum_size = Vector2.ONE * (96.0 if on else 116.0)
	column.vertical = not on
	column.reset_size()
	_bar_row.vertical = on
	_bar_row.add_theme_constant_override("separation", 12 if on else 20)
	confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if on else HORIZONTAL_ALIGNMENT_LEFT
	confirm_bar.size_flags_horizontal = Control.SIZE_FILL if on else Control.SIZE_SHRINK_CENTER
	for side in ["left", "right"]:
		_dock.add_theme_constant_override("margin_" + side, 12 if on else 0)
	_dock.add_theme_constant_override("margin_bottom", 12 + 44 + 12 if on else 24)
	for b in [cancel_button, place_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	(cancel_button.get_parent() as HBoxContainer).size_flags_horizontal = \
		Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	if on:
		_list_panel.set_anchor(SIDE_LEFT, 0.0)
		_list_panel.offset_left = 12
		_list_panel.offset_right = -12
		_list_panel.offset_bottom = -80
	else:
		_list_panel.set_anchor(SIDE_LEFT, 1.0)
		_list_panel.offset_left = -360
		_list_panel.offset_right = -24
		_list_panel.offset_top = 104
		_list_panel.offset_bottom = -260
	_layout.call_deferred()


## Lands and fields are named by the number keys that reach them (1 to 9, top
## left to bottom right); lands carry no names in play (UX spec).
static func describe(move: int) -> String:
	return "land %d, field %d" % [R.land_of(move) + 1, R.field_of(move) + 1]


## What a move would do, for the confirm bar: where it sends the other player.
static func consequence(session: XoriaGameSession, move: int) -> String:
	var b := session.board()
	var next := b.play(move)
	if next == null:
		return ""
	if next.is_over():
		return "Ends the game"
	var who := seat_name(session, session.seat_of(next.to_move), false)
	if next.sent_to == R.ANY_LAND:
		return "%s may play anywhere" % who
	return "Sends %s to %s" % [who, LAND_WORDS[next.sent_to]]


## A seat's name: "Player 1" and "Player 2" on one device; against the
## computer "You" and "The computer" (lower case inside a sentence).
static func seat_name(session: XoriaGameSession, seat: int, capital: bool = true) -> String:
	if session.is_nearby():
		if seat == session.friend_seat:
			return session.friend_name
		return "You" if capital else "you"
	if not session.is_vs_computer():
		return "Player %d" % (seat + 1)
	if seat == session.computer_seat:
		return "The computer" if capital else "the computer"
	return "You" if capital else "you"


## Shows the confirm bar for a chosen move, or hides it (move -1).
func show_confirm(session: XoriaGameSession, move: int) -> void:
	confirm_bar.visible = move >= 0
	if move >= 0:
		confirm_label.text = consequence(session, move)
	swap_button.visible = _can_swap and not confirm_bar.visible


## Whose turn it is, or once the game is over, who won: "Player 1",
## "Player 2 wins" or "Draw".
func turn_text() -> String:
	return _turn_text


## Shows the state of a game: whose turn, whether undo can be used, the moves.
## thinking: the computer is thinking about its move.
func refresh(session: XoriaGameSession, locked: bool, thinking: bool = false) -> void:
	var b := session.board()
	map.board = b
	var over := b.is_over()
	for seat in 2:
		var mark := session.seat_marks[seat]
		var status := "Waiting"
		var active := false
		var is_computer := seat == session.computer_seat
		if over:
			status = "Draw" if b.winner == R.TIED else ("Wins" if b.winner == mark else "")
			active = b.winner == mark
		elif b.to_move == mark:
			status = "Thinking" if is_computer else ("Their move" if seat == session.friend_seat \
				else "Your move")
			active = true
		chips[seat].name_label.text = seat_name(session, seat)
		chips[seat].set_portrait(XoriaPortraits.for_level(session.computer_level) if is_computer else null)
		chips[seat].show_state(mark, status, active)
		chips[seat].set_thinking(is_computer and thinking and not over)
	if over:
		if b.winner == R.TIED:
			_turn_text = "Draw"
		elif session.is_vs_computer():
			_turn_text = "The computer wins" if session.seat_of(b.winner) == session.computer_seat \
				else "You win"
		elif session.is_nearby():
			_turn_text = "%s wins" % session.friend_name \
				if session.seat_of(b.winner) == session.friend_seat else "You win"
		else:
			_turn_text = "Player %d wins" % (session.seat_of(b.winner) + 1)
	else:
		_turn_text = seat_name(session, session.seat_of(b.to_move))
	undo_button.disabled = locked or not session.can_undo() or over
	recentre_button.disabled = over
	if over or locked:
		confirm_bar.visible = false
	_can_swap = session.can_swap() and not locked and not thinking
	swap_button.visible = _can_swap and not confirm_bar.visible
	move_list.clear()
	for i in b.moves.size():
		var mv := b.moves[i]
		var who := R.CROSS if i % 2 == 0 else R.RING
		var idx := move_list.add_item("%d.  %s  %s" % [i + 1, seat_name(session, session.seat_of(who)), describe(mv)])
		move_list.set_item_custom_fg_color(idx, PAL.colour_of(who))
	if move_list.item_count > 0:
		move_list.ensure_current_is_visible()
		move_list.select(move_list.item_count - 1)


## A player's chip: a glass pill with a dark circle holding their mark, their
## name and whether it's their move. The player to move gets an edge and a
## glow in their colour. Player 2's chip is mirrored, the mark on the right.
class _Chip:
	extends PanelContainer

	var seat := 0
	var icon: XoriaIcon
	var name_label: Label
	var status_label: Label
	var _box: StyleBoxFlat
	var _pulse: Tween
	var thinking := false
	## The computer player's picture, when there is one (XoriaPortraits).
	var portrait: TextureRect

	func _init(s: int) -> void:
		seat = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box = XoriaUI.pill(XoriaPalette.GLASS, XoriaPalette.GLASS_EDGE, 8)
		_box.content_margin_top = 8
		_box.content_margin_bottom = 8
		_box.content_margin_left = 8 if seat == 0 else 20
		_box.content_margin_right = 20 if seat == 0 else 8
		add_theme_stylebox_override("panel", _box)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var circle := Panel.new()
		circle.custom_minimum_size = Vector2(40, 40)
		circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var round := StyleBoxFlat.new()
		round.bg_color = Color(0, 0, 0, 0.45)
		round.set_corner_radius_all(20)
		circle.add_theme_stylebox_override("panel", round)
		icon = XoriaIcon.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 9
		icon.offset_top = 9
		icon.offset_right = -9
		icon.offset_bottom = -9
		circle.add_child(icon)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label = XoriaUI.label("Player %d" % (seat + 1), 16, XoriaPalette.CREAM, 600)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		status_label = XoriaUI.label("", 13, XoriaPalette.MUTED, 500)
		status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		words.add_child(name_label)
		words.add_child(status_label)
		portrait = TextureRect.new()
		portrait.custom_minimum_size = Vector2(48, 48)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.visible = false
		if seat == 1:
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(portrait)
			row.add_child(words)
			row.add_child(circle)
		else:
			row.add_child(circle)
			row.add_child(words)
			row.add_child(portrait)

	## Shows a picture of the player, or hides it (null).
	func set_portrait(tex: Texture2D) -> void:
		portrait.texture = tex
		portrait.visible = tex != null

	## The computer thinking: its glow gathers and fades like a small storm
	## building (UX spec), until its mark goes down. The giant's own storm
	## comes with the giants' art.
	func set_thinking(on: bool) -> void:
		if on == thinking:
			return
		thinking = on
		if _pulse:
			_pulse.kill()
			_pulse = null
		if on:
			_pulse = create_tween().set_loops()
			_pulse.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_pulse.tween_property(_box, "shadow_size", 34, 0.7)
			_pulse.tween_property(_box, "shadow_size", 14, 0.7)
		else:
			_box.shadow_size = 22 if _box.get_border_width(SIDE_LEFT) == 2 else 18

	func show_state(mark: int, status: String, active: bool) -> void:
		var col := XoriaPalette.colour_of(mark)
		icon.kind = XoriaIcon.CROSS if mark == XoriaRules.CROSS else XoriaIcon.RING
		icon.colour = col
		status_label.text = status
		status_label.visible = status != ""
		if active:
			_box.border_color = col
			_box.set_border_width_all(2)
			_box.shadow_color = Color(col, 0.33)
			_box.shadow_size = 22
		else:
			_box.border_color = XoriaPalette.GLASS_EDGE
			_box.set_border_width_all(1)
			_box.shadow_color = Color(0, 0, 0, 0.28)
			_box.shadow_size = 18
		_box.shadow_offset = Vector2.ZERO
