class_name XoriaBoard
extends RefCounted
## One position in a game of ultimate tic-tac-toe, and the rules that move it on.
##
## A board is never changed in place by play(): it returns a new board with the
## move added to its history, so undo is just going back to the one before
## (see XoriaRecord). Plain GDScript with no nodes, tested headless.

const R = preload("res://core/rules.gd")

## Per land, the 9-bit pattern of cross marks and of ring marks.
var cross_bits: PackedInt32Array
var ring_bits: PackedInt32Array
## Per land, who owns it: R.NONE (open), R.CROSS, R.RING or R.TIED.
var land_owner: PackedInt32Array
## The land the player to move must play in, or R.ANY_LAND.
var sent_to: int = R.ANY_LAND
## Whose turn it is.
var to_move: int = R.CROSS
## R.NONE while the game goes on, then R.CROSS, R.RING or R.TIED (a draw).
var winner: int = R.NONE
## The three lands that won the game, as a 9-bit pattern, or 0.
var winning_lands: int = 0
## Every move played so far, in order.
var moves: PackedInt32Array

## Rule toggles (Game design, section 1; issue #9), fixed for the whole game.
## All off here, so a record from before a toggle existed replays as it was
## played; the player's defaults are in XoriaSettings.
## Most boards wins: on a draw, the player with more won lands wins.
var most_boards_wins := false
## Open won boards: a won land stays playable until it is full. Its owner
## doesn't change.
var open_won_boards := false
## Swap rule: after cross's first move, ring may choose to switch sides.
var swap_rule := false
## Early draw: the game ends as soon as neither player can still make three
## lands in a row (with most boards wins, once the land count is settled too).
var early_draw := false
## The players switched sides after the first move. The marks on the board
## stay as they are; only who plays which mark changes (the session's seats).
var swapped := false


func _init() -> void:
	cross_bits.resize(9)
	ring_bits.resize(9)
	land_owner.resize(9)


## A fresh game. Cross always moves first, and the first move may go anywhere.
## toggles: the rule toggles by name (XoriaRecord.toggles), all off if left out.
static func new_game(toggles: Dictionary = {}) -> XoriaBoard:
	var b := XoriaBoard.new()
	b.most_boards_wins = bool(toggles.get("most_boards_wins", false))
	b.open_won_boards = bool(toggles.get("open_won_boards", false))
	b.swap_rule = bool(toggles.get("swap_rule", false))
	b.early_draw = bool(toggles.get("early_draw", false))
	return b


func duplicate_board() -> XoriaBoard:
	var b := XoriaBoard.new()
	b.to_move = to_move
	b.cross_bits = cross_bits.duplicate()
	b.ring_bits = ring_bits.duplicate()
	b.land_owner = land_owner.duplicate()
	b.sent_to = sent_to
	b.winner = winner
	b.winning_lands = winning_lands
	b.moves = moves.duplicate()
	b.most_boards_wins = most_boards_wins
	b.open_won_boards = open_won_boards
	b.swap_rule = swap_rule
	b.early_draw = early_draw
	b.swapped = swapped
	return b


func is_over() -> bool:
	return winner != R.NONE


## Whether a land can still be played in: not won or full, or with open won
## boards, not full.
func is_land_open(land: int) -> bool:
	if open_won_boards and land_owner[land] != R.TIED:
		return empty_fields(land) != 0
	return land_owner[land] == R.NONE


## Who has a mark on a field: R.NONE, R.CROSS or R.RING.
func field_owner(land: int, field: int) -> int:
	var bit := 1 << field
	if cross_bits[land] & bit:
		return R.CROSS
	if ring_bits[land] & bit:
		return R.RING
	return R.NONE


## The 9-bit pattern of empty fields in a land.
func empty_fields(land: int) -> int:
	return R.FULL & ~(cross_bits[land] | ring_bits[land])


## The lands the player to move may play in, as a list. Empty once the game is over.
func playable_lands() -> Array[int]:
	var out: Array[int] = []
	if is_over():
		return out
	if sent_to != R.ANY_LAND:
		out.append(sent_to)
		return out
	for land in 9:
		if is_land_open(land):
			out.append(land)
	return out


## True when the player to move may choose any open land.
func may_play_anywhere() -> bool:
	return not is_over() and sent_to == R.ANY_LAND


func is_legal(move: int) -> bool:
	if not R.is_valid_move_number(move) or is_over():
		return false
	var land := R.land_of(move)
	if not is_land_open(land):
		return false
	if sent_to != R.ANY_LAND and sent_to != land:
		return false
	return empty_fields(land) & (1 << R.field_of(move)) != 0


func legal_moves() -> PackedInt32Array:
	var out := PackedInt32Array()
	for land in playable_lands():
		for field in R.cells_of(empty_fields(land)):
			out.append(R.move_of(land, field))
	return out


## The pattern of lands a player has won.
func lands_won_by(player: int) -> int:
	var bits := 0
	for land in 9:
		if land_owner[land] == player:
			bits |= 1 << land
	return bits


## The pattern of lands a player owns or can still win: a land nobody has won
## yet counts while some line in it has no opponent mark.
func live_lands(player: int) -> int:
	var bits := 0
	for land in 9:
		var theirs: int = ring_bits[land] if player == R.CROSS else cross_bits[land]
		if land_owner[land] == player \
				or (land_owner[land] == R.NONE and R.can_still_line(theirs)):
			bits |= 1 << land
	return bits


## Whether the game ended by early draw, with lands still open to play in and
## no three lands in a row.
func ended_early() -> bool:
	return is_over() and winning_lands == 0 and not _all_lands_closed()


## The line of three fields that won a land, as a 9-bit pattern, or 0.
func winning_line_in(land: int) -> int:
	var owner := land_owner[land]
	if owner == R.CROSS:
		return R.line_in(cross_bits[land])
	if owner == R.RING:
		return R.line_in(ring_bits[land])
	return 0


## Swap rule: whether the player to move may switch sides now (right after
## cross's first move, once).
func can_swap() -> bool:
	return swap_rule and not swapped and moves.size() == 1 and not is_over()


## Switches sides and returns the new board, or null when not allowed. The
## board is otherwise the same: the same player to move, now on the other side.
func swap() -> XoriaBoard:
	if not can_swap():
		return null
	var b := duplicate_board()
	b.swapped = true
	return b


## Plays a legal move and returns the new board. Returns null for an illegal move
## and leaves this board unchanged either way.
func play(move: int) -> XoriaBoard:
	if not is_legal(move):
		return null
	var b := duplicate_board()
	b._apply(move)
	return b


func _apply(move: int) -> void:
	var land := R.land_of(move)
	var field := R.field_of(move)
	var bit := 1 << field
	var player := to_move
	if player == R.CROSS:
		cross_bits[land] |= bit
	else:
		ring_bits[land] |= bit
	moves.append(move)

	var mine: int = cross_bits[land] if player == R.CROSS else ring_bits[land]
	# A land is won once: with open won boards, later lines change nothing.
	if land_owner[land] == R.NONE:
		if R.has_line(mine):
			land_owner[land] = player
		elif empty_fields(land) == 0:
			land_owner[land] = R.TIED

	var won := lands_won_by(player)
	if R.has_line(won):
		winner = player
		winning_lands = R.line_in(won)
	elif _all_lands_closed():
		winner = _draw_winner()
	elif early_draw:
		winner = R.settled_winner(lands_won_by(R.CROSS), lands_won_by(R.RING),
			live_lands(R.CROSS), live_lands(R.RING), most_boards_wins)

	# The field played picks the land the opponent is sent to. A closed land
	# frees them to play in any open land.
	sent_to = field if is_land_open(field) else R.ANY_LAND
	if is_over():
		sent_to = R.ANY_LAND
	to_move = R.other(player)


func _all_lands_closed() -> bool:
	for land in 9:
		if is_land_open(land):
			return false
	return true


## Who wins when no land is left to play in: nobody, or with most boards wins,
## whoever won more lands (still nobody on equal counts).
func _draw_winner() -> int:
	if not most_boards_wins:
		return R.TIED
	var c := R.cells_of(lands_won_by(R.CROSS)).size()
	var r := R.cells_of(lands_won_by(R.RING)).size()
	if c > r:
		return R.CROSS
	if r > c:
		return R.RING
	return R.TIED
