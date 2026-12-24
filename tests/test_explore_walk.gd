extends GutTest
## Explore's Walk: going about the middle land as one of its people, on the
## land's own solid ground, on foot and swimming.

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
	add_child(main)
	await wait_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false


func after_all() -> void:
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func before_each() -> void:
	main.open_explore()
	main.screens.explore.walk_pressed.emit()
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


func test_they_stay_on_their_land() -> void:
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var w := _put(Vector3(0, 0.05, 0))
		w.wish = way
		w.running = true
		for i in 240:
			if i % 40 == 0:
				w.ask_jump()
			w.step(STEP)
		assert_eq(main.walk.ground.inside(w.position), w.position)
		assert_gt(w.position.y, -1.5, "never through the ground")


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


func test_with_no_room_behind_the_camera_looks_down_from_above() -> void:
	_put(Vector3(0, 0.05, 5.6))
	main.walk.yaw = 0.0
	main.walk.controls = null
	for i in 90:
		main.walk.advance(STEP)
	main.walk.controls = main.walk_controls
	var cam: Vector3 = main.rig.free.position
	assert_lt(cam.z, 6.0 + XoriaExploreWalk.OUT + 0.01, "it stays out of the next land's plants")
	assert_lt(main.rig.free.pitch, main.walk.pitch - 0.1)
