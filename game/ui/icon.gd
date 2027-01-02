class_name XoriaIcon
extends Control
## Small drawn icons, so play mode 1 needs no icon art: the marks (a stroked X
## and circle with round caps), and the icons on round buttons.

enum { CROSS, RING, GEAR, MENU, BACK, ZOOM_OUT, TARGET, UNDO, TRAIL, UNKNOWN, SHUFFLE, CAMERA, LANDS, GLOBE, SHARE, COPY, TROPHY, DEVICE, CLOSE, HEART, WALK, DRONE, PLAY, PAUSE, PODIUM }

var kind := CROSS:
	set(v):
		kind = v
		queue_redraw()
var colour := XoriaPalette.CREAM:
	set(v):
		colour = v
		queue_redraw()
## Line width as a share of the icon's size.
var weight := 0.1


func _init(k: int = CROSS) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	match kind:
		CROSS, RING:
			draw_mark(self, c, s * 0.42, kind == CROSS, colour, maxf(2.0, s * 0.16))
		UNKNOWN:
			# Not yet known which mark: a dotted ring, as before a coin toss.
			for i in 8:
				var a := TAU * i / 8.0
				XoriaCrisp.circle(self, c + Vector2(cos(a), sin(a)) * s * 0.34, maxf(1.0, s * 0.07), colour)
		_:
			_draw_glyph(c, s * 0.42 if s > 30 else s * 0.5)


## A mark drawn as strokes: an X with round caps, or a circle.
static func draw_mark(ci: CanvasItem, c: Vector2, r: float, cross: bool, col: Color, w: float) -> void:
	if cross:
		var d := r * 0.78
		for pair in [[c - Vector2(d, d), c + Vector2(d, d)], [c + Vector2(-d, d), c + Vector2(d, -d)]]:
			XoriaCrisp.cap_line(ci, pair[0], pair[1], col, w)
	else:
		XoriaCrisp.arc(ci, c, r * 0.8, 0.0, TAU, 40, col, w)


## The moves button: a dotted path winding from a ring to a cross, each in its
## player's colour.
func _draw_trail(c: Vector2) -> void:
	var u := minf(size.x, size.y) / 42.0
	var at := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	var curves := [[Vector2(-8, 8), Vector2(6, 10), Vector2(4, -1), Vector2(-2, 0)],
		[Vector2(-2, 0), Vector2(-8, 1), Vector2(-6, -10), Vector2(8, -8)]]
	# A dot every 4 units along the path.
	var since := 0.0
	var last: Vector2 = curves[0][0]
	for q: Array in curves:
		for i in range(1, 41):
			var p: Vector2 = q[0].bezier_interpolate(q[1], q[2], q[3], i / 40.0)
			since += last.distance_to(p)
			last = p
			if since >= 4.0:
				since -= 4.0
				XoriaCrisp.circle(self, at.call(p.x, p.y), u, colour)
	draw_mark(self, at.call(-8, 8), 4.0 * u, false, XoriaPalette.RING, 2.8 * u)
	draw_mark(self, at.call(8, -8), 4.0 * u, true, XoriaPalette.CROSS, 3.0 * u)


func _draw_glyph(c: Vector2, r: float) -> void:
	var w := maxf(2.0, r * 0.2)
	var col := colour
	r *= 0.55
	match kind:
		GEAR:
			XoriaCrisp.arc(self, c, r * 0.62, 0.0, TAU, 32, col, w)
			for i in 8:
				var a := TAU * i / 8.0
				var dir := Vector2(cos(a), sin(a))
				XoriaCrisp.line(self, c + dir * r * 0.75, c + dir * r * 1.12, col, w * 1.2)
			XoriaCrisp.circle(self, c, r * 0.22, col)
		PLAY:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.85),
				c + Vector2(r * 0.95, 0), c + Vector2(-r * 0.55, r * 0.85)]), col)
		PAUSE:
			for x in [-0.45, 0.45]:
				_cap_line(c + Vector2(x * r, -r * 0.7), c + Vector2(x * r, r * 0.7), col, w * 1.5)
		MENU:
			for y in [-0.6, 0.0, 0.6]:
				_cap_line(c + Vector2(-r, y * r), c + Vector2(r, y * r), col, w)
		BACK:
			_cap_line(c + Vector2(r * 0.9, 0), c + Vector2(-r * 0.9, 0), col, w)
			_cap_line(c + Vector2(-r * 0.9, 0), c + Vector2(-r * 0.2, -r * 0.7), col, w)
			_cap_line(c + Vector2(-r * 0.9, 0), c + Vector2(-r * 0.2, r * 0.7), col, w)
		ZOOM_OUT:
			var lens := c + Vector2(-r * 0.2, -r * 0.2)
			XoriaCrisp.arc(self, lens, r * 0.7, 0.0, TAU, 32, col, w)
			_cap_line(lens + Vector2(r * 0.5, r * 0.5), c + Vector2(r, r), col, w * 1.2)
			_cap_line(lens - Vector2(r * 0.35, 0), lens + Vector2(r * 0.35, 0), col, w)
		TARGET:
			XoriaCrisp.arc(self, c, r * 0.62, 0.0, TAU, 32, col, w)
			XoriaCrisp.circle(self, c, r * 0.16, col)
			for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_cap_line(c + dir * r * 0.75, c + dir * r * 1.1, col, w)
		UNDO:
			XoriaCrisp.arc(self, c + Vector2(0, r * 0.1), r * 0.75, PI * 1.05, PI * 2.25, 24, col, w)
			var tip := c + Vector2(-r * 0.74, -r * 0.05)
			_cap_line(tip, tip + Vector2(-r * 0.05, -r * 0.6), col, w)
			_cap_line(tip, tip + Vector2(r * 0.55, -r * 0.2), col, w)
		LANDS:
			# Four rounded tiles: the lands seen from above.
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var tile := StyleBoxFlat.new()
				tile.draw_center = false
				tile.border_color = col
				tile.set_border_width_all(maxi(1, roundi(w * 0.8)))
				tile.set_corner_radius_all(maxi(1, roundi(r * 0.22)))
				tile.anti_aliasing = true
				var side := r * 0.95
				draw_style_box(tile, Rect2(c + q * r * 0.6 - Vector2.ONE * side * 0.5, Vector2.ONE * side))
		TRAIL:
			_draw_trail(c)
		CAMERA:
			# A camera body with a raised top and a round lens.
			r *= 0.86
			var body := [c + Vector2(-r, -r * 0.45), c + Vector2(-r * 0.42, -r * 0.45),
				c + Vector2(-r * 0.25, -r * 0.75), c + Vector2(r * 0.25, -r * 0.75),
				c + Vector2(r * 0.42, -r * 0.45), c + Vector2(r, -r * 0.45),
				c + Vector2(r, r * 0.75), c + Vector2(-r, r * 0.75), c + Vector2(-r, -r * 0.45)]
			# Thin lines: it is drawn large, where full weight looks heavy.
			XoriaCrisp.polyline(self, PackedVector2Array(body), col, w * 0.36)
			XoriaCrisp.arc(self, c + Vector2(0, r * 0.12), r * 0.36, 0.0, TAU, 28, col, w * 0.36)
		WALK:
			# Someone striding along.
			XoriaCrisp.circle(self, c + Vector2(r * 0.12, -r * 0.92), r * 0.24, col)
			var hip := c + Vector2(-r * 0.02, r * 0.15)
			var neck := c + Vector2(r * 0.08, -r * 0.45)
			_cap_line(neck, hip, col, w)
			_cap_line(neck, c + Vector2(r * 0.6, -r * 0.05), col, w * 0.85)
			_cap_line(neck, c + Vector2(-r * 0.5, -r * 0.02), col, w * 0.85)
			_cap_line(hip, c + Vector2(r * 0.5, r), col, w)
			_cap_line(hip, c + Vector2(-r * 0.55, r * 0.95), col, w)
		DRONE:
			# A drone from above: a body with four rotors.
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				_cap_line(c, c + q * r * 0.6, col, w * 0.8)
				XoriaCrisp.arc(self, c + q * r * 0.68, r * 0.34, 0.0, TAU, 20, col, w * 0.7)
			XoriaCrisp.circle(self, c, r * 0.26, col)
		GLOBE:
			# A globe: playing online.
			XoriaCrisp.arc(self, c, r, 0.0, TAU, 40, col, w * 0.8)
			_cap_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, w * 0.7)
			var lon := PackedVector2Array()
			for i in 25:
				var a := -PI * 0.5 + PI * i / 24.0
				lon.append(c + Vector2(cos(a) * r * 0.45, sin(a) * r))
			XoriaCrisp.polyline(self, lon, col, w * 0.7)
			var lon2 := PackedVector2Array()
			for p in lon:
				lon2.append(Vector2(2.0 * c.x - p.x, p.y))
			XoriaCrisp.polyline(self, lon2, col, w * 0.7)
		DEVICE:
			# A phone standing up: one device, taking turns (Offline).
			var box := StyleBoxFlat.new()
			box.draw_center = false
			box.border_color = col
			box.set_border_width_all(maxi(1, roundi(w * 0.8)))
			box.set_corner_radius_all(maxi(2, roundi(r * 0.3)))
			box.anti_aliasing = true
			draw_style_box(box, Rect2(c - Vector2(r * 0.6, r), Vector2(r * 1.2, r * 2.0)))
			_cap_line(c + Vector2(-r * 0.18, r * 0.66), c + Vector2(r * 0.18, r * 0.66), col, w * 0.8)
		SHARE:
			# An arrow up out of an open box: send to another app.
			_cap_line(c + Vector2(0, r * 0.35), c + Vector2(0, -r), col, w)
			_cap_line(c + Vector2(0, -r), c + Vector2(-r * 0.45, -r * 0.55), col, w)
			_cap_line(c + Vector2(0, -r), c + Vector2(r * 0.45, -r * 0.55), col, w)
			XoriaCrisp.polyline(self, PackedVector2Array([c + Vector2(-r * 0.4, -r * 0.1), c + Vector2(-r * 0.85, -r * 0.1),
				c + Vector2(-r * 0.85, r), c + Vector2(r * 0.85, r), c + Vector2(r * 0.85, -r * 0.1),
				c + Vector2(r * 0.4, -r * 0.1)]), col, w)
		COPY:
			# Two overlapping sheets.
			var back := StyleBoxFlat.new()
			back.draw_center = false
			back.border_color = col
			back.set_border_width_all(maxi(1, roundi(w * 0.8)))
			back.set_corner_radius_all(maxi(1, roundi(r * 0.2)))
			back.anti_aliasing = true
			draw_style_box(back, Rect2(c + Vector2(-r, -r), Vector2.ONE * r * 1.3))
			draw_style_box(back, Rect2(c + Vector2(-r * 0.3, -r * 0.3), Vector2.ONE * r * 1.3))
		TROPHY:
			# A cup on a stem: Achievements.
			XoriaCrisp.polyline(self, PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.85), c + Vector2(r * 0.7, -r * 0.85),
				c + Vector2(r * 0.55, -r * 0.1), c + Vector2(0, r * 0.2), c + Vector2(-r * 0.55, -r * 0.1),
				c + Vector2(-r * 0.7, -r * 0.85)]), col, w)
			_cap_line(c + Vector2(0, r * 0.2), c + Vector2(0, r * 0.7), col, w)
			_cap_line(c + Vector2(-r * 0.45, r * 0.85), c + Vector2(r * 0.45, r * 0.85), col, w)
		PODIUM:
			# Three bars side by side, the middle one tallest: Leaderboards.
			for bar: Array in [[-0.72, 0.0], [0.0, -0.75], [0.72, 0.3]]:
				_cap_line(c + Vector2(bar[0] * r, bar[1] * r), c + Vector2(bar[0] * r, r * 0.75), col, w * 1.35)
		CLOSE:
			# A thin X: close a panel.
			var d := r * 0.62
			_cap_line(c + Vector2(-d, -d), c + Vector2(d, d), col, w * 0.75)
			_cap_line(c + Vector2(-d, d), c + Vector2(d, -d), col, w * 0.75)
		HEART:
			# A filled heart: two round lobes over a point (About, Created with).
			var lobe := r * 0.52
			XoriaCrisp.circle(self, c + Vector2(-lobe * 0.92, -r * 0.28), lobe, col)
			XoriaCrisp.circle(self, c + Vector2(lobe * 0.92, -r * 0.28), lobe, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.98, -r * 0.12),
				c + Vector2(r * 0.98, -r * 0.12), c + Vector2(0, r * 0.95)]), col)
		SHUFFLE:
			# Two paths that cross, each ending in an arrow: another name.
			for sgn: float in [-1.0, 1.0]:
				var path := PackedVector2Array([c + Vector2(-r * 1.2, -sgn * r * 0.62)])
				var from := c + Vector2(-r * 0.75, -sgn * r * 0.62)
				var to := c + Vector2(r * 0.45, sgn * r * 0.62)
				var bend := Vector2(r * 0.55, 0)
				for i in 17:
					path.append(from.bezier_interpolate(from + bend, to - bend, to, i / 16.0))
				var tip := c + Vector2(r * 1.2, sgn * r * 0.62)
				path.append(tip)
				XoriaCrisp.polyline(self, path, col, w * 0.65)
				XoriaCrisp.circle(self, path[0], w * 0.325, col)
				for barb: float in [-1.0, 1.0]:
					_cap_line(tip, tip + Vector2(-r * 0.38, barb * r * 0.38), col, w * 0.65)


func _cap_line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	XoriaCrisp.cap_line(self, a, b, col, w)
