class_name XoriaMovesPanel
extends PanelContainer
## The whole board, all 81 fields, in a glass panel that opens above its button
## in the play view, with a bar below to play the game back. Every mark carries
## the number of its move, the move being shown is lit, and a won land gets a
## big mark. The words under the board say what that move did. Tapping a land
## flies to it. The panel is as tall as the room it is given allows.

signal close_pressed
## A land on the board was tapped: fly there.
signal land_pressed(land: int)

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")
const WIDTH := 400.0
## The board never shrinks below this.
const MIN_BOARD := 200.0
## How solid the panel is at least, so it stays easy to read over the world.
const SOLID := 0.92
## Seconds a move is shown while the game plays back.
const STEP_SECONDS := 0.7

var close_button: Button
var play_button: Button
var board_view: _BigBoard
var bar: _Bar
var headline_label: Label
var detail_label: Label
## The move shown, counted from 1; 0 before the first.
var step := 0
## The tallest the whole panel may be; set by the play view's layout.
var max_height := 600.0:
	set(v):
		max_height = v
		_fit()
var _box: StyleBoxFlat
var _col: VBoxContainer
var _timer: Timer
var _session: XoriaGameSession
## The newest move when last looked, so a new one is followed.
var _count := 0


func _init() -> void:
	name = "Moves"
	_box = XoriaUI.glass(24, 12)
	add_theme_stylebox_override("panel", _box)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 8)
	add_child(_col)

	var head := HBoxContainer.new()
	_col.add_child(head)
	var pad := Control.new()
	pad.custom_minimum_size.x = XoriaUI.MIN_TOUCH
	head.add_child(pad)
	var title := XoriaUI.title("The whole board", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	close_button = XoriaUI.icon_button(XoriaIcon.CLOSE, "Close moves")
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(func() -> void: close_pressed.emit())
	head.add_child(close_button)

	board_view = _BigBoard.new()
	board_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board_view.land_tapped.connect(func(land: int) -> void: land_pressed.emit(land))
	_col.add_child(board_view)

	headline_label = XoriaUI.label("", 17, PAL.CREAM, 700)
	headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(headline_label)
	detail_label = XoriaUI.label("", 13, PAL.MUTED, 500)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(detail_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_col.add_child(row)
	play_button = XoriaUI.icon_button(XoriaIcon.PLAY, "Play the game back")
	play_button.pressed.connect(func() -> void: play(_timer.is_stopped()))
	row.add_child(play_button)
	bar = _Bar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.scrubbed.connect(func(n: int) -> void:
		play(false)
		show_step(n))
	row.add_child(bar)

	_timer = Timer.new()
	_timer.wait_time = STEP_SECONDS
	_timer.timeout.connect(advance)
	add_child(_timer)
	_col.minimum_size_changed.connect(func() -> void: _fit.call_deferred())


## Opens or closes the panel. It opens on the latest move.
func open(on: bool) -> void:
	if on == visible:
		return
	visible = on
	play(false)
	if on:
		step = _move_count()
		_count = step
		_show()
		XoriaUI.fade_in(self)


## Shows this game. Nothing is drawn while the panel is closed.
func show_moves(session: XoriaGameSession) -> void:
	_session = session
	if not visible:
		return
	var n := _move_count()
	# A new move or an undo jumps to the latest; other refreshes leave the
	# move the player is looking at.
	if n != _count:
		play(false)
		step = n
		_count = n
	_show()


func is_playing() -> bool:
	return not _timer.is_stopped()


## Starts or stops the replay. From the latest move it starts over.
func play(on: bool) -> void:
	var run := on and _move_count() > 1 and is_inside_tree()
	if run:
		if step >= _move_count():
			show_step(1)
		_timer.start()
	else:
		_timer.stop()
	XoriaUI.set_icon_button(play_button, XoriaIcon.PAUSE if run else XoriaIcon.PLAY,
		"Pause" if run else "Play the game back")


## The replay's next move; it stops on the latest.
func advance() -> void:
	show_step(step + 1)
	if step >= _move_count():
		play(false)


func show_step(n: int) -> void:
	step = clampi(n, mini(1, _move_count()), _move_count())
	_show()


## What a move did: "Wisp", "Wisp won a land!", "You won the game!". i counts
## from 0.
static func headline(session: XoriaGameSession, i: int) -> String:
	var b := session.board()
	var who := R.CROSS if i % 2 == 0 else R.RING
	var player := XoriaHud.seat_name(session, session.seat_of(who))
	var before := session.record.board_at(_at(session, i))
	var after := session.record.board_at(_at(session, i) + 1)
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
	var after := session.record.board_at(_at(session, i) + 1)
	if after.is_over():
		return ""
	var next := XoriaHud.seat_name(session, session.seat_of(after.to_move))
	if after.sent_to == R.ANY_LAND:
		return "%s can play anywhere" % next
	return "%s %s to the %s land" % [next, "go" if next == "You" else "goes",
		XoriaHud.PLACES[after.sent_to]]


## The record's board just before move i. A swap of sides, right after the
## first move, has a board of its own.
static func _at(session: XoriaGameSession, i: int) -> int:
	return i + (1 if session.board().swapped and i > 0 else 0)


func _move_count() -> int:
	return _session.board().moves.size() if _session else 0


func _show() -> void:
	if _session == null:
		return
	_box.bg_color = Color(PAL.GLASS, maxf(PAL.GLASS.a, SOLID))
	var n := _move_count()
	step = mini(step, n)
	var moves := _session.board().moves
	var shown := _session.record.board_at(_at(_session, step - 1) + 1 if step > 0 else 0)
	board_view.show_board(shown, moves.slice(0, step))
	bar.show_moves(n, step)
	play_button.disabled = n < 2
	if step == 0:
		headline_label.text = "No marks yet"
		detail_label.text = "Every move shows up here."
	else:
		headline_label.text = "Move %d · %s" % [step, headline(_session, step - 1)]
		var place := XoriaHud.describe(moves[step - 1])
		detail_label.text = place.left(1).to_upper() + place.substr(1)
		var next := sends(_session, step - 1)
		if next != "":
			detail_label.text += ". " + next + "."
	var computer := step > 0 and _session.seat_of(R.CROSS if step % 2 == 1 else R.RING) \
		== _session.computer_seat
	headline_label.add_theme_color_override("font_color", PAL.COMPUTER if computer else PAL.CREAM)
	board_view.accessibility_name = "Board. %s: %s" % [headline_label.text, detail_label.text]
	_fit.call_deferred()


## The board takes the width, or less where the height runs out.
func _fit() -> void:
	if board_view == null:
		return
	var inside := maxf(custom_minimum_size.x, MIN_BOARD) - _box.get_minimum_size().x
	var around := _box.get_minimum_size().y
	var shown := 0
	for c: Control in _col.get_children():
		if c != board_view and c.visible:
			around += c.get_combined_minimum_size().y
		shown += 1 if c.visible else 0
	around += _col.get_theme_constant("separation") * (shown - 1)
	var side := floorf(clampf(max_height - around, MIN_BOARD, maxf(MIN_BOARD, inside)))
	if not is_equal_approx(board_view.custom_minimum_size.x, side):
		board_view.custom_minimum_size = Vector2(side, side)
	reset_size()


## The nine lands as they stood after the shown move, each mark numbered.
class _BigBoard:
	extends Control

	signal land_tapped(land: int)

	const GAP := 0.035

	var board: XoriaBoard
	var moves := PackedInt32Array()

	func _init() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func show_board(b: XoriaBoard, played: PackedInt32Array) -> void:
		board = b
		moves = played
		queue_redraw()

	func land_rect(land: int) -> Rect2:
		var gap := size.x * GAP
		var side := (size.x - 2.0 * gap) / 3.0
		return Rect2(Vector2(land % 3, land / 3) * (side + gap), Vector2(side, side))

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
			return
		for land in 9:
			if land_rect(land).has_point(mb.position):
				land_tapped.emit(land)
				accept_event()

	func _draw() -> void:
		if board == null:
			return
		var last := moves[moves.size() - 1] if not moves.is_empty() else -1
		var font := XoriaPalette.reading(700)
		for land in 9:
			var r := land_rect(land)
			var holder := board.land_owner[land]
			var won := holder == XoriaRules.CROSS or holder == XoriaRules.RING
			var here := last >= 0 and XoriaRules.land_of(last) == land
			var box := StyleBoxFlat.new()
			box.bg_color = Color(XoriaPalette.colour_of(holder), 0.2) if won else XoriaPalette.ROW
			box.border_color = XoriaPalette.colour_of(holder) if won \
				else (XoriaPalette.BUTTON_EDGE if here else XoriaPalette.ROW_EDGE)
			box.set_border_width_all(2 if won or here else 1)
			box.set_corner_radius_all(roundi(r.size.x * 0.12))
			draw_style_box(box, r)
			var inner := r.grow(-r.size.x * 0.04)
			var cell := inner.size.x / 3.0
			for f in 9:
				var at := inner.position + Vector2(f % 3, f / 3) * cell
				var who := board.field_owner(land, f)
				var mv := XoriaRules.move_of(land, f)
				var tile := StyleBoxFlat.new()
				tile.bg_color = Color(XoriaPalette.MAP_LAND, 0.45)
				tile.set_corner_radius_all(roundi(cell * 0.2))
				if mv == last:
					var col := XoriaPalette.colour_of(who)
					tile.bg_color = Color(col, 0.4)
					tile.border_color = col
					tile.set_border_width_all(2)
					tile.shadow_color = Color(col, 0.55)
					tile.shadow_size = roundi(cell * 0.22)
				draw_style_box(tile, Rect2(at, Vector2(cell, cell)).grow(-1.5))
				if who != XoriaRules.CROSS and who != XoriaRules.RING:
					continue
				XoriaIcon.draw_mark(self, at + Vector2(cell, cell) * 0.46, cell * 0.3,
					who == XoriaRules.CROSS, XoriaPalette.colour_of(who), maxf(1.8, cell * 0.13))
				var number := str(moves.find(mv) + 1)
				var fs := maxi(8, roundi(cell * 0.3))
				var w := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(font, at + Vector2(cell - w - 2.5, cell - 3.0), number,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, XoriaPalette.CREAM)
			if won:
				XoriaIcon.draw_mark(self, r.get_center(), r.size.x * 0.36,
					holder == XoriaRules.CROSS, Color(XoriaPalette.colour_of(holder), 0.72),
					r.size.x * 0.085)


## The replay bar: a dot a move in its player's colour, the shown one large.
## Press or drag along it, or use the arrow keys, to go to a move.
class _Bar:
	extends Control

	signal scrubbed(step: int)

	const INSET := 9.0

	var count := 0
	var step := 0
	var _dragging := false

	func _init() -> void:
		custom_minimum_size.y = XoriaUI.MIN_TOUCH
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		accessibility_name = "Move shown"

	func show_moves(n: int, shown: int) -> void:
		count = n
		step = shown
		accessibility_name = "Move %d of %d" % [shown, n]
		queue_redraw()

	func _x(i: int) -> float:
		if count < 2:
			return size.x * 0.5
		return INSET + (size.x - 2.0 * INSET) * i / (count - 1)

	func step_at(x: float) -> int:
		if count < 2:
			return count
		return clampi(roundi((x - INSET) / (size.x - 2.0 * INSET) * (count - 1)), 0, count - 1) + 1

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		var motion := event as InputEventMouseMotion
		if mb and mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				scrubbed.emit(step_at(mb.position.x))
		elif motion and _dragging:
			scrubbed.emit(step_at(motion.position.x))
		elif event.is_action_pressed("ui_left", true):
			scrubbed.emit(step - 1)
		elif event.is_action_pressed("ui_right", true):
			scrubbed.emit(step + 1)
		else:
			return
		accept_event()

	func _draw() -> void:
		var y := size.y * 0.5
		var track := StyleBoxFlat.new()
		track.bg_color = XoriaPalette.SWITCH_OFF
		track.set_corner_radius_all(3)
		draw_style_box(track, Rect2(INSET, y - 3.0, size.x - 2.0 * INSET, 6.0))
		var room := (size.x - 2.0 * INSET) / maxi(1, count - 1)
		var small := clampf(room * 0.3, 1.5, 5.0)
		for i in count:
			var col := XoriaPalette.colour_of(XoriaRules.CROSS if i % 2 == 0 else XoriaRules.RING)
			if i != step - 1:
				XoriaCrisp.circle(self, Vector2(_x(i), y), small, col)
		if step > 0:
			var col := XoriaPalette.colour_of(XoriaRules.CROSS if step % 2 == 1 else XoriaRules.RING)
			XoriaCrisp.circle(self, Vector2(_x(step - 1), y), 9.0, col)
		if has_focus():
			draw_arc(Vector2(_x(maxi(0, step - 1)), y), 12.0, 0.0, TAU, 32, XoriaPalette.FOCUS, 2.0, true)
