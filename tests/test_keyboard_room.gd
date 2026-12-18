extends GutTest
## The on-screen keyboard (phones): screens end above it, and Have a code?
## keeps the friend's code boxes and Join in view by hiding this player's code.

const MAIN := preload("res://game/main.tscn")

var main: Node


func _main() -> Node:
	main = MAIN.instantiate()
	main.settings_path = "user://test_keyboard_room.cfg"
	add_child_autofree(main)
	return main


func after_each() -> void:
	if FileAccess.file_exists("user://test_keyboard_room.cfg"):
		DirAccess.remove_absolute("user://test_keyboard_room.cfg")


func test_keyboard_up_hides_the_qr_and_keeps_the_box() -> void:
	_main()
	var s: XoriaScreens = main.screens
	var cf: XoriaCantFindScreen = s.cant_find
	cf.show_code("03VX", "http://x/y")
	assert_true(cf.qr.visible)
	s.set_keyboard_height_px(600)
	assert_true(s.keyboard_inset > 0.0)
	assert_true(s.offset_bottom < 0.0, "the screens end above the keyboard")
	assert_false(cf.qr.visible)
	assert_true(cf.code_boxes.is_visible_in_tree() or cf.code_boxes.visible)
	assert_true(cf.their_code.visible and cf.play_button.visible)
	s.set_keyboard_height_px(0)
	assert_eq(s.keyboard_inset, 0.0)
	assert_true(cf.qr.visible, "the QR code comes back with the keyboard down")
