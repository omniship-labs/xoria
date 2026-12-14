class_name XoriaStrong
extends XoriaMinimax
## Strong (Game design, section 6): minimax with alpha-beta pruning, about 5 to
## 6 moves deep, with the full score: on top of Casual's, the fields a player
## holds inside open lands, and where the move sends the opponent. Being sent
## to a land you can take at once, or to a closed land (which frees you to play
## anywhere), is good for the one sent and so bad for the one who sent them.

const SEND_FREE := 30
const SEND_TO_A_TAKE := 40
const CENTRE_FIELD := 3
const CORNER_FIELD := 1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Strong"
	max_depth = 6


func _evaluate() -> int:
	var score := super()
	var s := _state
	var me := s.to_move
	# Field positions inside open lands.
	var pop := XoriaAIState.popcount
	var open := R.FULL & ~s.closed_lands
	var fields := 0
	for land in 9:
		if open & (1 << land) == 0:
			continue
		var c: int = s.cross[land]
		var r: int = s.ring[land]
		fields += (pop[c & CENTRE_BIT] - pop[r & CENTRE_BIT]) * CENTRE_FIELD
		fields += (pop[c & CORNERS] - pop[r & CORNERS]) * CORNER_FIELD
	score += fields if me == R.CROSS else -fields
	# Where the side to move was sent.
	if s.sent_to == R.ANY_LAND:
		score += SEND_FREE
	else:
		# A land already won (open won boards) has nothing left to take.
		var mine: int = s.cross[s.sent_to] if me == R.CROSS else s.ring[s.sent_to]
		if s.land_owner[s.sent_to] == R.NONE \
				and XoriaAIState.completions[mine] & s.empty_fields(s.sent_to):
			score += SEND_TO_A_TAKE
	return score
