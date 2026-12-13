class_name XoriaMiniMap
extends Control
## The overview map: the nine lands as a 3 by 3 of tiles, with small marks,
## a big mark and a colour wash on won lands, grey on tied lands, and a glowing
## edge in the mover's colour on the lands to play in. Game over also edges the
## winning lands in the winner's colour with a white glowing line through them.

const R = preload("res://core/rules.gd")
const PAL = preload("res://game/ui/palette.gd")

var board: XoriaBoard:
	set(v):
		board = v
		queue_redraw()
## Show the winning line (Game over) instead of the lands to play in.
var show_win := false:
	set(v):
		show_win = v
		queue_redraw()


func _init(side: float = 120.0) -> void:
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## Tile side and gap for this size: 36 and 4 at 116 px, scaled.
func _tile() -> Vector2:
	var side := minf(size.x, size.y)
	var k := side / 116.0
	return Vector2(36.0 * k, 4.0 * k)


func land_rect(land: int) -> Rect2:
	var t := _tile()
	var side := minf(size.x, size.y)
	var origin := (size - Vector2(side, side)) * 0.5 + Vector2.ONE * (side - (3 * t.x + 2 * t.y)) * 0.5
	return Rect2(origin + Vector2(land % 3, land / 3) * (t.x + t.y), Vector2(t.x, t.x))


func _draw() -> void:
	var t := _tile()
	var radius := roundi(8.0 * t.x / 36.0)
	var playable: Array[int] = []
	var mover := R.CROSS
	if board != null and not board.is_over():
		playable = board.playable_lands()
		mover = board.to_move
	for land in 9:
		var r := land_rect(land)
		var owner := board.land_owner[land] if board else R.NONE
		var fill := PAL.MAP_LAND
		if owner == R.TIED:
			fill = PAL.MAP_TIED
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.set_corner_radius_all(radius)
		box.anti_aliasing = true
		if playable.has(land) and not show_win:
			box.border_color = PAL.colour_of(mover)
			box.set_border_width_all(maxi(1, roundi(2.0 * t.x / 36.0)))
			box.shadow_color = Color(PAL.colour_of(mover), 0.45)
			box.shadow_size = roundi(6.0 * t.x / 36.0)
		draw_style_box(box, r)
		if owner == R.CROSS or owner == R.RING:
			var wash := StyleBoxFlat.new()
			wash.bg_color = Color(PAL.colour_of(owner), 0.22)
			wash.set_corner_radius_all(radius)
			draw_style_box(wash, r)
			XoriaIcon.draw_mark(self, r.get_center(), r.size.x * 0.4, owner == R.CROSS,
				PAL.colour_of(owner), maxf(2.0, r.size.x * 0.12))
			continue
		if board == null:
			continue
		# Small marks on the fields.
		var cell := r.size.x / 3.0
		for f in 9:
			var who := board.field_owner(land, f)
			if who == R.CROSS or who == R.RING:
				var cc := r.position + Vector2(f % 3 + 0.5, f / 3 + 0.5) * cell
				XoriaIcon.draw_mark(self, cc, cell * 0.36, who == R.CROSS, PAL.colour_of(who),
					maxf(1.2, cell * 0.16))
	if show_win and board != null and board.is_over() and board.winner != R.TIED:
		var lands := R.cells_of(board.winning_lands)
		var col := PAL.colour_of(board.winner)
		for land in lands:
			var edge := StyleBoxFlat.new()
			edge.draw_center = false
			edge.border_color = col
			edge.set_border_width_all(maxi(2, roundi(3.0 * t.x / 36.0)))
			edge.set_corner_radius_all(radius)
			edge.shadow_color = Color(col, 0.5)
			edge.shadow_size = roundi(8.0 * t.x / 36.0)
			draw_style_box(edge, land_rect(land))
		if lands.size() == 3:
			var a := land_rect(lands[0]).get_center()
			var b := land_rect(lands[2]).get_center()
			draw_line(a, b, Color(1, 1, 1, 0.35), maxf(6.0, t.x * 0.3), true)
			draw_line(a, b, Color(1, 1, 1, 0.95), maxf(2.5, t.x * 0.1), true)
