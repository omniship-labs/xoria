class_name XoriaMovesPanel
extends PanelContainer
## The story of the game so far, newest first, in a glass panel that opens
## above its button in the play view. A thread runs down through every move's
## mark, from one player's colour to the other's. The last move is a large card
## with a close-up of its land and where it sends the other player; a move that
## won a land or the game glows. The header counts the lands each side holds.
## Tapping a move flies to its land. The panel is as tall as its rows need, up
## to the room it is given.

signal close_pressed
## A move's row was tapped: fly to the land it was played in.
signal land_pressed(land: int)

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")
const WIDTH := 380.0
const ROW_HEIGHT := 56.0
const CARD_HEIGHT := 100.0
## How solid the panel is at least, so words stay easy to read over the world.
const SOLID := 0.9

var close_button: Button
## Lands held by cross and by ring.
var scores: Array[Label] = []
var empty_label: Label
var scroll: ScrollContainer
## The tallest the whole panel may be; set by the play view's layout.
var max_height := 400.0:
	set(v):
		max_height = v
		_fit()
var _list: VBoxContainer
## One row a move, in the order they were played.
var _rows: Array[_Row] = []
var _box: StyleBoxFlat
var _head: Control
var _session: XoriaGameSession


func _init() -> void:
	name = "Moves"
	_box = XoriaUI.glass(20, 12)
	add_theme_stylebox_override("panel", _box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_head = head
	col.add_child(head)
	head.add_child(Control.new())
	head.add_child(XoriaUI.title("Moves", 28))
	var tally := HBoxContainer.new()
	tally.add_theme_constant_override("separation", 6)
	tally.alignment = BoxContainer.ALIGNMENT_CENTER
	tally.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tally.tooltip_text = "Lands won"
	head.add_child(tally)
	for who in [R.CROSS, R.RING]:
		var mark := XoriaIcon.new(XoriaIcon.CROSS if who == R.CROSS else XoriaIcon.RING)
		mark.colour = PAL.colour_of(who)
		mark.custom_minimum_size = Vector2(16, 16)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tally.add_child(mark)
		var n := XoriaUI.label("0", 17, PAL.CREAM, 700)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		tally.add_child(n)
		scores.append(n)
	close_button = XoriaUI.icon_button(XoriaIcon.CLOSE, "Close moves")
	close_button.pressed.connect(func() -> void: close_pressed.emit())
	head.add_child(close_button)
	empty_label = XoriaUI.label("No marks yet. Every move shows up here.", 15, PAL.MUTED)
	empty_label.custom_minimum_size.y = MIN_EMPTY
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(empty_label)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The rows touch, so the thread through their marks is unbroken.
	_list.add_theme_constant_override("separation", 0)
	_list.minimum_size_changed.connect(func() -> void: _fit.call_deferred())
	scroll.add_child(_list)


const MIN_EMPTY := 56.0


## Opens or closes the panel.
func open(on: bool) -> void:
	if on == visible:
		return
	visible = on
	if on:
		_sync()
		scroll.scroll_vertical = 0
		XoriaUI.fade_in(self)


## Shows this game's moves. Rows are only made while the panel is open.
func show_moves(session: XoriaGameSession) -> void:
	_session = session
	if visible:
		_sync()


## What a move did, for its row: "Wisp", "Wisp won the land", "You won the
## game". i counts from 0.
static func headline(session: XoriaGameSession, i: int) -> String:
	var b := session.board()
	var who := R.CROSS if i % 2 == 0 else R.RING
	var player := XoriaHud.seat_name(session, session.seat_of(who))
	# A swap of sides, right after the first move, has a board of its own.
	var at := i + (1 if b.swapped and i > 0 else 0)
	var before := session.record.board_at(at)
	var after := session.record.board_at(at + 1)
	var land := R.land_of(b.moves[i])
	if after.winner == who:
		return player + " won the game!"
	if before.land_owner[land] == R.NONE and after.land_owner[land] == who:
		return player + " won a land!"
	if before.land_owner[land] == R.NONE and after.land_owner[land] == R.TIED:
		return player + " tied the land"
	return player


## Where move i sends the other player: "Wisp goes to the top land", "You can
## play anywhere", or "" when the game ended.
static func sends(session: XoriaGameSession, i: int) -> String:
	var b := session.board()
	var after := session.record.board_at(i + 1 + (1 if b.swapped and i > 0 else 0))
	if after.is_over():
		return ""
	var next := XoriaHud.seat_name(session, session.seat_of(after.to_move))
	var you := next == "You"
	if after.sent_to == R.ANY_LAND:
		return "%s can play anywhere" % next
	return "%s %s to the %s land" % [next, "go" if you else "goes", XoriaHud.PLACES[after.sent_to]]


## The words on each row, in the order played, for tests and screen readers.
func row_texts() -> Array[String]:
	var out: Array[String] = []
	for row in _rows:
		out.append(row.accessibility_name)
	return out


func rows() -> Array[_Row]:
	return _rows


## Brings the rows in line with the game: only what changed is made again, so
## a move adds one row and an undo takes one away.
func _sync() -> void:
	if _session == null:
		return
	_box.bg_color = Color(PAL.GLASS, maxf(PAL.GLASS.a, SOLID))
	var moves := _session.board().moves
	var same := 0
	var heads: Array[String] = []
	for i in moves.size():
		heads.append(headline(_session, i))
	while same < mini(_rows.size(), moves.size()) \
			and _rows[same].move == moves[same] and _rows[same].head == heads[same]:
		same += 1
	var grew := moves.size() > _rows.size()
	while _rows.size() > same:
		var gone: _Row = _rows.pop_back()
		_list.remove_child(gone)
		gone.queue_free()
	var swapped := 1 if _session.board().swapped else 0
	for i in range(same, moves.size()):
		var who := R.CROSS if i % 2 == 0 else R.RING
		var row := _Row.new(i, moves[i], who, heads[i],
			_session.seat_of(who) == _session.computer_seat,
			_session.record.board_at(i + 1 + (swapped if i > 0 else 0)))
		row.pressed.connect(func() -> void: land_pressed.emit(R.land_of(row.move)))
		_rows.append(row)
		_list.add_child(row)
		_list.move_child(row, 0)
	for i in _rows.size():
		var latest := i == _rows.size() - 1
		_rows[i].show_as(latest, i == 0, sends(_session, i) if latest else "")
	if grew and not _rows.is_empty():
		_rows[-1].arrive.call_deferred()
	var b := _session.board()
	for k in 2:
		var held := 0
		for owner in b.land_owner:
			held += 1 if owner == [R.CROSS, R.RING][k] else 0
		scores[k].text = str(held)
	empty_label.visible = moves.is_empty()
	scroll.visible = not moves.is_empty()
	if grew:
		scroll.scroll_vertical = 0
	_fit.call_deferred()


## As tall as the rows, up to max_height; then the rows scroll.
func _fit() -> void:
	if scroll == null:
		return
	var around := _box.get_minimum_size().y + _head.get_combined_minimum_size().y + 6.0
	scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y,
		maxf(CARD_HEIGHT, max_height - around))
	reset_size()


## One move: a mark on the thread and its words. The last one is a card with a
## close-up of its land and where it sends the other player.
class _Row:
	extends Button

	## Where the thread runs, from the row's left edge.
	const THREAD_X := 30.0

	var move := 0
	var head := ""
	var who := 0
	var computer := false
	var board: XoriaBoard
	var latest := false
	var oldest := false
	var _sends := ""
	var _inner: MarginContainer
	var _disc: _Disc
	var _land: _Land
	var _built := false

	func _init(i: int, mv: int, player: int, headline_text: String, is_computer: bool,
			after: XoriaBoard) -> void:
		move = mv
		who = player
		head = headline_text
		computer = is_computer
		board = after
		set_meta("number", i + 1)
		focus_mode = Control.FOCUS_NONE
		# Dragging a row scrolls the list.
		mouse_filter = Control.MOUSE_FILTER_PASS
		accessibility_name = "%d. %s: %s" % [i + 1, headline_text, XoriaHud.describe(mv)]

	## A move that won a land or the game.
	func big() -> bool:
		return head.ends_with("!")

	func show_as(is_latest: bool, is_oldest: bool, sends_text: String) -> void:
		oldest = is_oldest
		queue_redraw()
		if _built and latest == is_latest and _sends == sends_text:
			return
		_built = true
		latest = is_latest
		_sends = sends_text
		if _inner:
			remove_child(_inner)
			_inner.queue_free()
		_build()
		_style()

	func _build() -> void:
		var col := XoriaPalette.colour_of(who)
		_inner = MarginContainer.new()
		_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var disc_size := 44.0 if latest else 34.0
		_inner.add_theme_constant_override("margin_left", roundi(THREAD_X - disc_size * 0.5))
		_inner.add_theme_constant_override("margin_right", 10)
		_inner.add_theme_constant_override("margin_top", 10 if latest else 6)
		_inner.add_theme_constant_override("margin_bottom", 10 if latest else 6)
		_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_inner)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inner.add_child(line)
		_disc = _Disc.new(who, disc_size)
		_disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(_disc)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 1)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(words)
		var name_colour := XoriaPalette.COMPUTER if computer else XoriaPalette.CREAM
		words.add_child(XoriaUI.label(head, 17 if latest else 15, name_colour, 700 if latest or big() else 600))
		var place := XoriaHud.describe(move)
		words.add_child(XoriaUI.label(place.left(1).to_upper() + place.substr(1), 13,
			XoriaPalette.MUTED, 500))
		if latest and _sends != "":
			# In the colour of the player it sends.
			words.add_child(XoriaUI.label(_sends, 13, XoriaPalette.colour_of(3 - who), 700))
		_land = null
		if latest:
			_land = _Land.new(board, move, who)
			_land.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(_land)
		else:
			var number := XoriaUI.label(str(get_meta("number")), 13, Color(col, 0.9), 700)
			number.autowrap_mode = TextServer.AUTOWRAP_OFF
			number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(number)
		_inner.minimum_size_changed.connect(_grow)
		_grow()

	## The row is as tall as its words, which wrap at larger text sizes.
	func _grow() -> void:
		custom_minimum_size.y = maxf(CARD_HEIGHT if latest else ROW_HEIGHT,
			_inner.get_combined_minimum_size().y)

	## The last move is a glowing card; an earlier win keeps a wash of colour.
	func _style() -> void:
		var col := XoriaPalette.colour_of(who)
		var normal: StyleBox = StyleBoxEmpty.new()
		if latest or big():
			var box := _row_box(Color(col, 0.22 if big() else 0.12), Color(col, 0.85 if latest else 0.4))
			if latest:
				box.shadow_color = Color(col, 0.35 if big() else 0.18)
				box.shadow_size = 12 if big() else 7
			normal = box
		add_theme_stylebox_override("normal", normal)
		var lit := _row_box(Color(col, 0.24), Color(col, 0.7))
		for state in ["hover", "pressed", "hover_pressed"]:
			add_theme_stylebox_override(state, lit)

	## The new move's mark is drawn in as its card appears.
	func arrive() -> void:
		if not is_inside_tree():
			return
		XoriaUI.fade_in(self, 0.3)
		for part in [_disc, _land]:
			if part:
				part.set_meta("pop", 0.0)
				XoriaUI.ease_value(part, "pop", 1.0, part.set_pop, 0.45)

	func _draw() -> void:
		# The thread: half way to the newer move above and the older one below,
		# each half fading towards the other player's colour.
		var mine := XoriaPalette.colour_of(who)
		var mid := mine.lerp(XoriaPalette.colour_of(3 - who), 0.5)
		var y := size.y * 0.5
		if not latest:
			draw_polyline_colors(PackedVector2Array([Vector2(THREAD_X, 0), Vector2(THREAD_X, y)]),
				PackedColorArray([mid, mine]), 3.0)
		if not oldest:
			draw_polyline_colors(PackedVector2Array([Vector2(THREAD_X, y), Vector2(THREAD_X, size.y)]),
				PackedColorArray([mine, mid]), 3.0)

	static func _row_box(fill: Color, edge: Color) -> StyleBoxFlat:
		var box := XoriaUI.pill(fill, edge, 0)
		box.set_corner_radius_all(16)
		return box


## A player's mark in a glowing disc, on the thread.
class _Disc:
	extends Control

	var who := 0
	var pop := 1.0

	func _init(player: int, side: float) -> void:
		who = player
		custom_minimum_size = Vector2(side, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_pop(v: float) -> void:
		pop = v
		queue_redraw()

	func _draw() -> void:
		var col := XoriaPalette.colour_of(who)
		var r := minf(size.x, size.y) * 0.5
		var box := StyleBoxFlat.new()
		box.bg_color = Color(XoriaPalette.GLASS, 1.0)
		box.border_color = col
		box.set_border_width_all(2)
		box.set_corner_radius_all(roundi(r))
		box.corner_detail = 12
		box.shadow_color = Color(col, 0.45)
		box.shadow_size = roundi(r * 0.4)
		draw_style_box(box, Rect2(size * 0.5 - Vector2(r, r), Vector2(r, r) * 2.0))
		XoriaIcon.draw_mark(self, size * 0.5, r * 0.55 * pop, who == XoriaRules.CROSS, col,
			maxf(2.5, r * 0.2))


## A close-up of the land a move was played in, as it stood after the move: the
## new mark on a pale disc, and a big mark once the land is won.
class _Land:
	extends Control

	var board: XoriaBoard
	var move := 0
	var who := 0
	var pop := 1.0

	func _init(after: XoriaBoard, mv: int, player: int) -> void:
		board = after
		move = mv
		who = player
		custom_minimum_size = Vector2(76, 76)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_pop(v: float) -> void:
		pop = v
		queue_redraw()

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var origin := (size - Vector2(side, side)) * 0.5
		var cell := side / 3.0
		var land := XoriaRules.land_of(move)
		var holder := board.land_owner[land]
		var won := holder == XoriaRules.CROSS or holder == XoriaRules.RING
		for f in 9:
			var at := origin + Vector2(f % 3, f / 3) * cell
			var tile := StyleBoxFlat.new()
			tile.bg_color = Color(XoriaPalette.MAP_LAND, 0.6)
			tile.set_corner_radius_all(6)
			if f == XoriaRules.field_of(move):
				tile.bg_color = Color(XoriaPalette.colour_of(who), 0.38)
				tile.border_color = XoriaPalette.colour_of(who)
				tile.set_border_width_all(1)
			draw_style_box(tile, Rect2(at, Vector2(cell, cell)).grow(-1.5))
			var owner := board.field_owner(land, f)
			if owner == XoriaRules.CROSS or owner == XoriaRules.RING:
				var here := f == XoriaRules.field_of(move)
				var col := XoriaPalette.colour_of(owner)
				XoriaIcon.draw_mark(self, at + Vector2(cell, cell) * 0.5,
					cell * 0.34 * (pop if here else 1.0), owner == XoriaRules.CROSS,
					Color(col, 0.3) if won else col, maxf(1.8, cell * 0.14))
		if won:
			XoriaIcon.draw_mark(self, origin + Vector2(side, side) * 0.5, side * 0.38 * pop,
				holder == XoriaRules.CROSS, XoriaPalette.colour_of(holder), side * 0.1)
