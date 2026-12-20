extends GutTest
## The flat cloud sheet under the island is off: nothing flat and white sits
## under the island any more.


func test_no_cloud_sheet_under_the_island() -> void:
	var scene := load("res://game/world/world.tscn") as PackedScene
	var world := scene.instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	assert_null(world.get_node_or_null("CloudFloor"))
	assert_not_null(world.clouds, "the cloud banks are still there")
