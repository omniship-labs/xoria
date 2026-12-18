class_name XoriaMiniMap
extends Control
## The overview map: the nine lands as a 3 by 3 of tiles, with small marks,
## a big mark and a colour wash on won lands, grey on tied lands, and a glowing
## edge in the mover's colour on the lands to play in. Game over also edges the
## winning lands in the winner's colour with a white glowing line through them.
## The last mark played sits on a pale disc with a slowly pulsing ring in its
## player's colour, and an arrow runs from it to the land it sent the next
## player to (dashed when that land is closed and the next player may play
## anywhere). In play the map can be tapped: land_tapped asks to fly there,
## and the land only being looked at gets a dashed outline.

## A land on the map was tapped or clicked (only when tappable).
signal land_tapped(land: int)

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
## The land only being looked at, outlined; -1 for none.
var peek_land := -1:
	set(v):
		peek_land = v
		queue_redraw()
## Taps and clicks on a land send land_tapped; off, the map lets them through.
var tappable := false:
	set(v):
		tappable = v
		mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
## Holds the last move's ring still (Settings, Reduced motion).
var reduced_motion := false
var _clock := 0.0


func _init(side: float = 120.0) -> void:
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## The land under a point on the map, or -1 between lands and outside.
func land_at(pos: Vector2) -> int:
	for land in 9:
		if land_rect(land).grow(_tile().y * 0.5).has_point(pos):
			return land
	return -1


func _gui_input(event: InputEvent) -> void:
	if not tappable:
		return
	var mb := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var at := Vector2(-1, -1)
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		at = mb.position
	elif touch and touch.pressed:
		at = touch.position
	else:
		return
	var land := land_at(at)
	if land >= 0:
		land_tapped.emit(land)
	accept_event()


func _process(delta: float) -> void:
	if reduced_motion or route(board).is_empty() or not is_visible_in_tree():
		return
	_clock += delta
	queue_redraw()


## The last move and where it sent the next player, or {} before the first
## move: {move, land, field, who, to: the land sent to, anywhere: that land is
## closed so the next player may play in any open land}.
static func route(b: XoriaBoard) -> Dictionary:
	if b == null or b.moves.is_empty():
		return {}
	var mv := b.moves[b.moves.size() - 1]
	var land := R.land_of(mv)
	var field := R.field_of(mv)
	return {move = mv, land = land, field = field, who = b.field_owner(land, field), to = field,
		anywhere = not b.is_land_open(field)}


## Centre of a field on the map.
func field_centre(land: int, field: int) -> Vector2:
	var r := land_rect(land)
	return r.position + Vector2(field % 3 + 0.5, field / 3 + 0.5) * (r.size.x / 3.0)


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
	var last := route(board)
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
		# Small marks on the fields; the last one played on a pale disc.
		var cell := r.size.x / 3.0
		for f in 9:
			var who := board.field_owner(land, f)
			if who == R.CROSS or who == R.RING:
				var cc := r.position + Vector2(f % 3 + 0.5, f / 3 + 0.5) * cell
				var col := PAL.colour_of(who)
				if last.get("land", -1) == land and last.get("field", -1) == f:
					_draw_last(cc, cell, who)
					col = col.darkened(0.45) if PAL.dark else col.lightened(0.35)
				XoriaIcon.draw_mark(self, cc, cell * 0.36, who == R.CROSS, col,
					maxf(1.2, cell * 0.16))
	if not last.is_empty() and not show_win and not board.is_over():
		_draw_route(last, t, mover)
	if peek_land >= 0 and not show_win:
		_draw_peek(land_rect(peek_land).grow(t.x * 0.07), t)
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
			XoriaCrisp.line(self, a, b, Color(1, 1, 1, 0.35), maxf(6.0, t.x * 0.3))
			XoriaCrisp.line(self, a, b, Color(1, 1, 1, 0.95), maxf(2.5, t.x * 0.1))


## The pale disc and pulsing ring behind the last mark played.
func _draw_last(c: Vector2, cell: float, who: int) -> void:
	XoriaCrisp.circle(self, c, cell * 0.5, Color(PAL.PRIMARY, 0.9))
	var pulse := 1.0 if reduced_motion else 0.55 + 0.45 * cos(_clock * TAU / 1.6)
	XoriaCrisp.arc(self, c, cell * 0.68, 0.0, TAU, 32, Color(PAL.colour_of(who), pulse), maxf(1.2, cell * 0.12))


## The arrow from the last mark to the land it sends the next player to. Bent
## a little so it never runs along the grid lines; dashed when that land is
## closed (its big mark shows why).
func _draw_route(last: Dictionary, t: Vector2, mover: int) -> void:
	if last.land == last.to:
		return  # Sent back to the same land: the ring already sits inside it.
	var cell := t.x / 3.0
	var a := field_centre(last.land, last.field)
	var target := land_rect(last.to).get_center()
	var dir := (target - a).normalized()
	var start := a + dir * cell * 0.85
	var end := target - dir * t.x * 0.36
	var length := start.distance_to(end)
	var bend := start.lerp(end, 0.5) + Vector2(-dir.y, dir.x) * length * 0.18
	var pts := PackedVector2Array()
	for i in 13:
		var k := i / 12.0
		pts.append(start.lerp(bend, k).lerp(bend.lerp(end, k), k))
	var col: Color = Color(PAL.CREAM, 0.85) if last.anywhere else PAL.colour_of(mover)
	var w := maxf(1.5, t.x * 0.06)
	XoriaCrisp.polyline(self, pts, PAL.GLASS_SHADOW, w * 2.0)
	if last.anywhere:
		for i in range(0, pts.size() - 1, 2):
			XoriaCrisp.line(self, pts[i], pts[i + 1], col, w)
	else:
		XoriaCrisp.polyline(self, pts, col, w)
	var head := (end - pts[pts.size() - 2]).normalized()
	var side := Vector2(-head.y, head.x)
	var hs := maxf(4.0, t.x * 0.15)
	draw_colored_polygon(PackedVector2Array([end + head * hs * 0.4,
		end - head * hs + side * hs * 0.7, end - head * hs - side * hs * 0.7]), col)


## A dashed outline around the land only being looked at.
func _draw_peek(r: Rect2, t: Vector2) -> void:
	var w := maxf(1.5, t.x * 0.055)
	var dash := maxf(3.0, t.x * 0.11)
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		draw_dashed_line(c[i], c[(i + 1) % 4], PAL.CREAM, w, dash, true, true)
