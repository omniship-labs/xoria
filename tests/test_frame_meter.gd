extends GutTest
## The frame meter used to measure phones against the budgets (issues #62, #71).

const M = preload("res://game/ui/frame_meter.gd")


func test_summary() -> void:
	assert_eq(M.summary(30, 0.5, 0.0214), "60 fps · slowest 21.4 ms")
	assert_eq(M.summary(0, 0.0, 0.0), "0 fps · slowest 0.0 ms")


func test_three_fingers_toggle_it() -> void:
	var m: XoriaFrameMeter = autofree(M.new())
	assert_false(m.visible)
	for i in 3:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		m._input(t)
	assert_true(m.visible, "three fingers down")
	for i in 3:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = false
		m._input(t)
	assert_true(m.visible, "lifting them leaves it on")


func test_two_fingers_do_not() -> void:
	var m: XoriaFrameMeter = autofree(M.new())
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		m._input(t)
	assert_false(m.visible, "a pinch is not a toggle")


func test_f3_toggles_it() -> void:
	var m: XoriaFrameMeter = autofree(M.new())
	var k := InputEventKey.new()
	k.keycode = KEY_F3
	k.pressed = true
	m._input(k)
	assert_true(m.visible)
	m._input(k)
	assert_false(m.visible)
