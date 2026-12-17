extends GutTest
## The flat cloud sheet under the island hides the mountains' feet while the
## cloud sea is off.


func test_the_sheet_lies_under_the_island_over_the_mountains_feet() -> void:
	assert_lt(XoriaCloudFloor.HEIGHT, -20.0, "under the island's point")
	assert_gt(XoriaCloudFloor.HEIGHT, XoriaWorld.MOUNTAIN_FOOT, "over the mountains' feet")


func test_the_world_has_the_sheet_and_it_takes_the_cloud_colour() -> void:
	var scene := load("res://game/world/world.tscn") as PackedScene
	var world := scene.instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	assert_not_null(world.cloud_floor)
	world.set_night(true)
	var night_col: Color = world.cloud_floor.mat.albedo_color
	world.set_night(false)
	assert_ne(world.cloud_floor.mat.albedo_color, night_col, "follows the look")
