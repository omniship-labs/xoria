extends GutTest
## The drone glides under bridges, between trunks and through any other gap it
## fits (issue #676), and still never through anything solid.

const WORLD := preload("res://game/world/world.tscn")
const FRAME := 1.0 / 60.0


## A room with these boxes in it, each [middle, half its size].
func room_with(boxes: Array) -> XoriaDroneRoom:
	var room := XoriaDroneRoom.new()
	room.begin()
	for box: Array in boxes:
		var mesh := BoxMesh.new()
		mesh.size = box[1] * 2.0
		var faces := mesh.get_faces()
		for i in range(0, faces.size(), 3):
			room.add_triangle(faces[i] + box[0], faces[i + 1] + box[0], faces[i + 2] + box[0])
	room.finish()
	return room


func drone_in(room: XoriaDroneRoom, at: Vector3, speed := 1) -> XoriaFreeFlight:
	var f := XoriaFreeFlight.new()
	f.room = room
	f.terrain = XoriaTerrainHeights.new()
	f.position = at
	f.pitch = 0.0
	f.speed_index = speed
	f.edge = 22.0
	return f


## Flies on north for so long; what y was on the way, and that it never was in
## anything solid nor jumped.
func fly(f: XoriaFreeFlight, seconds: float, move := Vector3(0, 0, 1)) -> PackedVector3Array:
	var way := PackedVector3Array()
	var tight := 0
	var jumps := 0
	for k in int(seconds / FRAME):
		var before := f.position
		f.step(FRAME, move)
		way.append(f.position)
		var here := f.room.at(f.position.x, f.position.z, f.position.y)
		if f.position.y < here.x - 0.001 or f.position.y > here.y + 0.001:
			tight += 1
		if f.position.distance_to(before) > f.speed() * FRAME * 2.5 + 0.13:
			jumps += 1
	assert_eq(tight, 0, "never inside anything")
	assert_eq(jumps, 0, "never jumps")
	return way


func test_open_ground_is_one_stretch_up_to_the_sky() -> void:
	var room := room_with([])
	assert_eq(room.at(3.0, 3.0, 5.0).y, XoriaDroneRoom.SKY)
	assert_almost_eq(room.at(3.0, 3.0, 5.0).x, 0.1, 0.11)
	assert_eq(room.gap_cells.size(), 0)


func test_a_bridge_has_room_under_it_and_a_house_has_none() -> void:
	var bridge := [Vector3(0, 1.1, 0), Vector3(3, 0.1, 0.5)]
	var house := [Vector3(8, 1.5, 0), Vector3(1, 1.5, 1)]
	var room := room_with([bridge, house])
	var under := room.at(0, 0, 0.5)
	assert_between(under.y, 0.7, 1.0, "up to the deck")
	assert_gt(room.at(0, 0, 2.0).x, 1.2, "over it")
	assert_gt(room.at(8, 0, 0.5).x, 3.0, "only over the house, hollow as its walls are")


func test_the_drone_glides_under_a_bridge_and_stays_low() -> void:
	var room := room_with([[Vector3(0, 1.1, 0), Vector3(3, 0.1, 0.5)]])
	for speed in 4:
		var f := drone_in(room, Vector3(0, 0.5, 4), speed)
		var way := fly(f, 14.0 / f.speed())
		assert_lt(f.position.z, -1.0, "through")
		for p in way:
			assert_lt(p.y, 1.0)
	# Coming along higher up it goes over.
	var high := drone_in(room, Vector3(0, 1.8, 4))
	for p in fly(high, 3.0):
		if absf(p.z) < 0.5:
			assert_gt(p.y, 1.2)


func test_the_drone_slides_round_a_trunk_under_its_branches() -> void:
	var trunk := [Vector3(0.05, 1.5, 0), Vector3(0.15, 1.5, 0.15)]
	var crown := [Vector3(0, 4, 0), Vector3(2, 1, 2)]
	var f := drone_in(room_with([trunk, crown]), Vector3(0, 0.6, 4))
	var way := fly(f, 6.0)
	assert_lt(f.position.z, -1.5, "past it")
	for p in way:
		assert_lt(p.y, 1.0, "without climbing through the branches")


func test_rising_under_a_bridge_stops_below_it() -> void:
	var f := drone_in(room_with([[Vector3(0, 1.1, 0), Vector3(3, 0.1, 1.5)]]), Vector3(0, 0.5, 0))
	fly(f, 2.0, Vector3(0, 1, 0))
	assert_lt(f.position.y, 1.0)
	assert_true(f.under_cover())
	f.move_to(f.position + Vector3(0, 0, 0.5))
	assert_lt(f.position.y, 1.0, "nor does a drag lift it through")


func test_a_wall_is_still_climbed() -> void:
	var f := drone_in(room_with([[Vector3(0, 1, 0), Vector3(6, 1, 0.2)]]), Vector3(0, 0.5, 4))
	fly(f, 6.0)
	assert_lt(f.position.z, -1.0, "over it")


## The ground spots each of these looks out over, one side and the other.
func test_the_lands_bridges_can_be_flown_under() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	for spot: Vector2 in [Vector2(-14.0, 10.0), Vector2(-14.3, 14.0)]:
		var f := drone_in(world.room, Vector3(spot.x, 0.25, spot.y + 1.2), 0)
		var way := fly(f, 5.0)
		assert_lt(f.position.z, spot.y - 0.7, "under the bridge at %s" % spot)
		var highest := 0.0
		for p in way:
			if absf(p.z - spot.y) < 0.2:
				highest = maxf(highest, p.y)
		assert_lt(highest, 0.35, "not over it")


## Low over the stream and roughly toward a bridge, from a little to either side and
## at an angle too, it lines itself up and goes under; from higher up, over it.
func test_a_low_drone_lines_itself_up_with_a_bridge() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var under := 0
	var tries := 0
	for spot: Vector2 in [Vector2(-14.0, 10.0), Vector2(-14.3, 14.0)]:
		for aside: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
			for turned: float in [-0.3, 0.0, 0.3]:
				tries += 1
				if highest_past(world, spot, aside, turned, 0.3 if tries % 2 == 0 else 0.7) < 0.5:
					under += 1
		assert_gt(highest_past(world, spot, 0.0, 0.0, 1.2), 1.0, "higher up it goes over")
	assert_gt(under, tries * 4 / 5, "%d of %d went under" % [under, tries])


## Flies north past a bridge at `spot` from `aside` of it; how high it went there.
func highest_past(world: XoriaWorld, spot: Vector2, aside: float, turned: float, height: float) -> float:
	var f := drone_in(world.room, Vector3(spot.x + aside + turned * 1.6, height, spot.y + 1.6))
	f.yaw = turned
	var way := fly(f, 3.0)
	assert_lt(f.position.z, spot.y - 0.5, "past it")
	var highest := 0.0
	for p in way:
		if absf(p.z - spot.y) < 0.3:
			highest = maxf(highest, p.y)
	return highest


## Flying about at random all over, at every speed.
func test_nothing_solid_is_ever_flown_into() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for round_i in 30:
		var f := drone_in(world.room, Vector3.ZERO, round_i % 5)
		f.position = Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16))
		f.position.y = world.room.at(f.position.x, f.position.z, 0.3).x + 0.05
		f.yaw = rng.randf() * TAU
		for leg in 4:
			f.turn(Vector2(rng.randf_range(-1, 1), 0))
			fly(f, 1.5, Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.6, 0.2), 1))
