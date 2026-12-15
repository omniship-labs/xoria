class_name XoriaFieldPicker
extends RefCounted
## Picking a field is maths, not physics (Technical design, World and
## rendering): a ray meets each field's own top (XoriaFieldLayout), nearest
## first, so a raised, tilted or round field is picked where it is drawn. The
## ray is in world space; the board's transform takes it into board space, so
## the same picker works when a headset scales and moves the board.

const G = preload("res://game/world/board_geometry.gd")


## The point where a world-space ray meets the ground (y = 0 in board space),
## in board space, or null when it misses (parallel, or pointing away).
static func ground_point(origin: Vector3, direction: Vector3, board: Transform3D) -> Variant:
	var inv := board.affine_inverse()
	var o := inv * origin
	var d := inv.basis * direction
	if absf(d.y) < 0.000001:
		return null
	var t := -o.y / d.y
	if t < 0.0:
		return null
	return o + d * t


## The move under a world-space ray, or -1 when the ray misses the board.
## Without a layout, every field is on the 4 m grid at height 0.
static func pick(origin: Vector3, direction: Vector3, board: Transform3D,
		layout: XoriaFieldLayout = null) -> int:
	if layout == null:
		var p: Variant = ground_point(origin, direction, board)
		if p == null:
			return -1
		return G.move_at_point(p)
	var inv := board.affine_inverse()
	return layout.pick_ray(inv * origin, (inv.basis * direction).normalized())
