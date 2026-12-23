class_name XoriaGameSession
extends RefCounted
## Holds the current game, asks core whether a move is legal, and tells the
## scenes what changed (Technical design, Architecture). It never touches the
## camera or any node: it only emits signals.
##
## Seats: on one device two people share the screen as Player 1 and Player 2.
## Cross always moves first, so a rematch swaps the seats' marks and the other
## player starts.

const R = preload("res://core/rules.gd")

signal started(board: XoriaBoard)
## A mark went down. The board is the position after the move.
signal move_played(move: int, player: int, board: XoriaBoard)
## The move closed a land: won (owner R.CROSS / R.RING, line = 9-bit pattern of
## the three fields) or tied (owner R.TIED, line 0).
signal land_closed(land: int, owner: int, line: int, board: XoriaBoard)
## The game ended: winner R.CROSS, R.RING or R.TIED (a draw).
signal game_ended(winner: int, winning_lands: int, board: XoriaBoard)
## The next player may move. The camera and the play view react to this.
signal turn_changed(board: XoriaBoard)
signal undone(move: int, board: XoriaBoard)
## Swap rule: the players switched sides after the first move (or an undo
## switched them back). seat_marks has changed.
signal sides_swapped(board: XoriaBoard)
## The one-land lesson is over: its land was won (R.CROSS / R.RING) or filled
## up (R.TIED). Nothing about it is counted, saved or learned from.
signal lesson_ended(owner: int, board: XoriaBoard)

var record: XoriaRecord = XoriaRecord.new_game()
## The mark each seat plays: seat_marks[0] is Player 1's.
var seat_marks: Array[int] = [R.CROSS, R.RING]
var games_played := 0
## Against the computer (play mode 2): the computer always sits in seat 1 and
## the person in seat 0. -1 means two people share this device.
var computer_seat := -1
## The computer's level (XoriaComputerLevels.Level) when computer_seat is 1.
var computer_level := 0
## A friend nearby (play mode 4) on their own device: they sit in seat 1 and
## this player in seat 0. -1 when nobody plays from another device.
var friend_seat := -1
## The friend's name, for the bar and Game over.
var friend_name := ""
## The rule toggles of the current game (XoriaRecord.toggles), kept for a
## rematch.
var toggles := {}
## The seat that started this game (before any swap of sides).
var first_seat := 0
## The one-land lesson of a player's first game: every move goes in this land,
## and winning it ends the lesson. -1 in a real game.
var lesson_land := -1


func board() -> XoriaBoard:
	return record.board()


## Starts a new game. first_seat (0 or 1) plays cross and moves first.
## p_toggles: the rule toggles; null keeps the last game's.
func start(p_first_seat: int = 0, p_toggles: Variant = null) -> void:
	first_seat = p_first_seat
	lesson_land = -1
	if p_toggles is Dictionary:
		toggles = (p_toggles as Dictionary).duplicate()
	record = XoriaRecord.new_game(toggles)
	if p_first_seat == 0:
		seat_marks = [R.CROSS, R.RING]
	else:
		seat_marks = [R.RING, R.CROSS]
	started.emit(board())
	turn_changed.emit(board())


## Starts the lesson on one land: the person plays cross and moves first.
func start_lesson(land: int) -> void:
	first_seat = 0
	lesson_land = land
	record = XoriaRecord.new_game()
	board().sent_to = land
	seat_marks = [R.CROSS, R.RING]
	started.emit(board())
	turn_changed.emit(board())


func is_lesson() -> bool:
	return lesson_land >= 0


## The lesson's land is won or full, so nobody moves any more.
func is_lesson_over() -> bool:
	return is_lesson() and board().land_owner[lesson_land] != R.NONE


## A clean game with the other player first.
func rematch() -> void:
	games_played += 1
	start(seat_of(R.RING))


## Which seat (0 or 1) plays a mark.
func seat_of(player: int) -> int:
	return seat_marks.find(player)


func seat_to_move() -> int:
	return seat_of(board().to_move)


func is_legal(move: int) -> bool:
	return not is_lesson_over() and board().is_legal(move)


## Plays a move for whoever's turn it is. Returns false for an illegal move.
func play(move: int) -> bool:
	if is_lesson_over():
		return false
	var before := board()
	var player := before.to_move
	if not record.play(move):
		return false
	var after := board()
	if is_lesson():
		# The rules would send the next move on; the lesson stays in its land.
		after.sent_to = lesson_land
	move_played.emit(move, player, after)
	var land := R.land_of(move)
	if after.land_owner[land] != before.land_owner[land]:
		land_closed.emit(land, after.land_owner[land], after.winning_line_in(land), after)
	if is_lesson_over():
		lesson_ended.emit(after.land_owner[lesson_land], after)
	elif after.is_over():
		game_ended.emit(after.winner, after.winning_lands, after)
	else:
		turn_changed.emit(after)
	return true


## Picks up a game where it stands (a friend nearby): my_mark is the mark this
## player has in it. The record is copied, so the session owns its own.
func resume(rec: XoriaRecord, my_mark: int) -> void:
	lesson_land = -1
	record = XoriaRecord.from_dict(rec.to_dict())
	toggles = record.toggles.duplicate()
	seat_marks = [my_mark, R.RING if my_mark == R.CROSS else R.CROSS]
	first_seat = 0 if my_mark == R.CROSS else 1
	started.emit(board())
	if not board().is_over():
		turn_changed.emit(board())


## Swap rule: whether the person to move may switch sides now: between two
## people on this device, or against the computer on their own turn (the
## computer swaps through computer_swap()). A friend nearby doesn't swap yet.
func can_swap() -> bool:
	return not is_nearby() and not is_computer_turn() and board().can_swap()


## Switches sides: the marks stay, the players change which mark is theirs, and
## the same mark (now the other person's) moves next.
func swap() -> bool:
	if not can_swap():
		return false
	return _swap_sides()


## The computer switches sides on its turn (it plays ring after the first
## cross). The person then plays ring and moves next.
func computer_swap() -> bool:
	if not is_computer_turn() or not board().can_swap():
		return false
	return _swap_sides()


func _swap_sides() -> bool:
	if not record.swap():
		return false
	seat_marks.reverse()
	sides_swapped.emit(board())
	turn_changed.emit(board())
	return true


func is_vs_computer() -> bool:
	return computer_seat >= 0


## Two people on one device: whatever level was picked before is dropped.
func set_local() -> void:
	computer_seat = -1
	friend_seat = -1


## The computer plays seat 1 at this level from the next start().
func set_computer(level: int) -> void:
	computer_seat = 1
	computer_level = level
	friend_seat = -1


## A friend nearby plays seat 1 from their own device.
func set_nearby(p_friend_name: String) -> void:
	computer_seat = -1
	friend_seat = 1
	friend_name = p_friend_name


func is_nearby() -> bool:
	return friend_seat >= 0


## The friend nearby is to move: picks here wait for their move.
func is_friend_turn() -> bool:
	var b := board()
	return is_nearby() and not b.is_over() and seat_to_move() == friend_seat


func is_computer_turn() -> bool:
	var b := board()
	return is_vs_computer() and not b.is_over() and not is_lesson_over() and seat_to_move() == computer_seat


func can_undo() -> bool:
	if is_nearby() or is_lesson():
		return false
	if is_vs_computer():
		return undo_steps() > 0
	return record.can_undo()


## How many steps (moves, or a swap of sides) one Undo takes back. Against
## the computer Undo goes back to the person's last step: their move and the
## computer's answer, or only their move while the computer is still thinking
## (feature 8). A swap counts as a step of whoever swapped. 0 when the person
## hasn't done anything yet.
func undo_steps() -> int:
	if is_nearby() or is_lesson():
		return 0
	if not is_vs_computer():
		return 1 if record.can_undo() else 0
	var human := 1 - computer_seat
	var steps := 0
	var actors := _step_seats()
	for i in range(actors.size() - 1, -1, -1):
		steps += 1
		if actors[i] == human:
			return steps
	return 0


## The seat behind each step of the game so far, in order: every move, and the
## swap of sides (always right after the first move) if there was one.
func _step_seats() -> PackedInt32Array:
	var b := board()
	var out := PackedInt32Array()
	for i in b.moves.size():
		# Moves alternate cross, ring: move i was played by cross when i is even.
		var seat := seat_of(R.CROSS if i % 2 == 0 else R.RING)
		if i == 0 and b.swapped:
			# The first mark went down before the sides switched.
			seat = 1 - seat
		out.append(seat)
		if i == 0 and b.swapped:
			# Ring's player swapped, and now plays cross.
			out.append(seat_of(R.CROSS))
	return out


## Takes back one move in a local game, or back to the person's last move
## against the computer (local and computer games only).
func undo() -> bool:
	var steps := undo_steps()
	if steps <= 0:
		return false
	var mv := -1
	for i in steps:
		mv = record.undo()
		if mv == XoriaRecord.SWAP:
			seat_marks.reverse()
			sides_swapped.emit(board())
	undone.emit(mv, board())
	turn_changed.emit(board())
	return true
