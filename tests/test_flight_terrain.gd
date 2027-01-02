extends GutTest
## The drone flies over or round the painted lands, not through them: the
## low part of a flight steps round a lone pillar, rises gently over ridges and
## walls, and comes back down to eye height after them (flights were first
## tuned on flat placeholders).

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")

var world: XoriaWorld
var rig: XoriaCameraRig


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	rig.routes = XoriaFlightRoutes.new() # these test the drone's own way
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


func flat_path(terrain: XoriaTerrainHeights) -> XoriaFlightPath:
	return XoriaFlightPath.build(rig.land_pose(3), rig.land_pose(5), PackedVector3Array(),
		terrain, rig.eye_height, rig.drone_clearance, rig.drone_radius, rig.terrain_climb,
		rig.flight_length(rig.land_pose(3), rig.land_pose(5)))


func test_no_lift_over_flat_ground() -> void:
	var flat := flat_path(null)
	var mapped := flat_path(XoriaTerrainHeights.new())
	assert_eq(mapped.points.size(), flat.points.size())
	for i in flat.points.size():
		assert_almost_eq(mapped.points[i], flat.points[i], Vector3.ONE * 0.0001)


## Checks the way past something tall: clear of it all along, no steps up or
## down, never looking past level, and on its way back down afterwards.
func check_clear_way(path: XoriaFlightPath, t: XoriaTerrainHeights, past_x: float) -> void:
	var top := 0.0
	for p in path.points:
		if absf(p.x - past_x) < 1.0:
			top = maxf(top, p.y)
	var start := rig.land_pose(3)
	assert_almost_eq(path.points[0], M.pose_position(start["target"], start["distance"],
		start["pitch"]), Vector3.ONE * 0.001, "starts on the play view")
	var lowest_clear := INF
	var low_after := false
	var last_y := path.points[0].y
	for i in 201:
		var xf := path.frame(i / 200.0)
		var p := xf.origin
		lowest_clear = minf(lowest_clear, p.y - t.highest_near(p.x, p.z, rig.drone_radius))
		assert_lt(absf(p.y - last_y), 0.6, "no jumps up or down, step %d" % i)
		last_y = p.y
		if p.x > past_x + 3.0 and p.x < past_x + 8.0 and p.y < top - 0.5:
			low_after = true
		assert_true(-xf.basis.z.y <= 0.0, "never looks past level")
	assert_gt(lowest_clear, rig.drone_clearance * 0.9, "clear of it all the way")
	if top > rig.eye_height + 1.5:
		assert_true(low_after, "coming back down once past it")


const M = preload("res://game/camera/camera_math.gd")


func test_flight_rises_over_a_wall_and_comes_back_down() -> void:
	var t := XoriaTerrainHeights.new()
	# A 4 m wall across the whole way from land 3 to land 5: no way round.
	t.add_faces(box_faces(Vector3(0, 2.0, 16), Vector3(0.5, 2.0, 20)), Transform3D.IDENTITY)
	var path := flat_path(t)
	var top := 0.0
	for p in path.points:
		top = maxf(top, p.y)
	assert_gt(top, 4.0 + rig.drone_clearance, "over the wall")
	check_clear_way(path, t, 0.5)


func test_flight_steps_round_a_lone_pillar() -> void:
	var t := XoriaTerrainHeights.new()
	# An 8 m pillar right on the way from land 3 to land 5, half way along.
	var mid := flat_path(null).position_at(flat_path(null).length * 0.5)
	t.add_faces(box_faces(Vector3(mid.x, 4.0, mid.z), Vector3(1.0, 4.0, 1.0)), Transform3D.IDENTITY)
	var path := flat_path(t)
	var top := 0.0
	for i in path.points.size():
		# The play views at either end may stand higher than the pillar.
		if path.along[i] > XoriaFlightPath.END_EASE and \
				path.along[i] < path.length - XoriaFlightPath.END_EASE:
			top = maxf(top, path.points[i].y)
	assert_lt(top, 8.5, "round it, not over it")
	check_clear_way(path, t, 1.0)


## Decision (2 Jan): over things, or through the gaps between them where there is
## room, so this asks for the nearest solid thing and not the highest.
func test_every_flight_between_lands_stays_clear_of_the_land() -> void:
	var under := 0
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
			var worst := INF
			var worst_mid := INF
			for i in path.points.size():
				var p := path.points[i]
				var gap := world.room.gap_round(p, rig.drone_radius)
				worst = minf(worst, gap)
				if world.room.at(p.x, p.z, p.y).y < XoriaDroneRoom.SKY:
					under += 1
				if path.along[i] > XoriaFlightPath.END_EASE and \
						path.along[i] < path.length - XoriaFlightPath.END_EASE:
					worst_mid = minf(worst_mid, gap)
			assert_gt(worst, 0.25, "flight %d to %d stays over the land" % [a, b])
			assert_gt(worst_mid, rig.drone_clearance, "and well clear of it on the way, %d to %d" % [a, b])
	assert_gt(under, 0, "some go under branches and decks")


## A way drawn along Blossom Hills' stream goes under its red bridge.
func test_a_drawn_flight_goes_under_a_bridge() -> void:
	var was := rig.routes
	rig.routes = XoriaFlightRoutes.new()
	rig.routes.set_route(6, 3, PackedVector2Array([Vector2(-13.94, 12.0), Vector2(-13.94, 10.0), Vector2(-13.94, 8.0)]))
	var path := rig.flight_path(rig.land_pose(6), rig.land_pose(3))
	var least := INF
	var under := false
	for p in path.points:
		least = minf(least, world.room.gap_round(p, 0.0))
		if Vector2(p.x, p.z).distance_to(Vector2(-13.94, 10.0)) < 0.3:
			under = world.room.at(p.x, p.z, p.y).y < XoriaDroneRoom.SKY
			gut.p("under %s at %s" % [world.room.at(p.x, p.z, p.y), p])
	assert_true(under, "under it, not over it")
	assert_gt(least, 0.0, "and touching nothing")
	rig.routes = was


func test_a_flight_over_the_land_still_arrives_on_the_play_view() -> void:
	rig.view_land(2, true)
	rig.view_land(1)
	assert_true(rig.is_flying())
	while rig.is_flying():
		rig.advance_flight(1.0 / 60.0)
	var expected: Dictionary = rig.land_pose(1)
	assert_almost_eq(rig.target, expected["target"], Vector3.ONE * 0.001)
	assert_almost_eq(rig.distance, expected["distance"], 0.001)
