extends GutTest
## The launch glide (decisions, 19 Dec): the launch screen fades into the
## title view as it was, the camera glides down to a drone's shot low over
## the south edge, the logo fades in where it always sits and the buttons
## once the glide has nearly landed. Starting a game glides on from there into
## play, and leaving Explore glides back to it. Phones and wide screens alike,
## each with its own framing of the shot.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_title_glide.cfg"
const M = preload("res://game/camera/camera_math.gd")


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	get_viewport().disable_3d = false


func _main(layout: int) -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	main.opening_at_launch = false
	(main.get_node("CameraRig") as XoriaCameraRig).title_layout = layout
	add_child_autofree(main)
	return main


## Waits for the world's first frame and the launch screen's fade (a headless
## run draws nothing, so each wait for a frame gives up after 30 frames).
func _past_launch_screen(main: Node) -> void:
	await wait_frames(64)
	await wait_seconds(main.BOOT_COVER_FADE + 0.05)


## Waits until the launch glide has started (at most a few seconds).
func _until_gliding(rig: XoriaCameraRig) -> void:
	for i in 400:
		if rig.is_flying():
			return
		await wait_frames(1)


func _eye(rig: XoriaCameraRig, pose: Dictionary) -> Vector3:
	return M.pose_position(pose["target"], pose["distance"], pose["pitch"], pose.get("yaw", 0.0))


func test_a_yawed_pose_turns_the_view_and_no_yaw_faces_north() -> void:
	var north := M.pose_position(Vector3.ZERO, 10.0, -30.0)
	var p := deg_to_rad(-30.0)
	assert_almost_eq(north, -Vector3(0.0, sin(p), -cos(p)) * 10.0, Vector3.ONE * 0.001,
		"the same as before yaw existed")
	var west := M.pose_basis(0.0, 90.0) * Vector3.FORWARD
	assert_almost_eq(west, Vector3.LEFT, Vector3.ONE * 0.001, "positive yaw turns toward the west")


func test_the_phone_title_rests_on_the_drone_shot() -> void:
	var main := _main(1)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	var pose := rig.title_pose()
	assert_almost_eq(_eye(rig, pose), rig.title_phone_end_eye, Vector3.ONE * 0.01,
		"the camera sits where the shot was taken")
	assert_eq(pose["pitch"], rig.title_phone_end_pitch)
	assert_eq(pose["yaw"], rig.title_phone_end_yaw)
	assert_lt(rig.title_phone_end_eye.y, 8.0, "low, a drone's height")
	assert_gt(rig.title_phone_end_eye.z, 12.0, "over the south row of lands")
	assert_eq(rig.title_fov(), rig.vfov, "the play lens, so a game starts without a lens change")
	assert_true(rig.has_title_glide())


func test_a_wide_screen_glides_to_its_own_framing() -> void:
	var main := _main(0)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	assert_true(rig.has_title_glide(), "the web and desktop glide too")
	assert_true(main.is_launch_gliding())
	var pose := rig.title_pose()
	assert_almost_eq(_eye(rig, pose), rig.title_wide_end_eye, Vector3.ONE * 0.01)
	assert_eq(pose["yaw"], rig.title_wide_end_yaw)
	assert_gt(rig.title_wide_end_eye.y, rig.title_phone_end_eye.y,
		"a little higher than on a phone, so the ridge shows under the logo")
	assert_eq(rig.title_fov(), rig.vfov)
	await _until_gliding(rig)
	await wait_seconds(rig.title_glide_seconds + 0.3)
	assert_false(main.is_launch_gliding())
	assert_almost_eq(rig.camera.global_position, rig.world.board.global_transform * rig.title_wide_end_eye,
		Vector3.ONE * 0.05)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_both_shots_stand_clear_of_the_ground() -> void:
	var main := _main(1)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	for eye in [rig.title_phone_end_eye, rig.title_wide_end_eye]:
		var ground: float = rig.world.terrain.highest_near(eye.x, eye.z, rig.terrain_radius)
		# The glide keeps half the drone's clearance, so it lands without a jump.
		assert_gt(eye.y, ground + rig.terrain_clearance * 0.5, "above everything near %s" % eye)


func test_leaving_explore_glides_back_to_the_title() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	var rig: XoriaCameraRig = main.rig
	main.open_explore()
	await wait_seconds(rig.flight_seconds + 0.2)
	assert_true(rig.is_free(), "the drone has the camera")
	main.show_title()
	assert_true(rig.is_flying(), "no cut back to the title")
	assert_almost_eq(rig._flight_len, rig.title_return_seconds, 0.01)
	await wait_seconds(rig.title_return_seconds * 0.5)
	var ground: float = rig.world.terrain.highest_near(
		rig.camera.global_position.x, rig.camera.global_position.z, rig.terrain_radius)
	assert_gt(rig.camera.global_position.y, ground, "never through the ground on the way")
	await wait_seconds(rig.title_return_seconds * 0.5 + 0.3)
	assert_false(rig.is_flying())
	assert_eq(rig.view, XoriaCameraRig.View.TITLE)
	assert_almost_eq(rig.pitch, rig.title_phone_end_pitch, 0.01)
	assert_almost_eq(rig.yaw, rig.title_phone_end_yaw, 0.01)


func test_leaving_explore_with_reduced_motion_fades_back() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	main.open_explore()
	main.rig.start_free()
	main.rig.reduced_motion = true
	main.show_title()
	assert_true(main.rig.is_flying(), "a fade, not a cut")
	await wait_seconds(main.rig.fade_seconds * 2.0 + 0.2)
	assert_almost_eq(main.rig.pitch, main.rig.title_phone_end_pitch, 0.01)


func test_a_game_started_during_the_launch_stops_the_glide() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.start_game(0)
	assert_false(main.is_launch_gliding())
	await _past_launch_screen(main)
	await wait_seconds(main.LAUNCH_HOLD + main.rig.title_leave_seconds + 0.3)
	assert_ne(main.rig.view, XoriaCameraRig.View.TITLE, "the launch timer leaves the game alone")


func test_the_launch_holds_the_old_title_view_then_glides_down() -> void:
	var main := _main(1)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	assert_true(main.is_launch_gliding())
	assert_eq(rig.view, XoriaCameraRig.View.TITLE)
	assert_almost_eq(rig.pitch, rig.title_start_pose()["pitch"], 0.01, "starts on the title view as it was")
	assert_almost_eq(rig.camera.fov, XoriaCameraRig.TITLE_FOV, 0.01, "through the long lens")
	assert_eq(main.screens.title.logo_alpha(), 0.0, "no logo yet")
	assert_eq(main.screens.title.actions_alpha(), 0.0, "no buttons yet")
	await _until_gliding(rig)
	assert_true(rig.is_flying(), "gliding once the launch screen has gone")
	await wait_seconds(main.LAUNCH_LOGO_AT + main.LAUNCH_LOGO_FADE * 0.5)
	assert_gt(main.screens.title.logo_alpha(), 0.1, "the logo comes in as the glide slows")
	assert_lt(main.screens.title.actions_alpha(), 0.5, "the buttons after the logo")
	await wait_seconds(rig.title_glide_seconds - main.LAUNCH_LOGO_AT - main.LAUNCH_LOGO_FADE * 0.5 + 0.3)
	assert_false(rig.is_flying())
	assert_false(main.is_launch_gliding())
	assert_almost_eq(rig.pitch, rig.title_phone_end_pitch, 0.01, "landed on the drone shot")
	assert_almost_eq(rig.yaw, rig.title_phone_end_yaw, 0.01)
	assert_almost_eq(rig.camera.global_position, rig.world.board.global_transform * rig.title_phone_end_eye,
		Vector3.ONE * 0.05)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01, "the lens opened up on the way")
	assert_eq(main.screens.title.logo_alpha(), 1.0)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_the_buttons_are_in_before_the_glide_lands() -> void:
	var main := _main(1)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	assert_lte(main.LAUNCH_LOGO_AT, main.LAUNCH_ACTIONS_AT, "logo first")
	assert_lte(main.LAUNCH_ACTIONS_AT + main.LAUNCH_ACTIONS_FADE, rig.title_glide_seconds,
		"the title is all there when the camera settles")


func test_a_tap_lands_the_glide() -> void:
	var main := _main(1)
	await _past_launch_screen(main)
	await wait_seconds(main.LAUNCH_HOLD + 0.3)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	main._input(tap)
	assert_false(main.is_launch_gliding())
	assert_eq(main.screens.title.logo_alpha(), 1.0)
	assert_eq(main.screens.title.actions_alpha(), 1.0)
	await wait_seconds(main.rig.skip_seconds + 0.2)
	assert_false(main.rig.is_flying())
	assert_almost_eq(main.rig.pitch, main.rig.title_phone_end_pitch, 0.01)
	assert_almost_eq(main.rig.camera.fov, main.rig.vfov, 0.01)


func test_a_tap_before_the_glide_starts_goes_straight_to_the_shot() -> void:
	var main := _main(1)
	await wait_frames(2)
	var key := InputEventKey.new()
	key.pressed = true
	main._input(key)
	assert_false(main.is_launch_gliding())
	assert_almost_eq(main.rig.pitch, main.rig.title_phone_end_pitch, 0.01)
	await _past_launch_screen(main)
	await wait_seconds(main.LAUNCH_HOLD + 0.2)
	assert_false(main.rig.is_flying(), "no glide after it was landed")


func test_reduced_motion_goes_straight_to_the_title() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("reduced_motion", true)
	var main := _main(1)
	await wait_frames(2)
	assert_false(main.is_launch_gliding())
	assert_almost_eq(main.rig.pitch, main.rig.title_phone_end_pitch, 0.01)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_the_title_after_a_game_is_the_drone_shot_with_no_glide() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	main.start_game(0)
	main.show_title()
	assert_false(main.is_launch_gliding(), "the glide is for the launch only")
	assert_almost_eq(main.rig.pitch, main.rig.title_phone_end_pitch, 0.01)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_starting_a_game_glides_from_the_title_into_play() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	await wait_seconds(main.rig.skip_seconds + 0.1)
	var rig: XoriaCameraRig = main.rig
	main.start_game(0)
	assert_true(rig.is_flying(), "no cut: the title runs on into play")
	assert_almost_eq(rig._flight_len, rig.title_leave_seconds, 0.01)
	await wait_seconds(rig.title_leave_seconds + 0.2)
	assert_false(rig.is_flying())
	assert_ne(rig.view, XoriaCameraRig.View.TITLE)
	assert_almost_eq(rig.yaw, 0.0, 0.01, "facing north again in play")


func test_a_wide_title_also_glides_into_play_and_opens_the_lens() -> void:
	var main := _main(0)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	main.start_game(0)
	assert_true(rig.is_flying())
	await wait_seconds(rig.title_leave_seconds + 0.2)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01)


func test_a_restart_in_play_still_cuts_straight_there() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	main.start_game(0)
	await wait_seconds(main.rig.title_leave_seconds + 0.2)
	main.start_game(0)
	assert_false(main.rig.is_flying())


func test_leaving_a_game_glides_back_to_the_title() -> void:
	var main := _main(1)
	await wait_frames(2)
	main.finish_launch_glide()
	var rig: XoriaCameraRig = main.rig
	main.start_game(0)
	await wait_seconds(rig.title_leave_seconds + 0.2)
	assert_ne(rig.view, XoriaCameraRig.View.TITLE)
	main.show_title()
	assert_true(rig.is_flying(), "no cut back to the title")
	assert_almost_eq(rig._flight_len, rig.title_return_seconds, 0.01)
	await wait_seconds(rig.title_return_seconds + 0.3)
	assert_false(rig.is_flying())
	assert_almost_eq(rig.pitch, rig.title_phone_end_pitch, 0.01)
	assert_almost_eq(rig.yaw, rig.title_phone_end_yaw, 0.01)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_a_phone_held_sideways_gets_the_wide_framing() -> void:
	assert_true(XoriaCameraRig.phone_framing(390.0 / 844.0), "upright")
	assert_false(XoriaCameraRig.phone_framing(844.0 / 390.0), "sideways")
	assert_false(XoriaCameraRig.phone_framing(1280.0 / 720.0), "desktop")


func test_turning_the_phone_mid_glide_carries_on_to_the_new_framing() -> void:
	var main := _main(1)
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	await _until_gliding(rig)
	await wait_seconds(rig.title_glide_seconds * 0.4)
	rig.title_layout = 0
	rig._on_resize()
	assert_true(rig.is_flying(), "still gliding, not cut short")
	await wait_seconds(rig.title_glide_seconds * 0.6 + 0.3)
	assert_false(rig.is_flying())
	assert_almost_eq(rig.camera.global_position, rig.world.board.global_transform * rig.title_wide_end_eye,
		Vector3.ONE * 0.05, "landed on the sideways framing")
