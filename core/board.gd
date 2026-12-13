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


func _init() -> void:
	cross_bits.resize(9)
	ring_bits.resize(9)
	land_owner.resize(9)


## A fresh game. Cross always moves first, and the first move may go anywhere.
static func new_game() -> XoriaBoard:
	return XoriaBoard.new()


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
	return b


func is_over() -> bool:
	return winner != R.NONE


func is_land_open(land: int) -> bool:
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


## The line of three fields that won a land, as a 9-bit pattern, or 0.
func winning_line_in(land: int) -> int:
	var owner := land_owner[land]
	if owner == R.CROSS:
		return R.line_in(cross_bits[land])
	if owner == R.RING:
		return R.line_in(ring_bits[land])
	return 0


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
	if R.has_line(mine):
		land_owner[land] = player
	elif empty_fields(land) == 0:
		land_owner[land] = R.TIED

	var won := lands_won_by(player)
	if R.has_line(won):
		winner = player
		winning_lands = R.line_in(won)
	elif _all_lands_closed():
		winner = R.TIED

	# The field played picks the land the opponent is sent to. A closed land
	# frees them to play in any open land.
	sent_to = field if is_land_open(field) else R.ANY_LAND
	if is_over():
		sent_to = R.ANY_LAND
	to_move = R.other(player)


func _all_lands_closed() -> bool:
	for land in 9:
		if land_owner[land] == R.NONE:
			return false
	return true
