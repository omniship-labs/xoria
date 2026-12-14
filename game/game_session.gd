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


func board() -> XoriaBoard:
	return record.board()


## Starts a new game. first_seat (0 or 1) plays cross and moves first.
## p_toggles: the rule toggles; null keeps the last game's.
func start(p_first_seat: int = 0, p_toggles: Variant = null) -> void:
	first_seat = p_first_seat
	if p_toggles is Dictionary:
		toggles = (p_toggles as Dictionary).duplicate()
	record = XoriaRecord.new_game(toggles)
	if p_first_seat == 0:
		seat_marks = [R.CROSS, R.RING]
	else:
		seat_marks = [R.RING, R.CROSS]
	started.emit(board())
	turn_changed.emit(board())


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
	return board().is_legal(move)


## Plays a move for whoever's turn it is. Returns false for an illegal move.
func play(move: int) -> bool:
	var before := board()
	var player := before.to_move
	if not record.play(move):
		return false
	var after := board()
	move_played.emit(move, player, after)
	var land := R.land_of(move)
	if after.land_owner[land] != before.land_owner[land]:
		land_closed.emit(land, after.land_owner[land], after.winning_line_in(land), after)
	if after.is_over():
		game_ended.emit(after.winner, after.winning_lands, after)
	else:
		turn_changed.emit(after)
	return true


## Picks up a game where it stands (a friend nearby): my_mark is the mark this
## player has in it. The record is copied, so the session owns its own.
func resume(rec: XoriaRecord, my_mark: int) -> void:
	record = XoriaRecord.from_dict(rec.to_dict())
	toggles = record.toggles.duplicate()
	seat_marks = [my_mark, R.RING if my_mark == R.CROSS else R.CROSS]
	first_seat = 0 if my_mark == R.CROSS else 1
	started.emit(board())
	if not board().is_over():
		turn_changed.emit(board())


## Swap rule: whether the player to move may switch sides now. Only between
## two people on this device for now (the computer and a friend nearby don't
## swap).
func can_swap() -> bool:
	return not is_vs_computer() and not is_nearby() and board().can_swap()


## Switches sides: the marks stay, the players change which mark is theirs, and
## the same mark (now the other person's) moves next.
func swap() -> bool:
	if not can_swap() or not record.swap():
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
	return is_vs_computer() and not b.is_over() and seat_to_move() == computer_seat


func can_undo() -> bool:
	if is_nearby():
		return false
	if is_vs_computer():
		return undo_steps() > 0
	return record.can_undo()


## How many moves one Undo takes back. Against the computer Undo goes back to
## the person's last move: their move and the computer's answer, or only their
## move while the computer is still thinking (feature 8). 0 when the person
## hasn't moved yet.
func undo_steps() -> int:
	if is_nearby():
		return 0
	if not is_vs_computer():
		return 1 if record.can_undo() else 0
	var moves := board().moves
	var human := seat_marks[1 - computer_seat]
	# Moves alternate cross, ring: move i was played by cross when i is even.
	for i in range(moves.size() - 1, -1, -1):
		var who := R.CROSS if i % 2 == 0 else R.RING
		if who == human:
			return moves.size() - i
	return 0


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
