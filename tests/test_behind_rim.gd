extends GutTest
## Down beside the cliffs the lands behind the rock are not drawn, and every
## land that can be seen is.

const WORLD := preload("res://game/world/world.tscn")
const G := preload("res://game/world/board_geometry.gd")

var world: XoriaWorld
var behind: XoriaBehindRim


func before_all() -> void:
	world = WORLD.instantiate()
	add_child(world)
	behind = world.get_node("BehindRim") as XoriaBehindRim
	behind.set_process(false)


func after_all() -> void:
	world.free()


func shown() -> Array[int]:
	var out: Array[int] = []
	for land in 9:
		if (world.lands.get_node("Land%d" % land) as Node3D).visible:
			out.append(land)
	return out


func test_every_land_shows_from_over_the_island_and_from_level_with_it() -> void:
	for eye: Vector3 in [Vector3(0, 20, 30), Vector3(0, 0.4, 0), Vector3(40, 0.2, 0)]:
		behind.look_from(eye)
		assert_eq(shown().size(), 9, "from %s" % eye)


func test_close_under_the_rim_the_lands_behind_the_rock_are_left_out() -> void:
	for angle in range(0, 360, 45):
		var a := deg_to_rad(angle)
		behind.look_from(Vector3(cos(a) * 31.0, -7.0, sin(a) * 31.0))
		assert_lte(shown().size(), 5, "most are hidden at %d" % angle)
		assert_has(shown(), 5, "the sea that falls over the rim always shows")
	behind.look_from(Vector3(0, 5, 0))
	assert_eq(shown().size(), 9, "all back")


## Checked against the map itself: from each spot, no point of a hidden land
## stands clear of the rim.
func test_never_hides_a_land_that_shows() -> void:
	var half := G.LAND_SIZE * 0.5
	for angle in range(0, 360, 30):
		for spot: Vector2 in [Vector2(31, -3), Vector2(36, -3), Vector2(42, -8), Vector2(42, -1.5)]:
			var a := deg_to_rad(angle)
			var eye := Vector3(cos(a) * spot.x, spot.y, sin(a) * spot.x)
			behind.look_from(eye)
			var on := shown()
			for land in 9:
				if land in on:
					continue
				var c := G.land_center(land)
				for i in 13:
					for k in 13:
						var x := c.x - half + i
						var z := c.z - half + k
						var top := Vector3(x, world.terrain.height_at(x, z), z)
						assert_true(_blocked(eye, top), "land %d from %s" % [land, eye])


func _blocked(eye: Vector3, top: Vector3) -> bool:
	for i in range(1, 80):
		var p := eye.lerp(top, i / 80.0)
		if p.y < 0.0 and not world.rim.open_air(p.x, p.z):
			return true
	return false
