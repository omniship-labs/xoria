class_name XoriaRulesDiagram
extends Control
## The illustration for one step of How to play: the big board drawn flat,
## with the step's idea lit up. No art needed, so it works in play mode 1.

const PAL = preload("res://game/ui/palette.gd")
const R = preload("res://core/rules.gd")

var step := 0:
	set(v):
		step = v
		elapsed = 0.0
		queue_redraw()

## Each step plays as a short loop: marks are placed one by one, the arrow
## grows to the land it sends the other player to, lands light up or are won.
## It holds on the finished picture, then starts again.
const LOOP := 4.6
## Seconds into the current loop.
var elapsed := 0.0
## Reduced motion: no loop, only the finished picture.
var still := false:
	set(v):
		still = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(300, 300)


func _process(delta: float) -> void:
	if still or not is_visible_in_tree():
		return
	elapsed = fmod(elapsed + delta, LOOP)
	queue_redraw()


## How far along a part of the loop is, 0 to 1, eased. Always 1 when still.
func progress(start: float, length: float) -> float:
	if still:
		return 1.0
	return smoothstep(0.0, 1.0, clampf((elapsed - start) / length, 0.0, 1.0))


## A mark's size as it is placed: it pops in, a little too big, then settles.
func pop(start: float) -> float:
	if still:
		return 1.0
	var t := clampf((elapsed - start) / 0.32, 0.0, 1.0)
	if t <= 0.0:
		return 0.0
	var c := 1.70158
	var u := t - 1.0
	return 1.0 + (c + 1.0) * u * u * u + c * u * u


func _draw() -> void:
	var side := minf(size.x, size.y)
	var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	var cell := side / 9.0
	draw_rect(Rect2(origin, Vector2(side, side)), Color(0.42, 0.43, 0.45))
	match step:
		0: # A land is a small board: three in a row wins it.
			_glow_land(origin, cell, 0, PAL.CROSS, progress(2.5, 0.5))
			# The winning line, a soft light under the three crosses.
			_line(_cell_rect(origin, cell, R.move_of(0, 0)).get_center(),
				_cell_rect(origin, cell, R.move_of(0, 8)).get_center(), Color(1, 0.95, 0.8), cell * 0.3,
				progress(2.5, 0.5), 0.55)
			var moves := [[0, R.CROSS], [2, R.RING], [4, R.CROSS], [3, R.RING], [8, R.CROSS]]
			for i in moves.size():
				_mark(origin, cell, R.move_of(0, moves[i][0]), moves[i][1], pop(0.3 + 0.42 * i))
		1: # The field you play sends the other player to that land.
			var k := progress(1.6, 0.5)
			_glow_land(origin, cell, 2, Color(1, 0.95, 0.8), k * (0.75 + 0.25 * _pulse(2.1)))
			_flash_field(origin, cell, 2, progress(0.9, 0.3) * (1.0 - progress(1.6, 0.6)))
			_mark(origin, cell, R.move_of(4, 2), R.CROSS, pop(0.3))
			_arrow(origin, cell, R.move_of(4, 2), 2, progress(0.9, 0.7))
		2: # A won land shows one great mark; a full land with no line is grey.
			var won := progress(1.7, 0.5)
			_tint_land(origin, cell, 3, PAL.RING, won)
			var plays := [[0, R.RING], [1, R.CROSS], [4, R.RING], [2, R.CROSS], [8, R.RING]]
			for i in plays.size():
				_mark(origin, cell, R.move_of(3, plays[i][0]), plays[i][1], pop(0.3 + 0.25 * i), 1.0 - won)
			_great(origin, cell, 3, R.RING, won)
			var tie := [R.CROSS, R.RING, R.CROSS, R.CROSS, R.RING, R.RING, R.RING, R.CROSS, R.CROSS]
			var grey := progress(3.0, 0.6)
			_tint_land(origin, cell, 5, Color(0.3, 0.3, 0.3), grey)
			for f in 9:
				_mark(origin, cell, R.move_of(5, f), tie[f], pop(1.8 + 0.12 * f), 1.0 - 0.45 * grey)
		3: # Sent to a closed land: play in any open land.
			_tint_land(origin, cell, 6, PAL.CROSS)
			_great(origin, cell, 6, R.CROSS)
			_mark(origin, cell, R.move_of(1, 6), R.RING, pop(0.3))
			var order := [3, 7, 4, 0, 8, 5, 1, 2]
			for i in order.size():
				_glow_land(origin, cell, order[i], PAL.CROSS, progress(1.8 + 0.09 * i, 0.35))
			_arrow(origin, cell, R.move_of(1, 6), 6, progress(0.9, 0.6), 1.0 - 0.6 * progress(1.8, 0.4))
		4: # Three lands in a row win the game.
			for i in 3:
				var l: int = [2, 4, 6][i]
				var k := progress(0.3 + 0.5 * i, 0.4)
				_tint_land(origin, cell, l, PAL.RING, k)
				_great(origin, cell, l, R.RING, k)
			_line(_land_centre(origin, cell, 2), _land_centre(origin, cell, 6), PAL.RING, cell * 0.35,
				progress(2.0, 0.6), 0.9)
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


func _glow_land(origin: Vector2, cell: float, land: int, colour: Color, k: float = 1.0) -> void:
	if k > 0.0:
		draw_rect(_land_rect(origin, cell, land), Color(colour, 0.35 * k))


func _tint_land(origin: Vector2, cell: float, land: int, colour: Color, k: float = 1.0) -> void:
	if k > 0.0:
		draw_rect(_land_rect(origin, cell, land), Color(colour, 0.55 * k))


## A soft flash on the field whose place picks the next land.
func _flash_field(origin: Vector2, cell: float, field: int, k: float) -> void:
	if k > 0.0:
		draw_rect(_cell_rect(origin, cell, R.move_of(4, field)), Color(1, 0.95, 0.8, 0.45 * k))


## 0 to 1 and back, once a second, from a moment in the loop.
func _pulse(from: float) -> float:
	if still or elapsed < from:
		return 1.0
	return 0.5 + 0.5 * cos((elapsed - from) * TAU)


func _mark(origin: Vector2, cell: float, move: int, player: int, scale_by: float = 1.0,
		alpha: float = 1.0) -> void:
	var r := _cell_rect(origin, cell, move)
	_draw_mark(r.get_center(), cell * 0.32 * scale_by, player, alpha)


func _great(origin: Vector2, cell: float, land: int, player: int, k: float = 1.0) -> void:
	_draw_mark(_land_centre(origin, cell, land), cell * lerpf(0.6, 1.0, k), player, k)


func _draw_mark(c: Vector2, h: float, player: int, alpha: float = 1.0) -> void:
	if h <= 0.0 or alpha <= 0.0:
		return
	var col := Color(PAL.colour_of(player), alpha)
	var w := maxf(2.0, h * 0.35)
	if player == R.CROSS:
		draw_line(c - Vector2(h, h), c + Vector2(h, h), col, w)
		draw_line(c + Vector2(-h, h), c + Vector2(h, -h), col, w)
	else:
		draw_arc(c, h, 0.0, TAU, 32, col, w)


## A line drawn from a towards b, k of the way.
func _line(a: Vector2, b: Vector2, colour: Color, width: float, k: float, alpha: float = 0.9) -> void:
	if k > 0.0:
		draw_line(a, a.lerp(b, k), Color(colour, alpha), width)


## The arrow from a field to the land it sends the other player to, grown k
## of the way.
func _arrow(origin: Vector2, cell: float, from_move: int, to_land: int, k: float = 1.0,
		alpha: float = 0.95) -> void:
	if k <= 0.0:
		return
	var a := _cell_rect(origin, cell, from_move).get_center()
	var b := a.lerp(_land_centre(origin, cell, to_land), k)
	var col := Color(1, 0.95, 0.8, alpha)
	draw_line(a, b, col, 3.0)
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	# The head grows with the arrow, so a short one isn't all head.
	var head := minf(1.0, a.distance_to(b) / 28.0)
	draw_colored_polygon([b, b - dir * 14 * head + side * 8 * head, b - dir * 14 * head - side * 8 * head], col)
