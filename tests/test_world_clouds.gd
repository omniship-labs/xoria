extends GutTest
## Only the cloud banks round the island are left: nothing flat and white
## sits under the island, and no blanket of cloud covers the world at launch.


func test_no_cloud_sheet_under_the_island() -> void:
	var scene := load("res://game/world/world.tscn") as PackedScene
	var world := scene.instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	assert_null(world.get_node_or_null("CloudFloor"))
	assert_not_null(world.clouds, "the cloud banks are still there")


func test_only_the_banks_are_left_in_the_cloud_code() -> void:
	# The cloud sea under the island and the blanket that parted at launch
	# are gone from the code (decision, 20 Dec), not just switched off.
	var shader := load("res://game/world/sky_clouds.gdshader") as Shader
	var names: Array[String] = []
	for u in shader.get_shader_uniform_list():
		names.append(u["name"])
	for gone in ["sea", "sea_level", "sea_depth", "part", "blanket_centre", "blanket_half"]:
		assert_false(names.has(gone), "no %s in the cloud shader" % gone)
	var clouds: XoriaSkyClouds = autofree(XoriaSkyClouds.new())
	assert_false(clouds.has_method("set_part"), "nothing parts the clouds")


func test_the_cloud_box_stays_under_the_board() -> void:
	# The banks lie below the board, so their box never reaches over a land.
	var clouds: XoriaSkyClouds = autofree(XoriaSkyClouds.new())
	var top := clouds.position.y + clouds.scale.y * 0.5
	assert_lte(top, 0.0, "the box ends at the board's height")
	assert_gte(clouds.scale.x * 0.5, 29.0 + 22.0, "wide enough for the banks' reach")
