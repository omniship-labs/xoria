extends GutTest
## The title view (key art framing): the board under the title through a long
## lens, the cloud giants and a snowy range behind it, and the clouds round
## the island. Leaving the title puts the play lens back.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_title_view.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _main() -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.settings_path = PATH
	add_child_autofree(main)
	return main


func test_the_title_frames_the_world_like_the_key_art() -> void:
	var main := _main()
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	assert_eq(rig.view, XoriaCameraRig.View.TITLE)
	assert_almost_eq(rig.camera.fov, XoriaCameraRig.TITLE_FOV, 0.01)
	assert_almost_eq(rig.pitch, XoriaCameraRig.TITLE_PITCH, 0.01)


func test_leaving_the_title_puts_the_play_lens_back() -> void:
	var main := _main()
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	rig.view_world(true)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01)
	rig.view_title()
	rig.view_land(4, true)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01)


func test_a_narrow_screen_backs_off_to_keep_the_board_in() -> void:
	var main := _main()
	await wait_frames(2)
	var wide: float = main.rig.title_pose().distance
	assert_almost_eq(wide, XoriaCameraRig.TITLE_DISTANCE * maxf(1.0, (16.0 / 9.0) / main.rig.aspect()), 0.01)
	assert_gte(wide, XoriaCameraRig.TITLE_DISTANCE)


func test_the_world_has_clouds_giants_and_mountains() -> void:
	var main := _main()
	await wait_frames(2)
	var world: XoriaWorld = main.world
	assert_not_null(world.sky_giants)
	assert_eq(world.sky_giants.mat.get_shader_parameter("form"), 1.0, "the giants in their own shapes")
	var range_node := world.get_node("Mountains")
	assert_gt(range_node.get_child_count(), 20)
	for m in range_node.get_children():
		# Far out behind the board and round its sides, never on the island.
		var p := (m as Node3D).position
		assert_gt(Vector2(p.x, p.z).length(), 50.0)
		assert_lt(p.z, 40.0, "none straight in front of the title view")
		assert_lt((m as Node3D).position.y, -20.0, "feet under the cloud sea")


func test_the_clouds_follow_the_look() -> void:
	var main := _main()
	await wait_frames(2)
	var world: XoriaWorld = main.world
	world.set_night(false)
	var day: Color = world.sky_giants.mat.get_shader_parameter("white")
	world.set_night(true)
	var night: Color = world.sky_giants.mat.get_shader_parameter("white")
	assert_lt(night.v, day.v, "darker clouds at night")


func test_reduced_motion_holds_the_clouds_still() -> void:
	var main := _main()
	await wait_frames(2)
	main.world.set_reduced_motion(true)
	assert_true(main.world.sky_giants.still)
