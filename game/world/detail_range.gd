class_name XoriaDetailRange
extends RefCounted
## Distance-based detail for the painted lands: a prop too far away to cover a
## few pixels stops being drawn, so a flight or the title view, which show many
## lands at once, do not pay for every fern of the far ones. It uses the
## engine's own visibility range, dithered so nothing pops.
##
## Size is what counts: a 0.3 m fern goes first, the big trees and the ground
## never do. The land in play stays well inside every range from the play view.

## Pixels per radian of the play camera on a 800 px tall view at 50 degrees.
const FOCAL := 860.0
## Smallest size, in pixels on screen, a prop keeps being drawn at (phones hide sooner).
const MIN_PIXELS := 4.0
const MIN_PIXELS_PHONE := 10.0
## Props that would last past this many metres are left alone.
const NEVER_BEYOND := 300.0
## Width of the dithered fade, in metres.
const FADE_MARGIN := 4.0

## Props hidden by the last apply() call, and those it left alone.
static var last_ranged := 0
static var last_kept := 0


## The distance at which a prop of this size (metres, its longest side) drops to
## `pixels` on screen.
static func distance_for(size: float, pixels: float) -> float:
	return size * FOCAL / maxf(pixels, 0.1)


static func pixels(phone: bool = XoriaPhoneTier.is_phone()) -> float:
	return MIN_PIXELS_PHONE if phone else MIN_PIXELS


## Gives every small prop under the land a visibility range. spread is how far
## apart a batch's copies lie (a batch measures from the land's own origin, so
## it waits until its farthest copy is small enough too).
static func apply(land_root: Node3D, px: float = pixels()) -> int:
	last_ranged = 0
	last_kept = 0
	var scale := land_root.global_transform.basis.get_scale().x
	var found: Array[Node] = land_root.find_children("*", "GeometryInstance3D", true, false)
	for node: Node in found:
		var inst := node as GeometryInstance3D
		var mesh: Mesh = null
		var spread := 0.0
		if inst is MeshInstance3D:
			mesh = (inst as MeshInstance3D).mesh
		elif inst is MultiMeshInstance3D:
			var multi := (inst as MultiMeshInstance3D).multimesh
			mesh = multi.mesh if multi else null
			spread = inst.get_aabb().size.length() * scale
		if mesh == null or not inst.visible:
			continue
		var size := mesh.get_aabb().get_longest_axis_size() * scale
		var end := distance_for(size, px) + spread
		if end > NEVER_BEYOND:
			last_kept += 1
			continue
		inst.visibility_range_end = end
		inst.visibility_range_end_margin = FADE_MARGIN
		inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		last_ranged += 1
	return last_ranged
