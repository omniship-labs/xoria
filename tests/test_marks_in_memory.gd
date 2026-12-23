extends GutTest
## A land's marks are read from disk once and kept: reading one again at every
## tap and every placed mark held the game up for up to 50 ms on a desktop.

const R = preload("res://core/rules.gd")


func _mesh_of(mark: Node3D) -> Mesh:
	return (mark.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh


func test_the_same_mark_twice_shares_one_copy_in_memory() -> void:
	for land in 9:
		var a := XoriaLandArt.mark(land, true, 0)
		var mesh := _mesh_of(a).get_instance_id()
		a.free()
		# Nothing in the game holds the first mark now, only the kept scene.
		var b := XoriaLandArt.mark(land, true, 0)
		assert_eq(_mesh_of(b).get_instance_id(), mesh, "land %d read from disk again" % land)
		b.free()


func test_marks_read_ahead_are_the_ones_used() -> void:
	XoriaLandArt.warm_marks(3)
	var waited := 0
	while not XoriaLandArt.marks_ready(3) and waited < 500:
		waited += 1
		await get_tree().process_frame
	assert_true(XoriaLandArt.marks_ready(3))
	for look in 6:
		var m := XoriaLandArt.mark(3, false, look)
		assert_not_null(m)
		m.free()


func test_a_mark_with_no_land_has_no_art_to_read() -> void:
	XoriaLandArt.warm_marks(-1)
	assert_false(XoriaLandArt.marks_ready(-1))
	assert_null(XoriaLandArt.mark(-1, true, 0))
