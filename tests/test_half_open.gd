extends GutTest
## An iPhone Duo half open: the native code says where the hinge is, and held
## like a book the world is centred on the page the controls are not on.

const F = preload("res://game/ui/layout_fit.gd")


func after_each() -> void:
	F.native_fold = {}


func test_the_native_code_tells_of_the_hinge() -> void:
	F.set_native_fold({"op": "fold", "x": 1366.5, "y": 0, "w": 120, "h": 2007, "half": true})
	var fold := F.device_fold()
	assert_eq(fold.rect, Rect2(1366.5, 0, 120, 2007))
	assert_true(fold.half_open)
	F.set_native_fold({"op": "fold", "x": 1366.5, "y": 0, "w": 120, "h": 2007, "half": false})
	fold = F.device_fold()
	assert_eq(F.fold_layout(Vector2(2853, 2007), fold.rect, fold.half_open).insets, Vector4.ZERO,
		"flat again, the whole screen")
	var book := F.fold_layout(Vector2(2853, 2007), Rect2(1366.5, 0, 120, 2007), true)
	assert_eq(book.world_sides, Vector2(1486.5, 0), "equal pages: controls left, world right")
	F.set_native_fold({"op": "fold"})
	assert_false(F.device_fold().half_open, "closed, there is no hinge")


func _rig() -> XoriaCameraRig:
	var rig: XoriaCameraRig = load("res://game/camera/camera_rig.tscn").instantiate()
	add_child_autofree(rig)
	rig.flights_enabled = false
	return rig


func test_the_land_sits_on_one_page_of_a_book() -> void:
	var rig := _rig()
	var screen := get_viewport().get_visible_rect().size
	rig.fold_sides_px = Vector2(screen.x * 0.52, 0.0)
	rig.view_land(4, true)
	rig._process(0.0)
	for corner in rig.land_corners(4):
		var at := rig.camera.unproject_position(corner)
		assert_between(at.x, screen.x * 0.52, screen.x, "right of the hinge")
		assert_between(at.y, 0.0, screen.y)
	rig.fold_sides_px = Vector2.ZERO
	rig._process(0.0)
	assert_eq(rig.camera.projection, Camera3D.PROJECTION_PERSPECTIVE, "flat again")


func test_a_laptop_shows_the_score_and_two_columns_of_menu() -> void:
	var hud := XoriaHud.new()
	add_child_autofree(hud)
	hud.set_score("Player 1 2 – 1 Player 2")
	assert_false(hud.score_box.visible, "only on a tabletop")
	hud.set_tabletop(true)
	assert_true(hud.score_box.visible)
	hud.set_score("")
	assert_false(hud.score_box.visible, "nothing to say")
	var menu := XoriaMenuScreen.new()
	add_child_autofree(menu)
	menu.set_tabletop(true)
	assert_eq(menu._grid.columns, 2)
	menu.set_tabletop(false)
	assert_eq(menu._grid.columns, 1)


func test_a_tap_beside_the_hinge_lands_where_it_points() -> void:
	var rig := _rig()
	rig.fold_sides_px = Vector2(get_viewport().get_visible_rect().size.x * 0.52, 0.0)
	rig.view_land(4, true)
	rig._process(0.0)
	var input := XoriaRayInput.new()
	input.camera = rig.camera
	add_child_autofree(input)
	for corner in rig.land_corners(4):
		var ray := input.ray_from_screen(rig.camera.unproject_position(corner))
		var way: Vector3 = (corner - (ray[0] as Vector3)).normalized()
		assert_gt(way.dot(ray[1]), 0.9999)
