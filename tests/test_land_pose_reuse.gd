extends GutTest
## A land's play view is worked out once and kept: on a phone held upright the
## search for it took about 45 ms on a desktop, twice at every turn.

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")

var world: XoriaWorld
var rig: XoriaCameraRig


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)


func test_the_kept_view_is_the_one_worked_out_afresh() -> void:
	for land in 9:
		var first := rig.land_pose(land)
		var kept := rig.land_pose(land)
		rig._land_poses.clear()
		assert_eq(kept, first)
		assert_eq(rig.land_pose(land), first)


func test_changing_a_pose_never_changes_the_kept_one() -> void:
	var pose := rig.land_pose(2)
	var distance: float = pose["distance"]
	pose["distance"] = 1.0
	assert_eq(rig.land_pose(2)["distance"], distance)


func test_a_new_slant_or_new_bands_give_a_new_view() -> void:
	var before := rig.land_pose(1)
	rig.play_pitch = -60.0
	var steeper := rig.land_pose(1)
	assert_ne(steeper["pitch"], before["pitch"])
	rig.extra_bottom_px += 120.0
	assert_ne(rig.land_pose(1)["distance"], steeper["distance"])


func test_the_view_does_not_ride_the_swell() -> void:
	world.fields.swell_time = 0.0
	var pose := rig.land_pose(5)
	world.fields.swell_time = 1.7
	assert_eq(rig.land_pose(5), pose)
