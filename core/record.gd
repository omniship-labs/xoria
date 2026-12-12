class_name XoriaRecord
extends RefCounted
## A game record: the rule toggles plus the list of moves (Technical design,
## Game state). The same record serves saves, replays, nearby play and Mirrow's
## learning, so there is one format to test.
##
## The record keeps every board it has passed through, so undo is a pop.

const R = preload("res://core/rules.gd")
const FORMAT := "xoria-record"
const VERSION := 1

## Rule toggles, all off by default (Game design, section 1). Only stored for
## now: the rules core plays them from issue #9.
var toggles := {
	"most_boards_wins": false,
	"open_won_boards": false,
	"swap_rule": false,
}

var _boards: Array[XoriaBoard] = [XoriaBoard.new_game()]


static func new_game() -> XoriaRecord:
	return XoriaRecord.new()


## The current position.
func board() -> XoriaBoard:
	return _boards[-1]


func moves() -> PackedInt32Array:
	return board().moves


func move_count() -> int:
	return board().moves.size()


## Plays a move. Returns false, and changes nothing, when it is illegal.
func play(move: int) -> bool:
	var next := board().play(move)
	if next == null:
		return false
	_boards.append(next)
	return true


func can_undo() -> bool:
	return _boards.size() > 1


## Takes back the last move. Returns the move taken back, or -1.
func undo() -> int:
	if not can_undo():
		return -1
	var last := board().moves[-1]
	_boards.pop_back()
	return last


## The board after the first n moves (0 is the empty board), for replays.
func board_at(n: int) -> XoriaBoard:
	return _boards[clampi(n, 0, _boards.size() - 1)]


func to_dict() -> Dictionary:
	var list := []
	for mv in moves():
		list.append(mv)
	return {
		"format": FORMAT,
		"version": VERSION,
		"toggles": toggles.duplicate(),
		"moves": list,
	}


func to_json() -> String:
	return JSON.stringify(to_dict())


## Builds a record from a dictionary, replaying and checking every move.
## Returns null when the data isn't a record or holds an illegal move.
static func from_dict(data: Variant) -> XoriaRecord:
	if typeof(data) != TYPE_DICTIONARY:
		return null
	if data.get("format") != FORMAT or int(data.get("version", 0)) != VERSION:
		return null
	var rec := XoriaRecord.new()
	var t: Variant = data.get("toggles", {})
	if typeof(t) == TYPE_DICTIONARY:
		for key in rec.toggles:
			if t.has(key):
				rec.toggles[key] = bool(t[key])
	var list: Variant = data.get("moves", [])
	if typeof(list) != TYPE_ARRAY:
		return null
	for mv in list:
		if typeof(mv) != TYPE_INT and typeof(mv) != TYPE_FLOAT:
			return null
		if not rec.play(int(mv)):
			return null
	return rec


static func from_json(text: String) -> XoriaRecord:
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return from_dict(json.data)


## Saves the record to a file (for example under user://). Returns an Error.
func save_to(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json())
	f.close()
	return OK


static func load_from(path: String) -> XoriaRecord:
	if not FileAccess.file_exists(path):
		return null
	return from_json(FileAccess.get_file_as_string(path))
