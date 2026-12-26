extends GutTest
## A foldable's screens: the layout is picked for the part of a phone's screen
## that the clock, the camera and the home bar leave free, so every menu fits
## on a closed iPhone Duo, and the camera keeps the land clear of them too.

const F = preload("res://game/ui/layout_fit.gd")
const POINT := 1.0 / 3.0


func test_which_screens_are_a_phones() -> void:
	assert_true(F.is_phone_sized(Vector2(1398, 2034), POINT), "iPhone Duo closed")
	assert_true(F.is_phone_sized(Vector2(1080, 2342), 160.0 / 390.0), "a Pixel fold's outer screen")
	assert_false(F.is_phone_sized(Vector2(2853, 2007), POINT), "iPhone Duo open")
	assert_false(F.is_phone_sized(Vector2(2076, 2152), 160.0 / 390.0), "a Pixel fold open")
	assert_false(F.is_phone_sized(Vector2(1280, 720), 0.0), "a desktop window")


func test_a_closed_iphone_duo_leaves_room_for_every_menu() -> void:
	# 466 x 678 points, 84 of them under the clock on the right and 34 under
	# the home bar. Menus need 390 x 700 upright and 480 tall sideways.
	var room := _room(Vector2(1398, 2034), Vector4(0, 0, 252, 102))
	assert_true(room.portrait)
	assert_gte(room.size.x, 389.0)
	assert_gte(room.size.y, 699.0)
	# Turned: the 84 points are on the camera's side, the home bar's below.
	room = _room(Vector2(2034, 1398), Vector4(252, 0, 0, 102))
	assert_false(room.portrait)
	assert_gte(room.size.y, 479.0)


## The room the UI gets, worked out the way XoriaScreens does.
func _room(win: Vector2, safe: Vector4) -> Dictionary:
	var pane := F.free_pane(win, POINT, Vector4.ZERO, safe)
	var fit := F.pick(pane, POINT)
	var base := F.widen(fit.base, pane, win)
	return {"portrait": fit.portrait, "size": pane / F.ui_scale(win, base)}


func test_an_open_screen_gives_up_room_for_the_home_bar() -> void:
	var open := Vector2(2853, 2007)
	assert_eq(F.free_pane(open, POINT, Vector4.ZERO, Vector4(0, 0, 0, 102)), Vector2(2853, 1905))
	assert_eq(F.free_pane(Vector2(2784, 1800), 160.0 / 400.0, Vector4(0, 0, 1434, 0), Vector4.ZERO),
		Vector2(1350, 1800), "one of two screens")
	# A small tablet keeps its tablet layout when the clock takes it just under.
	var small := Vector2(1810, 2700)
	assert_eq(F.free_pane(small, POINT, Vector4.ZERO, Vector4(30, 72, 0, 0)), small)
	assert_eq(F.free_pane(open, 0.0, Vector4.ZERO, Vector4(0, 0, 0, 102)), open, "density not known")


func test_a_pane_that_is_the_whole_window_keeps_its_base() -> void:
	assert_eq(F.widen(Vector2i(390, 700), Vector2(1080, 2342), Vector2(1080, 2342)), Vector2i(390, 700))


func test_the_camera_keeps_the_land_clear_of_the_clock_and_the_home_bar() -> void:
	var rig: XoriaCameraRig = load("res://game/camera/camera_rig.tscn").instantiate()
	add_child_autofree(rig)
	var top := rig.top_share()
	var bottom := rig.bottom_share()
	rig.safe_top_px = 40.0
	rig.safe_bottom_px = 20.0
	assert_gt(rig.top_share(), top)
	assert_gt(rig.bottom_share(), bottom)
	# Game over measures its own room, notch and home bar included.
	rig.extra_top_px = 100.0
	var over := rig.top_share()
	rig.safe_top_px = 0.0
	assert_almost_eq(rig.top_share(), over, 0.0001)


func test_a_line_of_help_stays_off_the_buttons() -> void:
	var host := Control.new()
	host.size = Vector2(930, 700)
	add_child_autofree(host)
	var sp := XoriaSpeech.new()
	host.add_child(sp)
	sp.say("", "Player 1 played the middle field, so Player 2 plays in the middle land.")
	await wait_process_frames(3)
	assert_lte(sp._panel.get_global_rect().end.y, 700.0 - 24.0 - 48.0, "above them on a narrow wide screen")
	host.size.x = 1280
	await wait_process_frames(3)
	assert_gt(sp._panel.get_global_rect().end.y, 700.0 - 24.0 - 48.0, "between them where there is room")


func test_the_settings_run_on_under_the_home_bar() -> void:
	var host := Control.new()
	host.size = Vector2(1078, 720)
	add_child_autofree(host)
	var s := XoriaSettingsScreen.new()
	host.add_child(s)
	await wait_process_frames(3)
	var bar := s._scroll.get_v_scroll_bar()
	var past := bar.max_value - bar.page
	s.set_home_bar(38.0)
	await wait_process_frames(3)
	assert_eq(s._scroll.get_global_rect().end.y, 758.0, "to the screen's edge")
	assert_almost_eq(bar.max_value - bar.page, past, 0.5, "and the last card still scrolls clear of the bar")
	s.set_home_bar(0.0)
	await wait_process_frames(3)
	assert_eq(s._scroll.get_global_rect().end.y, 720.0)
	assert_almost_eq(bar.max_value - bar.page, past, 0.5)
