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


## Decision (23 Dec): phones get a fly pad. A finger that starts on it flies
## the way it points (forward at the top), the pill beside it rises and sinks,
## and it never slides the ground like a drag.
func test_the_fly_pad_flies_and_rises() -> void:
	var main: Node = await _exploring()
	var c: XoriaExploreControls = main.explore_controls
	var pad: XoriaDPad = main.screens.explore.dpad
	main.screens.explore.set_touch(true)
	await wait_frames(2)
	assert_true(pad.is_visible_in_tree())
	var r := pad.get_global_rect()
	var top := r.position + Vector2(XoriaDPad.PAD * 0.5, XoriaDPad.TOP + 8.0)
	var start: Vector3 = main.rig.free.position
	c.handle(touch(0, top))
	assert_gt(c.move_vector().z, 0.9, "the top of the pad flies forward")
	c.handle(drag(0, top, Vector2(0, XoriaDPad.PAD - 16.0)))
	assert_lt(c.move_vector().z, -0.9, "slid to the bottom: back")
	assert_eq(main.rig.free.position, start, "no ground slide from the pad")
	c.handle(touch(0, top + Vector2(0, XoriaDPad.PAD - 16.0), false))
	assert_eq(c.move_vector(), Vector3.ZERO, "letting go stops")
	var lift := r.position + Vector2(XoriaDPad.PAD + XoriaDPad.GAP + 20.0, XoriaDPad.TOP + 20.0)
	c.handle(touch(1, lift))
	assert_eq(c.move_vector().y, 1.0, "the top of the pill rises")
	c.handle(touch(1, lift, false))
	# The turn pill above the pad: right half turns right, left half left.
	var right := r.position + Vector2(XoriaDPad.PAD * 0.8, XoriaDPad.TURN_H * 0.5)
	c.handle(touch(2, right))
	assert_eq(c.pad_turn(), 1.0)
	assert_gt(c.take_look(0.1).x, 0.0, "holding it turns right")
	assert_eq(c.move_vector(), Vector3.ZERO, "turning does not fly")
	c.handle(touch(2, right, false))
	c.handle(touch(3, r.position + Vector2(XoriaDPad.PAD * 0.2, XoriaDPad.TURN_H * 0.5)))
	assert_eq(c.pad_turn(), -1.0)


func test_no_fly_pad_on_a_computer() -> void:
	var s := XoriaExploreScreen.new()
	add_child_autofree(s)
	s.set_touch(false)
	assert_false(s.dpad.visible)
	s.set_touch(true)
	assert_true(s.dpad.visible)
