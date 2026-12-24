extends GutTest
## Explore mode (play mode 3, feature 16): Explore on the title opens free
## flight with only Back and the photo button, the controls fly the drone,
## and Back returns to the title.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_explore.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _main() -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	add_child_autofree(main)
	return main


static func key(k: int, down: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	return e


func test_explore_on_the_title_is_live() -> void:
	var main := _main()
	await wait_frames(2)
	var b: Button = main.screens.title._explore
	assert_false(b.disabled)


func test_explore_opens_free_flight_and_back_returns_to_the_title() -> void:
	var main := _main()
	await wait_frames(2)
	main.finish_opening()
	var rig: XoriaCameraRig = main.rig
	rig.flights_enabled = false
	main.screens.title.explore_pressed.emit()
	assert_eq(main.screens.current, main.screens.explore)
	assert_true(rig.is_free(), "the drone has the camera")
	assert_true(main.explore_controls.active)
	assert_lte(absf(rig.free.position.z), rig.free.edge, "starts inside its limits")
	assert_false(main.screens.hud.visible, "no game controls")
	main.screens.explore.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_false(rig.is_free())
	assert_false(main.explore_controls.active)


func test_explore_glides_down_before_handing_over() -> void:
	var main := _main()
	await wait_frames(2)
	main.finish_opening()
	var rig: XoriaCameraRig = main.rig
	main.open_explore()
	assert_false(rig.is_free(), "still gliding from the title")
	assert_true(rig.is_flying())
	for i in 200:
		rig.advance_flight(1.0 / 60.0)
	assert_true(rig.is_free(), "handed over on arrival")


func test_the_screen_shows_only_back_photo_and_hints() -> void:
	var s := XoriaExploreScreen.new()
	add_child_autofree(s)
	assert_not_null(s.back_button)
	assert_not_null(s.photo_button, "the photo button is there for photo mode")
	assert_eq(s.mouse_filter, Control.MOUSE_FILTER_IGNORE, "drags reach the drone")
	assert_gt(s.hint_pairs().size(), 2)


func test_the_hints_fade_after_the_drone_flies() -> void:
	var s := XoriaExploreScreen.new()
	add_child_autofree(s)
	s.on_shown()
	assert_true(s.hints.visible)
	s.drone_used()
	s._process(XoriaExploreScreen.HINT_SECONDS + 0.1)
	assert_false(s.hints.visible)


func test_keys_fly_rise_and_sink() -> void:
	var c := XoriaExploreControls.new()
	add_child_autofree(c)
	c.handle(key(KEY_W, true))
	c.handle(key(KEY_D, true))
	c.handle(key(KEY_SPACE, true))
	assert_eq(c.move_vector(), Vector3(1, 1, 1))
	c.handle(key(KEY_W, false))
	c.handle(key(KEY_S, true))
	c.handle(key(KEY_SPACE, false))
	c.handle(key(KEY_SHIFT, true))
	assert_eq(c.move_vector(), Vector3(1, -1, -1))
	c.active = false
	assert_eq(c.move_vector(), Vector3.ZERO, "letting go stops it")


func test_arrow_keys_fly_too() -> void:
	var c := XoriaExploreControls.new()
	add_child_autofree(c)
	c.handle(key(KEY_UP, true))
	c.handle(key(KEY_LEFT, true))
	assert_eq(c.move_vector(), Vector3(-1, 0, 1))


## Explore with the drone already flying, for the gesture tests.
func _exploring() -> Node:
	var main := _main()
	await wait_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false
	main.screens.title.explore_pressed.emit()
	return main


static func touch(i: int, at: Vector2, down: bool = true) -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = at
	t.pressed = down
	return t


static func drag(i: int, at: Vector2, by: Vector2) -> InputEventScreenDrag:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = at + by
	d.relative = by
	return d


## Decision (23 Dec): Explore moves like a maps app. One finger drags the
## ground with it: dragging down brings the land ahead closer, dragging right
## moves the view left, at the same height.
func test_a_drag_slides_the_ground() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var free: XoriaFreeFlight = main.rig.free
	var start := free.position
	c.handle(touch(0, Vector2(300, 300)))
	c.handle(drag(0, Vector2(300, 300), Vector2(0, 120)))
	assert_gt((free.position - start).dot(free.forward()), 0.5, "drag down: forward")
	assert_almost_eq(free.position.y, start.y, 0.6, "about the same height")
	var mid := free.position
	c.handle(drag(0, Vector2(300, 420), Vector2(120, 0)))
	assert_lt((free.position - mid).dot(free.right()), -0.5, "drag right: the view goes left")


## A quick slide let go keeps the ground going and slows to a stop; a slow
## one, or a finger held still before letting go, just stops.
func test_a_quick_drag_let_go_keeps_sliding_then_stops() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var free: XoriaFreeFlight = main.rig.free
	c.handle(touch(0, Vector2(300, 300)))
	var d := drag(0, Vector2(300, 300), Vector2(0, 40))
	d.velocity = Vector2(0, 1500)
	c.handle(d)
	c.handle(touch(0, Vector2(300, 340), false))
	assert_true(c.is_flinging(), "let go moving: it slides on")
	var start := free.position
	c.step_fling(0.1)
	var first := (free.position - start).dot(free.forward())
	assert_gt(first, 0.1, "the land ahead keeps coming closer")
	var mid := free.position
	c.step_fling(0.1)
	assert_lt((free.position - mid).dot(free.forward()), first, "and slows")
	for i in 40:
		c.step_fling(0.1)
	assert_false(c.is_flinging(), "it comes to a stop")
	# A new touch catches it.
	c.handle(touch(0, Vector2(300, 300)))
	d = drag(0, Vector2(300, 300), Vector2(0, 40))
	d.velocity = Vector2(0, 1500)
	c.handle(d)
	c.handle(touch(1, Vector2(500, 500)))
	c.handle(touch(1, Vector2(500, 500), false))
	c.handle(touch(0, Vector2(300, 340), false))
	assert_false(c.is_flinging(), "two fingers: no fling")
	c.handle(touch(0, Vector2(300, 300)))
	d = drag(0, Vector2(300, 300), Vector2(0, 4))
	d.velocity = Vector2(0, 60)
	c.handle(d)
	c.handle(touch(0, Vector2(300, 304), false))
	assert_false(c.is_flinging(), "a slow drag just stops")
	c.handle(touch(0, Vector2(300, 300)))
	assert_false(c.is_flinging())


func test_a_pinch_goes_closer_and_further() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var free: XoriaFreeFlight = main.rig.free
	var start := free.position
	var look := -free.basis().z
	c.handle(touch(0, Vector2(200, 400)))
	c.handle(touch(1, Vector2(400, 400)))
	c.handle(drag(1, Vector2(400, 400), Vector2(100, 0)))
	assert_gt((free.position - start).dot(look), 0.5, "spreading goes closer")
	var near := free.position
	c.handle(drag(1, Vector2(500, 400), Vector2(-180, 0)))
	assert_lt((free.position - near).dot(look), -0.5, "pinching goes further")


func test_a_twist_turns_and_two_fingers_up_tilt() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var free: XoriaFreeFlight = main.rig.free
	var yaw := free.yaw
	c.handle(touch(0, Vector2(300, 400)))
	c.handle(touch(1, Vector2(500, 400)))
	# The right finger circles clockwise round the left one.
	c.handle(drag(1, Vector2(500, 400), Vector2(0, 60)))
	assert_gt(free.yaw, yaw, "a clockwise twist turns the view left, the land right")
	var pitch := free.pitch
	c.handle(drag(0, Vector2(300, 400), Vector2(0, -40)))
	c.handle(drag(1, Vector2(500, 460), Vector2(0, -40)))
	assert_gt(free.pitch, pitch, "both fingers up: toward the horizon")


func test_mouse_drags_scrolls_and_right_drags() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var free: XoriaFreeFlight = main.rig.free
	var start := free.position
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	c.handle(press)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(0, 100)
	c.handle(move)
	assert_gt((free.position - start).dot(free.forward()), 0.5, "drag slides the ground")
	press.pressed = false
	c.handle(press)
	var at := free.position
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(640, 360)
	c.handle(wheel)
	assert_lt(free.position.y, at.y, "scroll goes closer")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	c.handle(right)
	var turn := InputEventMouseMotion.new()
	turn.relative = Vector2(100, -50)
	c.handle(turn)
	var look := c.take_look(0.0)
	assert_gt(look.x, 0.0, "right-drag right turns right")
	assert_gt(look.y, 0.0, "right-drag up looks up")


func test_a_double_tap_glides_toward_the_spot() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var rig: XoriaCameraRig = main.rig
	var start := rig.free.position
	var t := touch(0, Vector2(640, 360))
	t.double_tap = true
	c.handle(t)
	assert_true(rig.is_gliding())
	for i in 60:
		rig.advance_free(1.0 / 60.0)
	assert_false(rig.is_gliding(), "there in under a second")
	assert_lt(rig.free.position.y, start.y - 1.0, "closer to the ground")
	c.handle(touch(0, Vector2(640, 360), false))
	var again := touch(0, Vector2(640, 360))
	again.double_tap = true
	c.handle(again)
	c.handle(touch(1, Vector2(800, 360)))
	assert_false(rig.is_gliding(), "a second finger stops the glide")


## Where a point on the thumb sticks is on the screen: a stick's middle (or
## the look slider's), and off from it in pixels.
func _on_stick(main: Node, side: XoriaFlySticks.Stick, off := Vector2.ZERO) -> Vector2:
	var s: XoriaFlySticks = main.screens.explore.sticks
	return s.get_global_transform_with_canvas() * (s.centre_of(side) + off)


## Decision (24 Dec): phones get two thumb sticks laid out like a drone
## controller's. Left climbs, sinks and turns; right flies; a finger on them
## never slides the ground.
func test_the_thumb_sticks_fly_like_a_drone_controller() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	main.screens.explore.set_touch(true)
	await wait_frames(2)
	c.set_process(false)
	var start: Vector3 = main.rig.free.position
	const FULL := XoriaFlySticks.THROW
	var left := XoriaFlySticks.Stick.LEFT
	var right := XoriaFlySticks.Stick.RIGHT
	c.handle(touch(0, _on_stick(main, right)))
	assert_eq(c.move_vector(), Vector3.ZERO, "a thumb resting in the middle asks for nothing")
	c.handle(drag(0, _on_stick(main, right), Vector2(0, -FULL)))
	assert_almost_eq(c.move_vector().z, 1.0, 0.02, "right stick up: forward")
	c.handle(drag(0, _on_stick(main, right), Vector2(FULL, 0)))
	assert_almost_eq(c.move_vector().x, 1.0, 0.02, "right stick right: sideways")
	c.take_look(0.1)
	assert_eq(c.take_look(0.1), Vector2.ZERO, "the right stick never turns")
	c.handle(touch(1, _on_stick(main, left)))
	c.handle(drag(1, _on_stick(main, left), Vector2(0, -FULL)))
	assert_almost_eq(c.move_vector().y, 1.0, 0.02, "left stick up: climb")
	assert_almost_eq(c.move_vector().x, 1.0, 0.02, "both sticks work at once")
	c.handle(drag(1, _on_stick(main, left), Vector2(-FULL, 0)))
	assert_lt(c.take_look(0.1).x, -0.05, "left stick left: turns left")
	assert_eq(main.rig.free.position, start, "a stick never slides the ground")
	c.handle(touch(0, Vector2.ZERO, false))
	c.handle(touch(1, Vector2.ZERO, false))
	assert_eq(c.move_vector(), Vector3.ZERO, "let go, it holds still")
	assert_eq(c.take_look(0.1), Vector2.ZERO)


## Decision (24 Dec): the slider above the right stick looks up and down.
func test_the_look_slider_looks_up_and_down() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	main.screens.explore.set_touch(true)
	await wait_frames(2)
	c.set_process(false)
	var at := _on_stick(main, XoriaFlySticks.Stick.TILT)
	c.handle(touch(0, at))
	c.handle(drag(0, at, Vector2(0, -60)))
	assert_gt(c.take_look(0.1).y, 0.05, "up looks up")
	assert_eq(c.move_vector(), Vector3.ZERO, "looking does not fly")
	c.handle(drag(0, at, Vector2(0, 60)))
	assert_lt(c.take_look(0.1).y, -0.05, "down looks down")
	# Photo mode hides the sticks with the thumb still down.
	main.screens.explore.sticks.visible = false
	assert_eq(c.take_look(0.1), Vector2.ZERO, "hidden, nothing stays pushed")


func test_no_thumb_sticks_on_a_computer() -> void:
	var s := XoriaExploreScreen.new()
	add_child_autofree(s)
	s.set_touch(false)
	assert_false(s.sticks.visible)
	s.set_touch(true)
	assert_true(s.sticks.visible)
