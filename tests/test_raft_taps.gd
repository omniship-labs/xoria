extends GutTest
## Pirate cove rafts (issue #51, feature 15): taps are matched to where each
## raft is right now. Every field of the real cove is tapped, near its middle
## and towards each corner, from the play view, at many moments of the swell,
## and always picks that field.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
## The pirate cove: middle right.
const COVE := 5
## How far out from the middle each tap lands, as a share of how far the
## field reaches (half its side, or the radius of a round raft), so every tap
## is on the raft's top whichever its shape.
const REACH := 0.7


func test_every_raft_is_picked_where_it_is_at_every_moment() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	rig.view_land(COVE, true)
	var layout := world.fields
	var riding := 0
	for field in 9:
		if layout.swell(R.move_of(COVE, field)) > 0.0:
			riding += 1
	assert_gt(riding, 0, "the cove has rafts riding the swell")
	var eye := rig.camera.global_transform.origin
	var board := world.board.global_transform
	var misses := 0
	var taps := 0
	for moment in 120:
		# Uneven steps, so the moments fall all over the swell's cycle.
		layout.swell_time = moment * 0.173
		for field in 9:
			var mv := R.move_of(COVE, field)
			var pose := layout.pose(mv)
			var out := layout.reach(mv) * REACH
			var d := out * 0.7071
			for offset in [Vector3.ZERO, Vector3(-d, 0, -d), Vector3(d, 0, -d),
					Vector3(-d, 0, d), Vector3(d, 0, d), Vector3(out, 0, 0), Vector3(0, 0, out)]:
				var on_top: Vector3 = board * (pose * offset)
				var picked := XoriaFieldPicker.pick(eye, (on_top - eye).normalized(), board, layout)
				taps += 1
				if picked != mv:
					misses += 1
	assert_eq(misses, 0, "%d of %d taps picked another field" % [misses, taps])


func test_a_tap_as_the_raft_moves_still_picks_it() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var layout := world.fields
	var board := world.board.global_transform
	for field in 9:
		var mv := R.move_of(COVE, field)
		if layout.swell(mv) <= 0.0:
			continue
		# The finger lands where the raft was drawn; the swell moves on by a
		# frame before the tap is read.
		for moment in 40:
			layout.swell_time = moment * 0.31
			var at: Vector3 = board * layout.center(mv)
			var eye := at + Vector3(0, 14, 9)
			layout.swell_time += 1.0 / 60.0
			assert_eq(XoriaFieldPicker.pick(eye, (at - eye).normalized(), board, layout), mv)
