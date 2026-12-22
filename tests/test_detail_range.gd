extends GutTest
## Small, far props stop being drawn; big ones and near ones keep their detail.

func _prop(parent: Node3D, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	mi.mesh = box
	parent.add_child(mi)
	return mi


func test_distance_grows_with_size() -> void:
	assert_gt(XoriaDetailRange.distance_for(2.0, 8.0), XoriaDetailRange.distance_for(0.5, 8.0))
	assert_almost_eq(XoriaDetailRange.distance_for(1.0, 8.0), XoriaDetailRange.FOCAL / 8.0, 0.001)


func test_small_props_get_a_dithered_range() -> void:
	var land := Node3D.new()
	add_child_autofree(land)
	var fern := _prop(land, 0.4)
	assert_eq(XoriaDetailRange.apply(land, 16.0), 1)
	assert_between(fern.visibility_range_end, 10.0, XoriaDetailRange.NEVER_BEYOND)
	assert_eq(fern.visibility_range_fade_mode, GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF)


func test_big_props_are_left_alone() -> void:
	var land := Node3D.new()
	add_child_autofree(land)
	var tree := _prop(land, 12.0)
	assert_eq(XoriaDetailRange.apply(land, 16.0), 0)
	assert_eq(tree.visibility_range_end, 0.0)


func test_phones_hide_sooner() -> void:
	assert_lt(XoriaDetailRange.distance_for(0.5, XoriaDetailRange.pixels(true)),
		XoriaDetailRange.distance_for(0.5, XoriaDetailRange.pixels(false)))


func test_the_play_view_never_loses_a_small_prop_on_the_land_in_play() -> void:
	# A prop of 0.8 m (a big fern) must still be drawn from the camera rig's default 60 m on a phone.
	var far_play_view := 60.0
	assert_gt(XoriaDetailRange.distance_for(0.8, XoriaDetailRange.MIN_PIXELS_PHONE), far_play_view)
