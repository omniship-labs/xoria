class_name XoriaAIState
extends RefCounted
## A fast, changeable position for the computer players' searches.
##
## XoriaBoard copies itself on every move, which keeps play and undo simple but
## is too slow for a search that looks at thousands of positions. This state
## plays a move in place with make() and takes it back with unmake(), and keeps
## the lands each player has won as 9-bit patterns so a game win is one lookup.
## It follows exactly the same rules as XoriaBoard, rule toggles included
## (tests/ai/test_ai_state.gd checks that over many random games).

const R = preload("res://core/rules.gd")

## Per land, the 9-bit pattern of cross marks and of ring marks.
var cross: PackedInt32Array
var ring: PackedInt32Array
## Per land: R.NONE (open), R.CROSS, R.RING or R.TIED.
var land_owner: PackedInt32Array
## Lands won by cross, lands won by ring, and every closed land (won or tied).
var cross_lands: int = 0
var ring_lands: int = 0
var closed_lands: int = 0
## Lands nobody may play in any more: the closed lands, or with open won
## boards, the full ones.
var shut_lands: int = 0
## Lands each player owns or can still win (XoriaBoard.live_lands).
var cross_live: int = R.FULL
var ring_live: int = R.FULL
## Rule toggles (XoriaBoard): a won land stays playable until it is full, and
## a draw goes to whoever won more lands, and the game ends once it is settled.
var open_won_boards := false
var most_boards_wins := false
var early_draw := false
var sent_to: int = R.ANY_LAND
var to_move: int = R.CROSS
var winner: int = R.NONE
## Moves played since the position was built, and how to take each back.
var ply: int = 0
var _undo: PackedInt32Array

## For each 9-bit pattern, the empty cells that would complete a line in it.
static var completions: PackedInt32Array = _build_completions()
## For each 9-bit pattern, how many cells are set.
static var popcount: PackedByteArray = _build_popcount()


func _init() -> void:
	cross.resize(9)
	ring.resize(9)
	land_owner.resize(9)


static func _build_completions() -> PackedInt32Array:
	var table := PackedInt32Array()
	table.resize(512)
	for pattern in 512:
		var mask := 0
		for line in R.LINES:
			var have: int = pattern & line
			if have != line and _bits(have) == 2:
				mask |= line & ~pattern
		table[pattern] = mask
	return table


static func _build_popcount() -> PackedByteArray:
	var table := PackedByteArray()
	table.resize(512)
	for pattern in 512:
		table[pattern] = _bits(pattern)
	return table


static func _bits(pattern: int) -> int:
	var n := 0
	while pattern:
		pattern &= pattern - 1
		n += 1
	return n


static func from_board(board: XoriaBoard) -> XoriaAIState:
	var s := XoriaAIState.new()
	s.cross = board.cross_bits.duplicate()
	s.ring = board.ring_bits.duplicate()
	s.land_owner = board.land_owner.duplicate()
	for land in 9:
		var o := board.land_owner[land]
		if o == R.CROSS:
			s.cross_lands |= 1 << land
		elif o == R.RING:
			s.ring_lands |= 1 << land
		if o != R.NONE:
			s.closed_lands |= 1 << land
		if not board.is_land_open(land):
			s.shut_lands |= 1 << land
	s.open_won_boards = board.open_won_boards
	s.most_boards_wins = board.most_boards_wins
	s.early_draw = board.early_draw
	s.cross_live = board.live_lands(R.CROSS)
	s.ring_live = board.live_lands(R.RING)
	s.sent_to = board.sent_to
	s.to_move = board.to_move
	s.winner = board.winner
	return s


func copy() -> XoriaAIState:
	var s := XoriaAIState.new()
	s.cross = cross.duplicate()
	s.ring = ring.duplicate()
	s.land_owner = land_owner.duplicate()
	s.cross_lands = cross_lands
	s.ring_lands = ring_lands
	s.closed_lands = closed_lands
	s.shut_lands = shut_lands
	s.open_won_boards = open_won_boards
	s.most_boards_wins = most_boards_wins
	s.early_draw = early_draw
	s.cross_live = cross_live
	s.ring_live = ring_live
	s.sent_to = sent_to
	s.to_move = to_move
	s.winner = winner
	return s


func is_over() -> bool:
	return winner != R.NONE


## The 9-bit pattern of empty fields in a land.
func empty_fields(land: int) -> int:
	return R.FULL & ~(cross[land] | ring[land])


## The 9-bit pattern of lands the player to move may play in.
func playable_lands() -> int:
	if winner != R.NONE:
		return 0
	if sent_to != R.ANY_LAND:
		return 1 << sent_to
	return R.FULL & ~shut_lands


func legal_moves() -> PackedInt32Array:
	var out := PackedInt32Array()
	var lands := playable_lands()
	for land in 9:
		if lands & (1 << land) == 0:
			continue
		var empty := empty_fields(land)
		for field in 9:
			if empty & (1 << field):
				out.append(land * 9 + field)
	return out


func is_legal(move: int) -> bool:
	if move < 0 or move >= 81:
		return false
	var land := move / 9
	return playable_lands() & (1 << land) != 0 and empty_fields(land) & (1 << (move % 9)) != 0


## True when the move would win its land for the player to move. A land
## already won (open won boards) can't be won again.
func wins_land(move: int) -> bool:
	var land := move / 9
	if land_owner[land] != R.NONE:
		return false
	var mine: int = cross[land] if to_move == R.CROSS else ring[land]
	return completions[mine] & (1 << (move % 9)) != 0


## Plays a legal move in place. Call unmake() to take it back.
func make(move: int) -> void:
	var land := move / 9
	var field := move % 9
	var bit := 1 << field
	_undo.append(move)
	_undo.append(sent_to)
	_undo.append(winner)
	_undo.append(cross_live | (ring_live << 9))
	_undo.append(shut_lands)
	_undo.append(land_owner[land])
	var player := to_move
	var mine: int
	if player == R.CROSS:
		cross[land] |= bit
		mine = cross[land]
	else:
		ring[land] |= bit
		mine = ring[land]
	var full := (cross[land] | ring[land]) == R.FULL
	# A land is won once: with open won boards, later lines change nothing.
	if land_owner[land] == R.NONE:
		if R.has_line(mine):
			land_owner[land] = player
			closed_lands |= 1 << land
			if player == R.CROSS:
				cross_lands |= 1 << land
				ring_live &= ~(1 << land)
				if R.has_line(cross_lands):
					winner = R.CROSS
			else:
				ring_lands |= 1 << land
				cross_live &= ~(1 << land)
				if R.has_line(ring_lands):
					winner = R.RING
		elif full:
			land_owner[land] = R.TIED
			closed_lands |= 1 << land
			cross_live &= ~(1 << land)
			ring_live &= ~(1 << land)
		elif not R.can_still_line(mine):
			if player == R.CROSS:
				ring_live &= ~(1 << land)
			else:
				cross_live &= ~(1 << land)
	if open_won_boards:
		if full:
			shut_lands |= 1 << land
	else:
		shut_lands = closed_lands
	if winner == R.NONE and shut_lands == R.FULL:
		winner = _draw_winner()
	if early_draw and winner == R.NONE:
		winner = R.settled_winner(cross_lands, ring_lands, cross_live, ring_live, most_boards_wins)
	if winner != R.NONE or shut_lands & bit:
		sent_to = R.ANY_LAND
	else:
		sent_to = field
	to_move = R.other(player)
	ply += 1


## Takes back the last move made with make().
func unmake() -> void:
	var n := _undo.size()
	var prev_owner := _undo[n - 1]
	var prev_shut := _undo[n - 2]
	var prev_live := _undo[n - 3]
	var prev_winner := _undo[n - 4]
	var prev_sent := _undo[n - 5]
	var move := _undo[n - 6]
	_undo.resize(n - 6)
	var land := move / 9
	var bit := 1 << (move % 9)
	var player := R.other(to_move)
	if player == R.CROSS:
		cross[land] &= ~bit
	else:
		ring[land] &= ~bit
	if land_owner[land] != prev_owner:
		land_owner[land] = R.NONE
		var lbit := ~(1 << land)
		closed_lands &= lbit
		cross_lands &= lbit
		ring_lands &= lbit
	shut_lands = prev_shut
	cross_live = prev_live & R.FULL
	ring_live = prev_live >> 9
	winner = prev_winner
	sent_to = prev_sent
	to_move = player
	ply -= 1


## Who wins when no land is left to play in: nobody, or with most boards
## wins, whoever won more lands (still nobody on equal counts).
func _draw_winner() -> int:
	if not most_boards_wins:
		return R.TIED
	var c: int = popcount[cross_lands]
	var r: int = popcount[ring_lands]
	if c > r:
		return R.CROSS
	if r > c:
		return R.RING
	return R.TIED


## A short text that names the position (marks, whose turn and where they are
## sent), for Mirrow's profile and for tests. Two positions with the same key
## are the same position.
func key() -> String:
	var parts := PackedStringArray()
	for land in 9:
		parts.append(str(cross[land] | (ring[land] << 9)))
	parts.append(str(sent_to))
	parts.append(str(to_move))
	return ",".join(parts)
