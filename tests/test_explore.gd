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


func test_dragging_the_mouse_looks_and_scroll_changes_speed() -> void:
	var main := _main()
	await wait_frames(2)
	var c: XoriaExploreControls = main.explore_controls
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	c.handle(press)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(100, -50)
	c.handle(move)
	var look := c.take_look(0.0)
	assert_gt(look.x, 0.0, "drag right turns right")
	assert_gt(look.y, 0.0, "drag up looks up")
	var before: float = main.rig.free.speed()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	c.handle(wheel)
	assert_gt(main.rig.free.speed(), before)


func test_thumbs_fly_and_look() -> void:
	var c := XoriaExploreControls.new()
	add_child_autofree(c)
	var w := c.get_viewport().get_visible_rect().size.x
	# Left thumb pushes up: fly forward.
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = Vector2(w * 0.2, 500)
	t.pressed = true
	c.handle(t)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = Vector2(w * 0.2, 500 - c.stick_px)
	d.relative = Vector2(0, -c.stick_px)
	c.handle(d)
	assert_almost_eq(c.move_vector().z, 1.0, 0.01)
	# Right thumb drags: look.
	var t2 := InputEventScreenTouch.new()
	t2.index = 1
	t2.position = Vector2(w * 0.8, 400)
	t2.pressed = true
	c.handle(t2)
	var d2 := InputEventScreenDrag.new()
	d2.index = 1
	d2.position = Vector2(w * 0.8 + 50, 400)
	d2.relative = Vector2(50, 0)
	c.handle(d2)
	assert_gt(c.take_look(0.0).x, 0.0)


func test_a_pinch_rises() -> void:
	var c := XoriaExploreControls.new()
	add_child_autofree(c)
	var w := c.get_viewport().get_visible_rect().size.x
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.position = Vector2(w * 0.7 + i * 40, 400)
		t.pressed = true
		c.handle(t)
	var d := InputEventScreenDrag.new()
	d.index = 1
	d.position = Vector2(w * 0.7 + 120, 400)
	d.relative = Vector2(80, 0)
	c.handle(d)
	assert_gt(c.move_vector().y, 0.0, "spreading rises")
	assert_eq(c.take_look(0.0), Vector2.ZERO, "a pinch does not turn")
