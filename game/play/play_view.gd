class_name XoriaPlayView
extends Node
## The play view and choosing a field (issue #15, feature 2).
##
## The land to play in glows in the mover's colour and the others dim. A hover
## or a first tap shows a see-through mark and lights the land that move would
## send the other player to; a click or a second tap places it. When the
## player may play anywhere, every open land glows and the camera shows the
## whole world: a tap there picks a land, then a field.
##
## The play view asks the camera rig for views; GameSession never does.

signal menu_requested
signal undo_requested
## Input locked or unlocked (while a mark is placed or a land is won).
signal lock_changed(locked: bool)
## A move is previewed (move -1: none). chosen is true once the player picked
## it with a click, tap or key, so the confirm bar can show Cancel and Place.
signal preview_changed(move: int, chosen: bool)
## The ending has played; Game over can show. winner is R.CROSS, R.RING or R.TIED.
signal game_over_ready(winner: int, winning_lands: int)

## Game over waits this long after the last move, so the ending can play.
const GAME_WIN_SECONDS := 3.2
const DRAW_SECONDS := 1.6

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const P = preload("res://game/world/field_picker.gd")

@export var world: XoriaWorld
@export var rig: XoriaCameraRig
@export var ray_input: XoriaRayInput

var session: XoriaGameSession
var marks: XoriaMarks
var land_results: XoriaLandResults
var preview_move := -1
## The preview was picked (click, tap, key), not only hovered.
var preview_chosen := false
var locked := false
## The computer is thinking or about to move: the person may move the camera
## but not choose a field (UX spec, The computer thinking).
var picks_blocked := false
## Keyboard cursor on the 9 by 9 grid.
var cursor_cell := Vector2i(4, 4)

var _instant_next_view := false
## While a mark rises (and later a land is won), input is locked and the next
## turn's view waits. Seconds left, and the turn that waits.
var _hold := 0.0
var _pending_turn: XoriaBoard
var _game_over_in := 0.0
var _game_over_args := []
var _end_tween: Tween
var _ghost: Node3D
var _cursor: Node3D
var _shake: Tween


func _ready() -> void:
	marks = XoriaMarks.new()
	marks.name = "MarkSet"
	marks.layout = world.fields
	world.marks.add_child(marks)
	land_results = XoriaLandResults.new()
	land_results.name = "LandResults"
	land_results.world = world
	land_results.marks = marks
	world.marks.add_child(land_results)
	_cursor = _build_cursor()
	world.effects.add_child(_cursor)
	_cursor.visible = false
	ray_input.pointed.connect(_on_pointed)
	ray_input.selected.connect(_on_selected)
	ray_input.cancelled.connect(cancel_preview)
	ray_input.dragged.connect(func(rel: Vector2) -> void: rig.pan_pixels(rel))
	ray_input.zoomed.connect(func(steps: float) -> void: rig.zoom_steps(steps))


## Hooks a session to the view. The view follows its signals from then on.
func attach(s: XoriaGameSession) -> void:
	if session != null:
		for sig in ["started", "move_played", "land_closed", "game_ended", "turn_changed", "undone"]:
			for c in session.get_signal_connection_list(sig):
				if c["callable"].get_object() == self:
					session.disconnect(sig, c["callable"])
	session = s
	session.started.connect(_on_started)
	session.move_played.connect(_on_move_played)
	session.land_closed.connect(_on_land_closed)
	session.game_ended.connect(_on_game_ended)
	session.turn_changed.connect(_on_turn_changed)
	session.undone.connect(_on_undone)


func board() -> XoriaBoard:
	return session.board()


func set_locked(on: bool) -> void:
	if locked == on:
		return
	locked = on
	if on:
		cancel_preview()
	lock_changed.emit(on)


# --- Session events ------------------------------------------------------------

func _on_started(b: XoriaBoard) -> void:
	release_hold()
	world.reset_lands()
	marks.sync_to(b)
	land_results.sync_to(b)
	_instant_next_view = true


func _on_move_played(move: int, player: int, _b: XoriaBoard) -> void:
	cancel_preview()
	var mark := marks.place(move, player, true)
	world.notify_mark_landed(move, mark)
	# The next turn can start as the mark settles.
	hold_for(XoriaMarks.RISE_SECONDS * 0.8)


## A land was won or tied. If the same move wins the game, the game win plays
## instead (Game over); otherwise the land's win or tie plays, then the flight.
func _on_land_closed(land: int, owner: int, line: int, b: XoriaBoard) -> void:
	if b.is_over() and b.winner == owner:
		return
	var seconds := land_results.play_tie(land) if owner == R.TIED \
		else land_results.play_win(land, owner, line)
	hold_for(seconds)


## The game ended (issue #19). A win: the last land's win plays, the camera
## rises to the whole world and the winning three lands are joined by light.
## A draw: the last land fades to grey. Then Game over shows.
func _on_game_ended(winner: int, winning_lands: int, b: XoriaBoard) -> void:
	set_locked(true)
	_pending_turn = null
	world.set_playable([] as Array[int], winner)
	var last := b.moves[-1]
	var land := R.land_of(last)
	var seconds := DRAW_SECONDS
	if winner == R.TIED:
		if b.land_owner[land] == R.TIED:
			land_results.play_tie(land)
	else:
		if b.land_owner[land] == winner:
			land_results.play_win(land, winner, b.winning_line_in(land))
		seconds = GAME_WIN_SECONDS
		_end_tween = create_tween()
		_end_tween.tween_interval(1.2)
		_end_tween.tween_callback(func() -> void:
			rig.view_world()
			land_results.play_game_line(winning_lands, winner))
	_game_over_in = seconds
	_game_over_args = [winner, winning_lands]


## Locks input and holds the next turn for at least this long.
func hold_for(seconds: float) -> void:
	_hold = maxf(_hold, seconds)
	set_locked(true)


func _process(delta: float) -> void:
	_follow_swell()
	if _game_over_in > 0.0:
		_game_over_in -= delta
		if _game_over_in <= 0.0:
			_game_over_in = 0.0
			game_over_ready.emit(_game_over_args[0], _game_over_args[1])
	if _hold <= 0.0:
		return
	_hold -= delta
	if _hold <= 0.0:
		_hold = 0.0
		set_locked(false)
		if _pending_turn != null:
			var b := _pending_turn
			_pending_turn = null
			_begin_turn(b)


## Ends any hold at once (used by undo and a new game).
func release_hold() -> void:
	_hold = 0.0
	_pending_turn = null
	_game_over_in = 0.0
	if _end_tween and _end_tween.is_valid():
		_end_tween.kill()
	set_locked(false)


## Plays out whatever is waiting at once (used by tests and by skipping).
func finish_now() -> void:
	if _game_over_in > 0.0:
		_game_over_in = 0.0001
		_process(0.001)
	elif _hold > 0.0:
		_process(_hold + 0.001)


func _on_undone(_move: int, b: XoriaBoard) -> void:
	release_hold()
	marks.sync_to(b)
	land_results.sync_to(b)


func _on_turn_changed(b: XoriaBoard) -> void:
	if _hold > 0.0:
		_pending_turn = b
		return
	_begin_turn(b)


func _begin_turn(b: XoriaBoard) -> void:
	cancel_preview()
	world.set_playable(b.playable_lands(), b.to_move)
	show_turn_view(b)


## Asks the rig for the view this turn needs: the sent land, or the whole world.
## A new game cuts straight there; every later turn flies.
func show_turn_view(b: XoriaBoard) -> void:
	var instant := _instant_next_view
	_instant_next_view = false
	if b.may_play_anywhere():
		rig.view_world(instant)
		world.clear_prop_fade()
		cursor_cell = Vector2i(4, 4)
	else:
		rig.view_land(b.sent_to, instant)
		# Whatever stands in front of this land's fields fades out of the way.
		world.fade_props_for(b.sent_to, rig.land_pose(b.sent_to), instant)
		cursor_cell = G.grid_cell(R.move_of(b.sent_to, 4))


# --- Choosing a field ----------------------------------------------------------

## True when the camera shows the whole world and the player must pick a land first.
func picking_land() -> bool:
	return rig.view == XoriaCameraRig.View.WORLD and board().may_play_anywhere()


func pick(origin: Vector3, direction: Vector3) -> int:
	return P.pick(origin, direction, world.board.global_transform, world.fields)


func _on_pointed(origin: Vector3, direction: Vector3) -> void:
	if locked or picks_blocked or session == null or board().is_over() or rig.is_flying() \
			or picking_land():
		return
	# A chosen move stays until it is placed or cancelled.
	if preview_chosen:
		return
	var mv := pick(origin, direction)
	if session.is_legal(mv):
		set_preview(mv)
	elif preview_move >= 0 and mv != preview_move:
		cancel_preview()


func _on_selected(origin: Vector3, direction: Vector3, _from_touch: bool) -> void:
	# A tap or click during the flight skips to its end (even while locked).
	if rig.is_flying():
		rig.skip_flight()
		return
	if locked or picks_blocked or session == null or board().is_over():
		return
	var mv := pick(origin, direction)
	if mv < 0:
		cancel_preview() # a tap outside cancels
		return
	# Mouse and touch both confirm: the first click or tap chooses, the
	# confirm bar's Place (or the same field again) places.
	choose(mv, true)


## The two-step choice. A first tap previews; tapping the previewed field, or a
## click after a hover, places it. A closed or full field gives a soft shake.
func choose(mv: int, needs_confirm: bool) -> void:
	if picks_blocked:
		return
	if picking_land():
		var land := R.land_of(mv)
		if board().is_land_open(land):
			rig.view_land(land)
			cursor_cell = G.grid_cell(R.move_of(land, 4))
		else:
			shake_at(mv)
		return
	if not session.is_legal(mv):
		shake_at(mv)
		return
	if needs_confirm and not (preview_move == mv and preview_chosen):
		set_preview(mv, true)
		return
	place(mv)


func place(mv: int) -> void:
	if picks_blocked:
		return
	cancel_preview()
	session.play(mv)


func set_preview(mv: int, chosen: bool = false) -> void:
	if mv == preview_move:
		if chosen and not preview_chosen:
			preview_chosen = true
			preview_changed.emit(mv, true)
		return
	cancel_preview()
	preview_move = mv
	preview_chosen = chosen
	var b := board()
	_ghost = XoriaMarks.build(b.to_move, true, R.land_of(mv), mv)
	var pose := world.fields.pose(mv)
	_ghost.transform = Transform3D(pose.basis, pose.origin + pose.basis.y * 0.05)
	world.effects.add_child(_ghost)
	_show_cursor(mv)
	# Light the land this move would send the other player to.
	var next := b.play(mv)
	if next == null or next.is_over():
		world.clear_send_preview()
	elif next.sent_to == R.ANY_LAND:
		world.set_send_preview(R.ANY_LAND, next.playable_lands())
	else:
		world.set_send_preview(next.sent_to)
	preview_changed.emit(mv, chosen)


## The preview and the cursor ride the swell with their field (issue #55).
func _follow_swell() -> void:
	if preview_move < 0 or world.fields.swell(preview_move) <= 0.0:
		return
	var pose := world.fields.pose(preview_move)
	if _ghost:
		_ghost.transform = Transform3D(pose.basis, pose.origin + pose.basis.y * 0.05)
	if _cursor and _cursor.visible and not (_shake and _shake.is_valid() and _shake.is_running()):
		_show_cursor(preview_move)


func cancel_preview() -> void:
	var had := preview_move >= 0
	preview_move = -1
	preview_chosen = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if _cursor:
		_cursor.visible = false
	if world:
		world.clear_send_preview()
	if had:
		preview_changed.emit(-1, false)


## A soft shake on a field that can't be played.
func shake_at(mv: int) -> void:
	_show_cursor(mv)
	var base := _cursor.position
	if _shake and _shake.is_valid():
		_shake.kill()
	_shake = create_tween()
	for i in 4:
		var side := 0.25 if i % 2 == 0 else -0.25
		_shake.tween_property(_cursor, "position", base + Vector3(side, 0, 0), 0.05)
	_shake.tween_property(_cursor, "position", base, 0.05)
	_shake.tween_callback(func() -> void:
		if preview_move < 0:
			_cursor.visible = false)


## The cursor takes the field's own place, tilt, shape and size: four bars
## round a square field, a ring round a round one.
func _show_cursor(mv: int) -> void:
	var fields := world.fields
	var pose := fields.pose(mv)
	var size := fields.reach(mv) / XoriaFieldLayout.SQUARE_HALF
	_cursor.transform = Transform3D(pose.basis.scaled(Vector3(size, 1, size)),
		pose.origin + pose.basis.y * 0.06)
	var round := fields.is_round(mv)
	for bar in _cursor.get_children():
		bar.visible = (bar.name == "Ring") == round
	_cursor.visible = true


func _build_cursor() -> Node3D:
	var root := Node3D.new()
	root.name = "FieldCursor"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 4:
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		var horizontal := i < 2
		box.size = Vector3(3.7, 0.06, 0.15) if horizontal else Vector3(0.15, 0.06, 3.7)
		bar.mesh = box
		bar.material_override = mat
		var o := 1.85 if i % 2 == 0 else -1.85
		bar.position = Vector3(0, 0, o) if horizontal else Vector3(o, 0, 0)
		root.add_child(bar)
	# A round field gets a ring at the same size: its radius matches the
	# square's half side, and the cursor is scaled to the field.
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.78
	torus.outer_radius = 1.92
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(1, 0.4, 1)
	ring.material_override = mat
	ring.visible = false
	root.add_child(ring)
	return root


# --- Keyboard ------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if session == null or not event.pressed:
		return
	# Any key skips the flight.
	if rig.is_flying():
		rig.skip_flight()
		get_viewport().set_input_as_handled()
		return
	var k: int = event.keycode
	match k:
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			move_cursor({KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1),
				KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0)}[k])
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not locked and not picks_blocked and not board().is_over():
				var mv := G.move_at_cell(cursor_cell)
				if preview_move == mv:
					place(mv)
				elif session.is_legal(mv):
					set_preview(mv, true)
				else:
					shake_at(mv)
		KEY_ESCAPE:
			if preview_move >= 0:
				cancel_preview()
			else:
				menu_requested.emit()
		KEY_0, KEY_KP_0:
			rig.view_world()
		KEY_C:
			rig.recentre()
		KEY_Z, KEY_BACKSPACE, KEY_U:
			undo_requested.emit()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			rig.zoom_steps(1.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			rig.zoom_steps(-1.0)
		KEY_W:
			rig.pan_pixels(Vector2(0, 40))
		KEY_S:
			rig.pan_pixels(Vector2(0, -40))
		KEY_A:
			rig.pan_pixels(Vector2(40, 0))
		KEY_D:
			rig.pan_pixels(Vector2(-40, 0))
		_:
			if k >= KEY_1 and k <= KEY_9:
				zoom_to_land(k - KEY_1)
			elif k >= KEY_KP_1 and k <= KEY_KP_9:
				zoom_to_land(k - KEY_KP_1)
			else:
				return
	get_viewport().set_input_as_handled()


func zoom_to_land(land: int) -> void:
	rig.view_land(land)
	cursor_cell = G.grid_cell(R.move_of(land, 4))


## Arrow keys move a cursor between fields. It stays in the land to play in,
## or roams the board when the player may play anywhere.
func move_cursor(step: Vector2i) -> void:
	if locked or board().is_over():
		return
	var lo := Vector2i.ZERO
	var hi := Vector2i(8, 8)
	var b := board()
	if not b.may_play_anywhere():
		lo = G.grid_cell(R.move_of(b.sent_to, 0))
		hi = lo + Vector2i(2, 2)
	cursor_cell = (cursor_cell + step).clamp(lo, hi)
	var mv := G.move_at_cell(cursor_cell)
	if session.is_legal(mv):
		set_preview(mv)
	else:
		cancel_preview()
		_show_cursor(mv)
