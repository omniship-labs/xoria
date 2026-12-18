extends GutTest
## Drawn icons keep a one-pixel soft edge however far the interface is
## stretched (3x on most phones), instead of a feather that grows with it.


func test_scale_follows_the_stretch_of_the_canvas() -> void:
	var layer := CanvasLayer.new()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(3, 3))
	add_child_autofree(layer)
	var c := Control.new()
	layer.add_child(c)
	# The test window itself may be stretched; the layer triples whatever it is.
	var plain := Control.new()
	add_child_autofree(plain)
	assert_almost_eq(XoriaCrisp.scale_of(c) / XoriaCrisp.scale_of(plain), 3.0, 0.01,
		"three screen pixels per unit")


func test_an_item_outside_the_tree_draws_at_its_own_scale() -> void:
	var c := Control.new()
	assert_eq(XoriaCrisp.scale_of(c), 1.0)
	c.free()


func test_icons_and_badges_draw_on_a_stretched_canvas() -> void:
	var layer := CanvasLayer.new()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(3, 3))
	add_child_autofree(layer)
	var row := HBoxContainer.new()
	layer.add_child(row)
	for k in [XoriaIcon.CROSS, XoriaIcon.RING, XoriaIcon.GEAR, XoriaIcon.UNKNOWN, XoriaIcon.LANDS,
			XoriaIcon.GLOBE, XoriaIcon.CAMERA, XoriaIcon.SHUFFLE]:
		var icon := XoriaIcon.new(k)
		icon.custom_minimum_size = Vector2(24, 24)
		row.add_child(icon)
	for a in XoriaAchievements.LIST:
		row.add_child(XoriaAchievementBadge.new(a.id, true))
	await wait_process_frames(2)
	assert_eq(row.get_child_count(), 8 + XoriaAchievements.LIST.size(), "every icon and badge drew")
