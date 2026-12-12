class_name XoriaRulesDiagram
extends Control
## The illustration for one step of How to play: the big board drawn flat,
## with the step's idea lit up. No art needed, so it works in play mode 1.

const PAL = preload("res://game/ui/palette.gd")
const R = preload("res://core/rules.gd")

var step := 0:
	set(v):
		step = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(300, 300)


func _draw() -> void:
	var side := minf(size.x, size.y)
	var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	var cell := side / 9.0
	draw_rect(Rect2(origin, Vector2(side, side)), Color(0.42, 0.43, 0.45))
	match step:
		0: # A land is a small board: three in a row wins it.
			_glow_land(origin, cell, 0, PAL.CROSS)
			for f in [0, 4, 8]:
				_mark(origin, cell, R.move_of(0, f), R.CROSS)
			_mark(origin, cell, R.move_of(0, 2), R.RING)
			_mark(origin, cell, R.move_of(0, 3), R.RING)
		1: # The field you play sends the other player to that land.
			_mark(origin, cell, R.move_of(4, 2), R.CROSS)
			_glow_land(origin, cell, 2, Color(1, 0.95, 0.8))
			_arrow(origin, cell, R.move_of(4, 2), 2)
		2: # A won land shows one great mark; a full land with no line is grey.
			_tint_land(origin, cell, 3, PAL.RING)
			_great(origin, cell, 3, R.RING)
			_tint_land(origin, cell, 5, Color(0.3, 0.3, 0.3))
			var tie := [R.CROSS, R.RING, R.CROSS, R.CROSS, R.RING, R.RING, R.RING, R.CROSS, R.CROSS]
			for f in 9:
				_mark(origin, cell, R.move_of(5, f), tie[f])
		3: # Sent to a closed land: play in any open land.
			_tint_land(origin, cell, 6, PAL.CROSS)
			_great(origin, cell, 6, R.CROSS)
			_mark(origin, cell, R.move_of(1, 6), R.RING)
			for l in 9:
				if l != 6:
					_glow_land(origin, cell, l, PAL.CROSS)
			_arrow(origin, cell, R.move_of(1, 6), 6)
		4: # Three lands in a row win the game.
			for l in [2, 4, 6]:
				_tint_land(origin, cell, l, PAL.RING)
				_great(origin, cell, l, R.RING)
			var a := _land_centre(origin, cell, 2)
			var b := _land_centre(origin, cell, 6)
			draw_line(a, b, Color(PAL.RING, 0.9), cell * 0.35)
	# The grid on top: thin lanes, thick walls.
	for i in 10:
		var w := 4.0 if i % 3 == 0 else 1.5
		var c := Color(0.18, 0.18, 0.2) if i % 3 == 0 else Color(0.3, 0.3, 0.32)
		draw_line(origin + Vector2(i * cell, 0), origin + Vector2(i * cell, side), c, w)
		draw_line(origin + Vector2(0, i * cell), origin + Vector2(side, i * cell), c, w)


func _cell_rect(origin: Vector2, cell: float, move: int) -> Rect2:
	var c := XoriaGeometry.grid_cell(move)
	return Rect2(origin + Vector2(c.x, c.y) * cell, Vector2(cell, cell))


func _land_rect(origin: Vector2, cell: float, land: int) -> Rect2:
	return Rect2(origin + Vector2(land % 3, land / 3) * cell * 3.0, Vector2(cell, cell) * 3.0)


func _land_centre(origin: Vector2, cell: float, land: int) -> Vector2:
	return _land_rect(origin, cell, land).get_center()


func _glow_land(origin: Vector2, cell: float, land: int, colour: Color) -> void:
	draw_rect(_land_rect(origin, cell, land), Color(colour, 0.35))


func _tint_land(origin: Vector2, cell: float, land: int, colour: Color) -> void:
	draw_rect(_land_rect(origin, cell, land), Color(colour, 0.55))


func _mark(origin: Vector2, cell: float, move: int, player: int, scale_by: float = 1.0) -> void:
	var r := _cell_rect(origin, cell, move)
	_draw_mark(r.get_center(), cell * 0.32 * scale_by, player)


func _great(origin: Vector2, cell: float, land: int, player: int) -> void:
	_draw_mark(_land_centre(origin, cell, land), cell * 1.0, player)


func _draw_mark(c: Vector2, h: float, player: int) -> void:
	var col := PAL.colour_of(player)
	var w := maxf(2.0, h * 0.35)
	if player == R.CROSS:
		draw_line(c - Vector2(h, h), c + Vector2(h, h), col, w)
		draw_line(c + Vector2(-h, h), c + Vector2(h, -h), col, w)
	else:
		draw_arc(c, h, 0.0, TAU, 32, col, w)


func _arrow(origin: Vector2, cell: float, from_move: int, to_land: int) -> void:
	var a := _cell_rect(origin, cell, from_move).get_center()
	var b := _land_centre(origin, cell, to_land)
	var col := Color(1, 0.95, 0.8, 0.95)
	draw_line(a, b, col, 3.0)
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon([b, b - dir * 14 + side * 8, b - dir * 14 - side * 8], col)
