extends GutTest
## The drone flies over the painted lands, not through them: the level part of
## a flight rises over pillars, ridges and tall trees and comes back down to
## eye height after them (flights were first tuned on flat placeholders).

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


## A box standing on the board, as triangles for the height map.
static func box_faces(center: Vector3, half: Vector3) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var mesh := BoxMesh.new()
	mesh.size = half * 2.0
	for p in mesh.get_faces():
		faces.append(p + center)
	return faces


func test_height_map_keeps_the_highest_point_over_each_spot() -> void:
	var t := XoriaTerrainHeights.new()
	assert_eq(t.height_at(3.0, 3.0), 0.0, "flat until something is added")
	t.add_faces(box_faces(Vector3(3, 2.5, 3), Vector3(1, 2.5, 1)), Transform3D.IDENTITY)
	assert_almost_eq(t.height_at(3.0, 3.0), 5.0, 0.001)
	assert_eq(t.height_at(-3.0, -3.0), 0.0, "only where it stands")
	assert_almost_eq(t.highest_near(5.0, 3.0, 1.5), 5.0, 0.001, "seen from beside it")
	assert_eq(t.height_at(100.0, 0.0), 0.0, "off the grid is flat")


func test_no_lift_over_flat_ground() -> void:
	var lift := XoriaCameraRig.terrain_lift(rig.land_pose(3), rig.land_pose(5), rig.eye_height,
		rig.flight_route(rig.land_pose(3), rig.land_pose(5)), XoriaTerrainHeights.new())
	for v in lift:
		assert_eq(v, 0.0)


func test_flight_rises_over_a_pillar_and_comes_back_down() -> void:
	var t := XoriaTerrainHeights.new()
	# A 4 m pillar on the way from land 3 to land 5.
	t.add_faces(box_faces(Vector3(-4, 2.0, 0), Vector3(1.5, 2.0, 1.5)), Transform3D.IDENTITY)
	var from := rig.land_pose(3)
	var to := rig.land_pose(5)
	var route := rig.flight_route(from, to)
	var lift := XoriaCameraRig.terrain_lift(from, to, rig.eye_height, route, t)
	assert_eq(lift[0], 0.0, "starts on the play view")
	assert_eq(lift[lift.size() - 1], 0.0, "ends on the play view")
	var lowest_clear := INF
	var low_after := false
	var last_y := 0.0
	for i in 201:
		var tt := i / 200.0
		var f := XoriaCameraRig.flight_frame(from, to, rig.eye_height, tt, route, lift)
		var p: Vector3 = f["position"]
		lowest_clear = minf(lowest_clear, p.y - t.highest_near(p.x, p.z, rig.terrain_radius))
		if i > 0:
			assert_lt(absf(p.y - last_y), 0.6, "no jumps up or down, frame %d" % i)
		last_y = p.y
		if tt > 0.65 and tt < 0.78 and p.y < rig.eye_height + 1.0:
			low_after = true
		assert_true(f["pitch"] <= 0.0, "never looks past level")
	assert_gt(lowest_clear, rig.terrain_clearance * 0.75, "clear of the pillar all the way")
	assert_true(low_after, "back down near eye height once past it")


func test_every_flight_between_lands_stays_clear_of_the_land() -> void:
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var from := rig.land_pose(a)
			var to := rig.land_pose(b)
			var route := rig.flight_route(from, to)
			var lift := XoriaCameraRig.terrain_lift(from, to, rig.eye_height, route, world.terrain,
				rig.terrain_clearance, rig.terrain_radius, rig.terrain_climb)
			var worst := INF
			for i in 101:
				var p: Vector3 = XoriaCameraRig.flight_frame(from, to, rig.eye_height, i / 100.0,
					route, lift)["position"]
				worst = minf(worst, p.y - world.terrain.highest_near(p.x, p.z, rig.terrain_radius))
			assert_gt(worst, 0.6, "flight %d to %d stays over the land" % [a, b])


func test_a_flight_over_the_land_still_arrives_on_the_play_view() -> void:
	rig.view_land(2, true)
	rig.view_land(1)
	assert_true(rig.is_flying())
	while rig.is_flying():
		rig.advance_flight(1.0 / 60.0)
	var expected: Dictionary = rig.land_pose(1)
	assert_almost_eq(rig.target, expected["target"], Vector3.ONE * 0.001)
	assert_almost_eq(rig.distance, expected["distance"], 0.001)
