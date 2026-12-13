class_name XoriaGeometry
extends RefCounted
## Where lands and fields sit in the world, in metres (Art bible, Making the art
## in Blender, step 2): a field is 4 m across, a land 12 m, the whole board 36 m.
##
## Board space: the board's centre is the origin, +X runs east (left to right on
## screen), +Z runs south (top to bottom on screen) and the ground is y = 0.
## Land 0 is the top-left land and field 0 the top-left field of a land, as in
## the rules core. Everything here is maths on board space, so it holds when a
## headset scales the board node and puts it on a table.

const R = preload("res://core/rules.gd")

const FIELD_SIZE := 4.0
const LAND_SIZE := 12.0
const BOARD_SIZE := 36.0
const HALF_BOARD := 18.0


## Column and row, 0 to 8, of a move's field on the whole 9 by 9 grid.
static func grid_cell(move: int) -> Vector2i:
	var land := R.land_of(move)
	var field := R.field_of(move)
	return Vector2i((land % 3) * 3 + field % 3, (land / 3) * 3 + field / 3)


static func move_at_cell(cell: Vector2i) -> int:
	if cell.x < 0 or cell.x > 8 or cell.y < 0 or cell.y > 8:
		return -1
	var land := (cell.y / 3) * 3 + cell.x / 3
	var field := (cell.y % 3) * 3 + cell.x % 3
	return R.move_of(land, field)


## The centre of a field on the ground, in board space.
static func field_center(move: int) -> Vector3:
	var c := grid_cell(move)
	return Vector3((c.x - 4) * FIELD_SIZE, 0.0, (c.y - 4) * FIELD_SIZE)


## The centre of a land on the ground, in board space.
static func land_center(land: int) -> Vector3:
	return Vector3((land % 3 - 1) * LAND_SIZE, 0.0, (land / 3 - 1) * LAND_SIZE)


## The move whose field holds a ground point in board space, or -1 off the board.
static func move_at_point(p: Vector3) -> int:
	if absf(p.x) > HALF_BOARD or absf(p.z) > HALF_BOARD:
		return -1
	var cx := clampi(floori((p.x + HALF_BOARD) / FIELD_SIZE), 0, 8)
	var cz := clampi(floori((p.z + HALF_BOARD) / FIELD_SIZE), 0, 8)
	return move_at_cell(Vector2i(cx, cz))


## The land that holds a ground point in board space, or -1 off the board.
static func land_at_point(p: Vector3) -> int:
	var mv := move_at_point(p)
	return -1 if mv < 0 else R.land_of(mv)
