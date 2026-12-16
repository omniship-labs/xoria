extends GutTest
## Drift during the other side's turn (issue #49): a drag drifts round the
## land in play, held inside it and never higher than the view it left, and
## the next turn's view eases back from there with no jump.

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")
const G = preload("res://game/world/board_geometry.gd")

var world: XoriaWorld
var rig: XoriaCameraRig


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)


func test_a_drag_drifts_from_where_the_camera_was() -> void:
	rig.view_land(4, true)
	var before := rig.camera.global_transform.origin
	rig.drift_pixels(Vector2(-60, 0))
	assert_true(rig.drifting)
	var after := rig.camera.global_transform.origin
	assert_gt(after.x, before.x, "dragging left moves the view right")
	assert_almost_eq(after.y, before.y, 0.5, "a drift, not a jump")
	assert_eq(rig.land, 4, "still on the land in play")


func test_drift_stays_over_the_land_in_play() -> void:
	rig.view_land(0, true)
	for i in 200:
		rig.drift_pixels(Vector2(80, 80))
	var c := G.land_center(0)
	var p := rig.free.position
	assert_lte(absf(p.x - c.x), G.LAND_SIZE * 0.5 + 0.001)
	assert_lte(absf(p.z - c.z), G.LAND_SIZE * 0.5 + 0.001)
	for i in 100:
		rig.drift_zoom(-1.0)
	assert_lte(rig.free.position.y, rig.free.ceiling + 0.001, "never higher than the play view")
	for i in 100:
		rig.drift_zoom(1.0)
	assert_gte(rig.free.position.y, XoriaFreeFlight.FLOOR - 0.001, "never lands")


func test_the_next_view_eases_back_without_a_jump() -> void:
	rig.view_land(4, true)
	for i in 10:
		rig.drift_pixels(Vector2(40, 20))
	var drifted := rig.camera.global_transform
	rig.view_land(5)
	assert_false(rig.drifting)
	assert_true(rig.is_flying())
	rig.advance_flight(1.0 / 60.0)
	assert_lt(rig.camera.global_transform.origin.distance_to(drifted.origin), 0.5,
		"starts from where it drifted to")
	var t := 0.0
	while rig.is_flying() and t < 3.0:
		rig.advance_flight(1.0 / 60.0)
		t += 1.0 / 60.0
	assert_false(rig.is_flying())
	assert_lt(t, rig.drift_return_seconds + 0.1, "a short ease, not a full flight")
	var pose := rig.land_pose(5)
	assert_almost_eq(rig.target, pose["target"], Vector3.ONE * 0.001, "on the next turn's view")


func test_drift_over_the_whole_board_when_any_land_may_be_played() -> void:
	rig.view_world(true)
	rig.drift_pixels(Vector2(30, 0))
	assert_true(rig.drifting)
	assert_eq(rig.free.edge, G.HALF_BOARD)


func test_play_view_drifts_only_on_the_other_side_s_turn() -> void:
	var main: Node = load("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = "user://test_drift.cfg"
	add_child_autofree(main)
	await wait_process_frames(2)
	main.rig.flights_enabled = false
	main.session.set_computer(0)
	main.start_game(0)
	main.play_view.picks_blocked = false
	main.ray_input.dragged.emit(Vector2(30, 0))
	assert_false(main.rig.drifting, "your turn: a drag pans as before")
	main.play_view.picks_blocked = true
	main.ray_input.dragged.emit(Vector2(30, 0))
	assert_true(main.rig.drifting, "their turn: a drag drifts")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_drift.cfg"))
