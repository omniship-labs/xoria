extends GutTest
## Touch on the board (issue #62): one finger taps a field; a pinch or a
## three-finger tap never places a mark, whichever finger lifts last.

var input: XoriaRayInput
var cam: Camera3D
var selects := 0


func before_each() -> void:
	selects = 0
	cam = Camera3D.new()
	add_child_autofree(cam)
	input = XoriaRayInput.new()
	input.camera = cam
	add_child_autofree(input)
	input.selected.connect(func(_o: Vector3, _d: Vector3, _t: bool) -> void: selects += 1)


func _touch(index: int, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.pressed = down
	t.position = Vector2(100 + index * 40, 100)
	input._unhandled_input(t)


func _mouse(down: bool) -> void:
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	m.pressed = down
	m.position = Vector2(100, 100)
	m.device = InputEvent.DEVICE_ID_EMULATION
	input._unhandled_input(m)


func test_one_finger_taps() -> void:
	_touch(0, true)
	_mouse(true)
	_touch(0, false)
	_mouse(false)
	assert_eq(selects, 1)


func test_three_finger_tap_places_nothing() -> void:
	_touch(0, true)
	_mouse(true)
	_touch(1, true)
	_touch(2, true)
	_touch(1, false)
	_touch(2, false)
	_touch(0, false)
	_mouse(false)
	assert_eq(selects, 0, "the first finger lifts last, still no mark")


func test_a_tap_after_a_pinch_works() -> void:
	_touch(0, true)
	_touch(1, true)
	_touch(1, false)
	_touch(0, false)
	_touch(0, true)
	_mouse(true)
	_touch(0, false)
	_mouse(false)
	assert_eq(selects, 1)
