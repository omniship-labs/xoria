class_name XoriaTurnHelp
extends RefCounted
## One short line each turn that says where to play and why, for a player's
## first few games (Game design, Teaching by playing). Wisp, the first
## opponent, says it in its own words; any other game gets it plainly.

const R = preload("res://core/rules.gd")


## Wisp speaks for itself.
static func speaker(session: XoriaGameSession) -> String:
	if session.is_vs_computer() and session.computer_level == XoriaComputerLevels.Level.BEGINNER:
		return XoriaComputerLevels.character_name(session.computer_level)
	return ""


## The line for the turn that begins on this board, or "" once it is over.
static func line(session: XoriaGameSession) -> String:
	var b := session.board()
	if b.is_over():
		return ""
	var wisp := not speaker(session).is_empty()
	var to := _who(session, b.to_move, wisp)
	if b.moves.is_empty():
		if to == "I":
			return "I'll start this time."
		if to == "You":
			return "Start anywhere you like. Pick a land, then a field."
		return "%s starts, anywhere. Pick a land, then a field." % to
	var last := b.moves[-1]
	var by := R.other(b.to_move)
	var out := _won(b, last, _who(session, by, wisp))
	var place: String = XoriaHud.PLACES[R.field_of(last)]
	if b.may_play_anywhere():
		return out + "The %s land is finished, so %s can play in any land." % [
			place, to if to != "You" else "you"]
	var verb := "play" if to in ["I", "You"] else "plays"
	if to == "I":
		verb = "have to play"
	return out + "%s played the %s field, so %s %s in the %s land." % [
		_who(session, by, wisp), place, to if to != "You" else "you", verb, place]


## A word first when the last move won its land.
static func _won(b: XoriaBoard, last: int, by: String) -> String:
	if b.land_owner[R.land_of(last)] != R.other(b.to_move) or not _just_closed(b, last):
		return ""
	if by == "You":
		return "You won that land! "
	if by == "I":
		return "That land is mine! "
	return "%s won that land. " % by


## With open won boards a land can be played on after it is won: only the
## mark that made the line counts as winning it.
static func _just_closed(b: XoriaBoard, last: int) -> bool:
	var land := R.land_of(last)
	var bits := b.cross_bits[land] if b.to_move == R.RING else b.ring_bits[land]
	return R.has_line(bits) and not R.has_line(bits & ~(1 << R.field_of(last)))


## "I" for Wisp, "You", or a name.
static func _who(session: XoriaGameSession, player: int, wisp: bool) -> String:
	var seat := session.seat_of(player)
	if wisp and seat == session.computer_seat:
		return "I"
	return XoriaHud.seat_name(session, seat)
