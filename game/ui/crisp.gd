class_name XoriaCrisp
extends RefCounted
## Antialiased lines, arcs and circles with a soft edge one screen pixel wide.
##
## Godot feathers an antialiased line by about 1.25 of the drawing's own
## units. The interface is laid out on a small base (390 by 700 on a phone)
## and stretched to the screen, so on a 3x phone that feather became nearly
## four screen pixels, and every drawn icon and mark (the cross and ring, the
## round buttons' icons, the achievement badges, the mini map) looked blurred
## next to the text, which Godot already draws at full resolution. These
## helpers draw in screen pixels instead: the same shape, with a one-pixel
## edge on every screen.
##
## They set the item's draw transform for one call and reset it after, so use
## them only where the caller draws without a transform of its own.

## Screen pixels per unit of this item: about 3 on most phones, 2 on a retina
## Mac or a high-density browser, 1 on a plain desktop window.
static func scale_of(ci: CanvasItem) -> float:
	if ci == null or not ci.is_inside_tree():
		return 1.0
	var t := ci.get_viewport().get_final_transform() * ci.get_global_transform_with_canvas()
	var k := absf(t.get_scale().x)
	return k if k > 0.01 else 1.0


## Starts drawing in screen pixels; returns the scale to multiply by.
static func _begin(ci: CanvasItem) -> float:
	var k := scale_of(ci)
	if absf(k - 1.0) < 0.02:
		return 1.0
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / k)
	return k


static func _end(ci: CanvasItem, k: float) -> void:
	if k != 1.0:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var k := _begin(ci)
	ci.draw_line(a * k, b * k, col, width * k, true)
	_end(ci, k)


## A line with round ends.
static func cap_line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var k := _begin(ci)
	ci.draw_line(a * k, b * k, col, width * k, true)
	ci.draw_circle(a * k, width * k * 0.5, col, true, -1.0, true)
	ci.draw_circle(b * k, width * k * 0.5, col, true, -1.0, true)
	_end(ci, k)


static func arc(ci: CanvasItem, centre: Vector2, radius: float, from: float, to: float,
		points: int, col: Color, width: float) -> void:
	var k := _begin(ci)
	ci.draw_arc(centre * k, radius * k, from, to, points, col, width * k, true)
	_end(ci, k)


static func polyline(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float) -> void:
	var k := _begin(ci)
	var scaled := PackedVector2Array()
	scaled.resize(pts.size())
	for i in pts.size():
		scaled[i] = pts[i] * k
	ci.draw_polyline(scaled, col, width * k, true)
	_end(ci, k)


## A filled circle with a smooth edge.
static func circle(ci: CanvasItem, centre: Vector2, radius: float, col: Color) -> void:
	var k := _begin(ci)
	ci.draw_circle(centre * k, radius * k, col, true, -1.0, true)
	_end(ci, k)
