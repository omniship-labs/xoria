class_name XoriaRules
extends RefCounted
## Constants and pure helpers for ultimate tic-tac-toe (Game design, section 1).
##
## A move is a number from 0 to 80: land * 9 + field. Lands and fields are both
## numbered 0 to 8, left to right and top to bottom. A small board is held as two
## 9-bit numbers, one per player, and a 512-entry table says whether a pattern
## holds three in a row, so every win check is one lookup (Technical design,
## Game state).

## Who owns a field, a land or the game.
const NONE := 0
const CROSS := 1
const RING := 2
## A land that filled with no line, or a game that ended with no line.
const TIED := 3

## The land the next player is sent to when they may play in any open land.
const ANY_LAND := -1

const FULL := 0b111111111

const LINES: Array[int] = [
	0b000000111, 0b000111000, 0b111000000, # rows
	0b001001001, 0b010010010, 0b100100100, # columns
	0b100010001, 0b001010100,              # diagonals
]

static var _wins: PackedByteArray = _build_win_table()


static func _build_win_table() -> PackedByteArray:
	var table := PackedByteArray()
	table.resize(512)
	for pattern in 512:
		for line in LINES:
			if pattern & line == line:
				table[pattern] = 1
				break
	return table


## True when the 9-bit pattern holds three in a row.
static func has_line(pattern: int) -> bool:
	return _wins[pattern & FULL] == 1


## The first line (as a 9-bit pattern) inside the pattern, or 0 when there is none.
static func line_in(pattern: int) -> int:
	for line in LINES:
		if pattern & line == line:
			return line
	return 0


## The indexes 0 to 8 set in a 9-bit pattern.
static func cells_of(pattern: int) -> Array[int]:
	var out: Array[int] = []
	for i in 9:
		if pattern & (1 << i):
			out.append(i)
	return out


static func move_of(land: int, field: int) -> int:
	return land * 9 + field


static func land_of(move: int) -> int:
	return move / 9


static func field_of(move: int) -> int:
	return move % 9


static func other(player: int) -> int:
	return RING if player == CROSS else CROSS


static func is_valid_move_number(move: int) -> bool:
	return move >= 0 and move < 81
