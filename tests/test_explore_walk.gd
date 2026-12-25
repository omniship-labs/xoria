extends GutTest
## Explore's Walk: going about the island as one of its people, on the lands' own
## solid ground, on foot, climbing and swimming. Most of it on the middle land.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_explore_walk.cfg"
const STEP := 1.0 / 60.0
const Act := XoriaVillagerFigure.Act

var main: Node


func before_all() -> void:
	main = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	main.achievements_path = "user://test_explore_walk_achievements.json"
	add_child(main)
	await wait_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false


func after_all() -> void:
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_explore_walk_achievements.json"))


func before_each() -> void:
	main.open_explore()
	main.rig.free.position = Vector3(0, 3, 4)
	main.rig.free.yaw = 0.0
	main.rig.free.pitch = -0.6
	main.screens.explore.walk_pressed.emit()
	main.walk.ground.need(Vector3.ZERO)
	# The tests step the walker themselves, inside a physics frame.
	main.walk.set_process(false)
	main.walk.walker.set_physics_process(false)
	await get_tree().physics_frame


func after_each() -> void:
	Engine.time_scale = 1.0
	main.walk.set_process(true)
	main.show_title()


func _put(at: Vector3) -> XoriaWalker:
	var w: XoriaWalker = main.walk.walker
	w.place(at, 0.0)
	w.running = false
	w.let_go_jump()
	return w


func _steps(w: XoriaWalker, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		w.step(STEP)


static func key(k: int, down: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	return e


func test_walk_takes_over_from_the_drone_and_gives_it_back() -> void:
	assert_true(main.walk.active)
	assert_true(main.walk_controls.active)
	assert_false(main.explore_controls.active, "the drone's controls let go")
	assert_gte(main.villagers.borrowed, 0, "the player is one of the people")
	main.screens.explore.walk_pressed.emit()
	assert_false(main.walk.active)
	assert_true(main.explore_controls.active)
	assert_true(main.rig.is_free(), "flying again")
	assert_eq(main.villagers.borrowed, -1, "they have their own life back")


func test_back_ends_the_walk() -> void:
	main.screens.explore.back_pressed.emit()
	assert_false(main.walk.active)
	assert_eq(main.screens.current, main.screens.title)
	assert_eq(main.villagers.borrowed, -1)
	assert_false(main.screens.explore.walking, "Explore opens flying the next time")


func test_they_stand_walk_and_run() -> void:
	var w := _put(Vector3(-1.0, 0.3, 0.5))
	_steps(w, 0.5)
	assert_true(w.is_on_floor())
	assert_almost_eq(w.position.y, 0.0, 0.06)
	w.wish = Vector2(1, 0)
	_steps(w, 0.6)
	assert_almost_eq(w.pace(), XoriaWalker.WALK, 0.1)
	assert_eq(w.act(), Act.WALK)
	w = _put(Vector3(-1.0, 0.05, 0.5))
	w.wish = Vector2(1, 0)
	w.running = true
	_steps(w, 0.6)
	assert_almost_eq(w.pace(), XoriaWalker.RUN, 0.2)
	assert_eq(w.act(), Act.RUN)


func test_a_held_jump_goes_higher_than_a_tap() -> void:
	var tops := []
	for hold: bool in [true, false]:
		var w := _put(Vector3(0, 0.05, 0))
		_steps(w, 0.3)
		w.ask_jump()
		var top := 0.0
		for i in 60:
			if i == 3 and not hold:
				w.let_go_jump()
			w.step(STEP)
			top = maxf(top, w.position.y)
		tops.append(top)
		assert_true(w.is_on_floor(), "down again within a second")
	assert_almost_eq(tops[0], XoriaWalker.JUMP, 0.1)
	assert_lt(tops[1], tops[0] - 0.2)


func test_one_jump_at_a_time() -> void:
	var w := _put(Vector3(0, 0.05, 0))
	_steps(w, 0.3)
	w.ask_jump()
	_steps(w, 0.4)
	var rising := w.velocity.y
	w.ask_jump()
	w.step(STEP)
	assert_lt(w.velocity.y, rising, "no second jump in the air")


func test_a_running_jump_clears_a_canal() -> void:
	var w := _put(Vector3(0, 0.05, 0))
	_steps(w, 0.2)
	w.wish = Vector2(1, 0)
	w.running = true
	var swam := false
	for i in 90:
		if w.position.x > 1.0 and w.is_on_floor() and i < 60:
			w.ask_jump()
		w.step(STEP)
		swam = swam or w.swimming
	assert_false(swam)
	assert_gt(w.position.x, 2.5)


func test_walking_into_a_canal_they_swim() -> void:
	var w := _put(Vector3(0.45, 0.05, 1.2))
	var g: XoriaWalkGround = main.walk.ground
	w.wish = Vector2(0, 1)
	var steps := 0
	while not w.swimming and steps < 120:
		w.step(STEP)
		steps += 1
	assert_true(w.swimming, "in the water")
	w.wish = Vector2.ZERO
	_steps(w, 1.0)
	assert_true(w.swimming, "afloat, not on the bottom")
	var surface := g.water_at(Vector2(w.position.x, w.position.z))
	assert_almost_eq(w.position.y, surface - XoriaWalker.FLOAT * w.tall, 0.05)
	assert_eq(w.act(), Act.TREAD)
	var from := w.position.x
	w.wish = Vector2(-1, 0)
	_steps(w, 1.0)
	assert_eq(w.act(), Act.SWIM)
	assert_lt(w.position.x, from - 0.9, "along the canal")


## Nobody gets stuck: from all over the water there is a way out by swimming
## one way and holding it.
func test_there_is_a_way_out_of_the_water_everywhere() -> void:
	var g: XoriaWalkGround = main.walk.ground
	var stuck := []
	var tried := 0
	for x in range(-22, 23):
		for z in range(-22, 23):
			var p := Vector2(x, z) * XoriaWalkMap.CELL
			if (x + z) % 5 != 0 or main.villagers.walk.water_at(p) == 0 \
					or g.water_at(p) == XoriaWalkGround.NO_WATER:
				continue
			tried += 1
			var out := false
			for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var w := _put(Vector3(p.x, g.water_at(p) - 0.5, p.y))
				w.wish = way
				for i in 200:
					w.step(STEP)
					if w.is_on_floor() and not w.swimming:
						out = true
						break
				if out:
					break
			if not out:
				stuck.append(p)
	assert_gt(tried, 30)
	assert_eq(stuck, [])


## Lands join up: over the border and on, to the island's rim and no further.
func test_they_walk_across_the_lands_to_the_rim() -> void:
	var rim: XoriaRimShape = main.world.rim
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var w := _put(way_start(way))
		w.running = true
		var been := {}
		for i in 1500:
			# Round what stands in the way, as a player would.
			w.wish = way.rotated(0.9 * sin(i / 40.0))
			if i % 50 == 0:
				w.ask_jump()
			w.step(STEP)
			been[XoriaWalkMap.land_at(Vector2(w.position.x, w.position.z))] = true
			assert_gt(w.position.y, XoriaWalker.LOST - 0.5, "never through the ground")
		assert_gt(been.size(), 1, "out of the land they began in, going %s" % way)
		assert_lte(Vector2(w.position.x, w.position.z).length(), rim.edge_at(w.position.x, w.position.z))


static func way_start(way: Vector2) -> Vector3:
	return Vector3(way.x * 4.5, 0.4, way.y * 4.5)


func test_there_is_ground_under_every_land() -> void:
	var walk: XoriaWalkMap = main.villagers.walk
	for land in 9:
		var tried := 0
		var sunk := []
		for cell in range(land * 7, XoriaWalkMap.SIZE * XoriaWalkMap.SIZE, 151):
			var p := XoriaWalkMap.middle(cell)
			if XoriaWalkMap.land_at(p) != land or walk.stretch_at(p) == 0:
				continue
			tried += 1
			var w := _put(Vector3(p.x, walk.height_at(p) + 0.2, p.y))
			_steps(w, 0.5)
			if absf(w.position.y - walk.height_at(p)) > 0.35:
				sunk.append(p)
		assert_gt(tried, 2, "land %d" % land)
		assert_lte(float(sunk.size()), 1.0 + tried * 0.1, "land %d: %s" % [land, sunk])
		await get_tree().physics_frame


func test_the_rest_of_the_ground_is_made_a_little_at_a_time() -> void:
	var g := XoriaWalkGround.new()
	main.world.board.add_child(g)
	g.prepare(main.world, main.villagers.walk)
	assert_false(g.is_ready(8))
	var rounds := 0
	while g.build_some(Vector3.ZERO, 2.0):
		rounds += 1
	assert_gt(rounds, 5)
	for land in 9:
		assert_true(g.is_ready(land))
	g.free()


## Every kind of tree, up to its top, and off with a jump.
func test_they_climb_trees() -> void:
	var g: XoriaWalkGround = main.walk.ground
	for land in 9:
		g.need(XoriaWalkGround.G.land_center(land))
	await get_tree().physics_frame
	assert_gt(g.trees.size(), 40)
	var climbed := 0
	for tree: Dictionary in g.trees:
		var foot: Vector3 = tree.line[0]
		var top: Vector3 = tree.line[-1]
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var from: Vector2 = way * -(0.45 + tree.thick[0])
			var w := _put(foot + Vector3(from.x, 0.3, from.y))
			w.wish = way
			for i in 420:
				w.step(STEP)
				if w.in_treetop() or (i > 60 and not w.climbing):
					break
			if w.in_treetop() and absf(w.position.y - top.y) < 0.05:
				climbed += 1
				break
	assert_gt(climbed, int(g.trees.size() * 0.9), "%d of %d" % [climbed, g.trees.size()])
	var w := _put(g.trees[0].line[0] + Vector3(0, 0.3, 0.5))
	w.wish = Vector2(0, -1)
	_steps(w, 1.2)
	assert_true(w.climbing)
	assert_eq(w.act(), Act.CLIMB)
	w.wish = Vector2.ZERO
	var held := w.position.y
	_steps(w, 0.5)
	assert_almost_eq(w.position.y, held, 0.01, "they hold on")
	w.ask_jump()
	_steps(w, 0.1)
	assert_false(w.climbing, "a jump lets go")


func test_they_climb_ladders_up_and_down() -> void:
	var g: XoriaWalkGround = main.walk.ground
	assert_gt(g.ladders.size(), 1)
	for line in g.ladders:
		var up := Vector2(line[1].x - line[0].x, line[1].z - line[0].z).normalized()
		var w := _put(line[0] + Vector3.UP * 0.05)
		w.wish = up
		var top := 0.0
		for i in 300:
			w.step(STEP)
			if not w.climbing and i > 30:
				break
		assert_almost_eq(w.position.y, line[1].y, 0.25, "at the top")
		w = _put(line[1] + Vector3.UP * 0.05)
		w.wish = -up
		w.step(STEP)
		assert_true(w.climbing, "and back down it")


func test_they_climb_the_jungle_mountain_and_the_snowy_peaks() -> void:
	var g: XoriaWalkGround = main.walk.ground
	for hill: Array in [[7, "mountain", 4.5], [1, "crags__peaks", 6.0]]:
		g.need(XoriaWalkGround.G.land_center(hill[0]))
		await get_tree().physics_frame
		var rock := main.world.lands.get_node("Land%d" % hill[0]).find_child(hill[1], true, false) as MeshInstance3D
		var box := rock.global_transform * rock.get_aabb()
		var c := box.get_center()
		var highest := 0.0
		for q in 40:
			var from := Vector2(c.x, c.z) + Vector2.from_angle(q * 2.4) * box.size.x * (0.1 + q * 0.0125)
			var walk: XoriaWalkMap = main.villagers.walk
			if walk.stretch_at(from) == 0:
				continue
			var w := _put(Vector3(from.x, walk.height_at(from) + 0.1, from.y))
			for i in 700:
				w.wish = (Vector2(c.x, c.z) - Vector2(w.position.x, w.position.z)).limit_length(1.0)
				w.step(STEP)
				highest = maxf(highest, w.position.y)
			if highest > hill[2]:
				break
		assert_gt(highest, hill[2], hill[1])


func test_bumping_into_a_wall_is_not_climbing_it() -> void:
	var g: XoriaWalkGround = main.walk.ground
	var foot: Vector3 = g.trees[0].line[0]
	var w := _put(foot + Vector3(0, 0.05, 0.5))
	_steps(w, 0.3)
	w.wish = Vector2(0, -1)
	_steps(w, 0.15)
	assert_false(w.climbing)


## A solid block in the empty sky, with its faces to the outside, as the lands'
## own are.
func _block(from: Vector3, to: Vector3) -> StaticBody3D:
	var box := BoxMesh.new()
	box.size = to - from
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(box.get_faces())
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = XoriaWalkGround.LAYER
	body.add_child(holder)
	main.walk.ground.add_child(body)
	body.position = (from + to) / 2.0
	return body


## How far back the camera gets from a spot high over the island, past a block
## that lies between those two distances behind it.
func _room_past(near: float, far: float) -> float:
	var at := Vector3(0, 30, 0)
	var block := _block(at + Vector3(-1, -1, near), at + Vector3(1, 1, far))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var room: float = main.walk._room_behind(at, Vector3.BACK, 3.0)
	block.free()
	return room


func test_the_camera_stays_out_of_what_is_solid() -> void:
	# What is thin is looked past.
	assert_almost_eq(await _room_past(1.0, 1.1), 3.0, 0.01, "a post")
	# The camera would end up inside this: it stops in front.
	assert_lt(await _room_past(1.0, 6.0), 1.0, "a hill")
	assert_lt(await _room_past(2.8, 6.0), 2.8, "just inside a hill")
	# A wall close at their back is not stepped through.
	assert_lt(await _room_past(0.25, 6.0), 0.25, "a wall at their back")
	# Past a post there is a wall again.
	var post := _block(Vector3(-1, 29, 1.0), Vector3(1, 31, 1.1))
	assert_lt(await _room_past(2.0, 6.0), 1.0, "a hill behind a post")
	post.free()


func test_the_walking_camera_draws_from_close_by() -> void:
	# Also high up a mountain, or near walls are cut open and show their insides.
	main.rig.follow_walk(Vector3(0, 9, 0), 0.0, 0.0)
	var corner := (main.rig.camera as Camera3D).near * 1.7
	assert_lt(corner, XoriaExploreWalk.LENS, "the picture's corners stay within the camera's own size")


func test_the_camera_stands_behind_them() -> void:
	var w := _put(Vector3(0, 0.05, 0))
	_steps(w, 0.3)
	main.walk.yaw = 0.0
	main.walk.controls = null
	for i in 60:
		main.walk.advance(STEP)
	main.walk.controls = main.walk_controls
	var cam: Vector3 = main.rig.free.position
	assert_gt(cam.z, w.position.z + 1.5, "they face north, it is south of them")
	assert_gt(cam.y, w.position.y + 0.5)


func test_photo_mode_leaves_them_in_the_picture_and_comes_back() -> void:
	main.open_photo_mode()
	assert_true(main.walk.active, "still there, to be in the picture")
	assert_true(main.walk.paused)
	assert_false(main.rig.walking, "the drone frames the shot")
	assert_true(main.explore_controls.active)
	main.close_photo_mode()
	assert_false(main.walk.paused)
	assert_true(main.rig.walking)
	assert_true(main.walk_controls.active)
	assert_false(main.explore_controls.active)


func test_keys_walk_run_and_jump() -> void:
	var c := XoriaWalkControls.new()
	add_child_autofree(c)
	c.active = true
	watch_signals(c)
	c.handle(key(KEY_W, true))
	assert_eq(c.move_vector(), Vector2(0, 1))
	assert_false(c.wants_to_run())
	c.handle(key(KEY_SHIFT, true))
	assert_true(c.wants_to_run())
	c.handle(key(KEY_SPACE, true))
	assert_signal_emitted(c, "jump_pressed")
	c.active = false
	assert_eq(c.move_vector(), Vector2.ZERO, "letting go stops them")


func test_a_thumb_walks_while_another_jumps_and_a_third_looks() -> void:
	var c := XoriaWalkControls.new()
	var pad := XoriaWalkPad.new()
	add_child_autofree(c)
	add_child_autofree(pad)
	pad.size = Vector2(600, XoriaWalkPad.STICK)
	c.pad = pad
	c.active = true
	watch_signals(c)
	var stick := pad.centre_of(XoriaWalkPad.Part.STICK_PART)
	c.handle(_touch(0, stick, true))
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = stick + Vector2(0, -90)
	c.handle(d)
	assert_almost_eq(c.move_vector().y, 1.0, 0.01)
	assert_true(c.wants_to_run(), "pushed all the way")
	c.handle(_touch(1, pad.centre_of(XoriaWalkPad.Part.JUMP_PART), true))
	assert_signal_emitted(c, "jump_pressed")
	var look := InputEventScreenDrag.new()
	look.index = 2
	look.position = Vector2(300, -200)
	look.relative = Vector2(40, 0)
	c.handle(look)
	assert_gt(c.take_look(STEP).x, 0.0)
	c.handle(_touch(0, stick, false))
	assert_eq(c.move_vector(), Vector2.ZERO)


static func _touch(i: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = at
	t.pressed = down
	return t


## The others make way, and wave once as the player comes up to them.
func test_people_make_room_and_wave() -> void:
	var v: XoriaVillagers = main.villagers
	var other := (v.borrowed + 1) % v.figures.size()
	var there := v.standing_at(other)
	assert_gt(v.room_push(there + Vector3(0.1, 0, 0), 0.34).x, 0.1)
	assert_eq(v.room_push(there + Vector3(0, 5, 0), 0.34), Vector2.ZERO)
	v.brains[other].busy([Act.STAND], 9.0)
	v.borrowed_at(there + Vector3(0.6, 0, 0), 0.0)
	v._waved.clear()
	v._greet()
	assert_eq(v.brains[other].act(), Act.WAVE)
	v.brains[other].busy([Act.STAND], 9.0)
	v._greet()
	assert_eq(v.brains[other].act(), Act.STAND, "once is enough")


func test_someone_between_the_camera_and_the_player_fades() -> void:
	var v: XoriaVillagers = main.villagers
	var other := (v.borrowed + 1) % v.figures.size()
	var there := v.standing_at(other) + Vector3.UP * 0.6
	for i in 30:
		v.fade_between(there + Vector3(1.2, 0.3, 0), there - Vector3(1.2, 0, 0), STEP)
	assert_almost_eq(v.figures[other].seen, XoriaVillagers.FADED, 0.01)
	for i in 30:
		v.fade_between(there + Vector3(1.2, 0.3, 3), there + Vector3(-1.2, 0, 3), STEP)
	assert_eq(v.figures[other].seen, 1.0, "back as soon as they are out of the way")


func test_leaves_between_the_camera_and_them_are_seen_through() -> void:
	_put(Vector3(0, 0.05, 0))
	main.walk.controls = null
	for i in 30:
		main.walk.advance(STEP)
	main.walk.controls = main.walk_controls
	assert_gt(main.walk.seen_through_to, 1.0)
	main.stop_walking()
	assert_eq(main.walk.seen_through_to, 0.0, "the drone sees leaves as they are")
	main.start_walking()
	main.walk.set_process(false)
