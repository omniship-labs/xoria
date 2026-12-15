extends GutTest
## The play view frames a land's fields where they really are: when they stand
## at different heights (cliff falls' pillars), every field top stays on screen
## between the controls, instead of the tall ones sliding under the top bar.

const M = preload("res://game/camera/camera_math.gd")
const G = preload("res://game/world/board_geometry.gd")
const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")

var world: XoriaWorld
var rig: XoriaCameraRig


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)


func corners(tops: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in tops:
		for dx in [-2.0, 2.0]:
			for dz in [-2.0, 2.0]:
				out.append(p + Vector3(dx, 0.0, dz))
	return out


## Asserts every point is on screen, between the bands, for this pose.
func assert_framed(points: PackedVector3Array, pose: Dictionary, label: String) -> void:
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
	var top := 1.0 - 2.0 * rig.top_share()
	var bottom := -(1.0 - 2.0 * rig.bottom_share())
	for p in points:
		var s := M.screen_point(p, eye, pose["pitch"], rig.vfov, rig.aspect())
		assert_true(absf(s.x) <= 1.0, "%s: %s within the width" % [label, str(p)])
		assert_true(s.y <= top + 0.001, "%s: %s below the top bar" % [label, str(p)])
		assert_true(s.y >= bottom - 0.001, "%s: %s above the controls" % [label, str(p)])


func test_fit_points_keeps_raised_points_between_the_bands() -> void:
	var tops := PackedVector3Array()
	for field in 9:
		var c := G.field_center(field)
		tops.append(c + Vector3(0, 8.0 - field * 0.7, 0))
	var pts := corners(tops)
	var pose := M.fit_points(pts, 50.0, 16.0 / 9.0, 1.06, 0.15, 0.24, -60.0)
	var eye := M.pose_position(pose["target"], pose["distance"], -60.0)
	var lo := INF
	var hi := -INF
	for p in pts:
		var s := M.screen_point(p, eye, -60.0, 50.0, 16.0 / 9.0)
		assert_true(absf(s.x) <= 1.0)
		lo = minf(lo, s.y)
		hi = maxf(hi, s.y)
	assert_almost_eq(hi, -0.09 + 0.61 / 1.06, 0.01, "reaching up to the top band, less the margin")
	assert_almost_eq((hi + lo) * 0.5, (0.52 - 0.7) * 0.5, 0.01, "centred between the bands")


func test_flat_lands_keep_their_view() -> void:
	for land in [0, 1, 3, 4]:
		var pose := rig.land_pose(land)
		var flat := rig._fit_pose(G.land_center(land), G.LAND_SIZE, 1.06)
		assert_almost_eq(pose["target"], flat["target"], Vector3.ONE * 0.001, "land %d" % land)
		assert_almost_eq(pose["distance"], flat["distance"], 0.001, "land %d" % land)


func test_every_field_top_is_in_view_on_every_land() -> void:
	for land in 9:
		assert_framed(corners(rig.field_tops(land)), rig.land_pose(land), "land %d" % land)


func test_cliff_falls_fields_are_read_at_their_tops() -> void:
	var highest := 0.0
	for p in rig.field_tops(2):
		highest = maxf(highest, p.y)
	assert_gt(highest, rig.RAISED_FIELDS, "cliff falls' pillars stand above the ground")
