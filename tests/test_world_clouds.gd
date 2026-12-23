extends GutTest
## The world's clouds are painted into the sky. Nothing is drawn as a cloud in
## 3D under or round the island: the cloud sea (decision, 20 Dec) and then the
## ring of cloud banks (23 Dec), which no longer showed but still cost time.


func test_no_3d_clouds_round_the_island() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	for gone in ["CloudFloor", "SkyClouds"]:
		assert_null(world.get_node_or_null(gone), gone)
	assert_false(ResourceLoader.exists("res://game/world/sky_clouds.gdshader"))
	assert_not_null(world.atmosphere.sky_mat, "the sky still has its clouds")
