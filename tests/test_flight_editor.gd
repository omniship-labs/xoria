extends GutTest
## Drawn flight routes: the flight editor saves them and the drone flies them.

const EDITOR := preload("res://tools/flights/flight_editor.tscn")
const SAVE := "user://test_flight_routes.tres"
const G := preload("res://game/world/board_geometry.gd")

var editor: Node


func before_each() -> void:
	editor = EDITOR.instantiate()
	editor.save_path = SAVE
	add_child_autofree(editor)
	editor.rig.routes = XoriaFlightRoutes.new()
	editor.restart()


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func land_spot(land: int) -> Vector2:
	var c := G.land_center(land)
	return editor.to_screen(Vector2(c.x, c.z))


func track_of(a: int, b: int) -> PackedVector2Array:
	var rig: XoriaCameraRig = editor.rig
	return rig.flight_path(rig.land_pose(a), rig.land_pose(b))._track_points


func nearest(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for q in line:
		best = minf(best, q.distance_to(p))
	return best


func test_picking_two_lands_shows_the_way() -> void:
	editor.press(land_spot(3))
	editor.press(land_spot(5))
	assert_eq([editor.from, editor.to], [3, 5])
	assert_gt(editor.dots.size(), 0, "dots to take hold of")
	assert_true(editor.rig.routes.routes.is_empty(), "nothing saved until changed")


func test_a_dragged_route_is_saved_and_flown() -> void:
	editor.pick(3, 5)
	var spot := Vector2(0.0, -8.0)
	var i := 0
	editor.press(editor.to_screen(editor.dots[i]))
	editor.drag_to(editor.to_screen(spot))
	editor.release()
	assert_lt(nearest(track_of(3, 5), spot), 0.3, "the drone passes the dragged dot")
	assert_lt(nearest(track_of(5, 3), spot), 0.3, "and on the way back")
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_almost_eq(saved.route(3, 5)[i], spot, Vector2.ONE * 0.2)


func test_a_longer_route_takes_longer() -> void:
	var rig: XoriaCameraRig = editor.rig
	var before := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	rig.routes.set_route(3, 5, PackedVector2Array([Vector2(0.0, -14.0)]))
	assert_gt(rig.flight_length(rig.land_pose(3), rig.land_pose(5)), before + 1.0)


func test_undo_and_automatic_bring_back_the_drones_own_way() -> void:
	editor.pick(3, 5)
	var own := track_of(3, 5)
	editor.press(editor.to_screen(editor.dots[0]))
	editor.drag_to(editor.to_screen(Vector2(0.0, -8.0)))
	editor.release()
	editor.undo()
	assert_eq(track_of(3, 5), own)
	editor.press(editor.to_screen(editor.dots[0]))
	editor.drag_to(editor.to_screen(Vector2(0.0, -8.0)))
	editor.release()
	editor.automatic()
	assert_eq(track_of(3, 5), own)
