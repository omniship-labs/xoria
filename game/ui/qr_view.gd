class_name XoriaQrView
extends Control
## Draws a QR code (XoriaQr) as dark squares on a cream card with a quiet
## border, as on the Can't find them? board. Always the night colours, so the
## code stays dark on light in both themes, as scanners expect.

const PAL = preload("res://game/ui/palette.gd")
## Light squares around the code, as the standard asks.
const QUIET := 2

var text := "":
	set(v):
		text = v
		_modules = XoriaQr.encode(v) if not v.is_empty() else []
		queue_redraw()
var _modules: Array = []


func _draw() -> void:
	if _modules.is_empty():
		return
	var box := StyleBoxFlat.new()
	box.bg_color = PAL.tokens(true).CREAM
	box.set_corner_radius_all(16)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var n := _modules.size() + QUIET * 2
	var cell := floorf(minf(size.x, size.y) / n)
	var origin := ((size - Vector2.ONE * cell * n) * 0.5).floor() + Vector2.ONE * cell * QUIET
	for y in _modules.size():
		var row: Array = _modules[y]
		for x in row.size():
			if row[x]:
				draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2.ONE * cell), PAL.tokens(true).INK)
