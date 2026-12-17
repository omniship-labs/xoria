extends GutTest
## The sun casts shadows, except in a phone's browser, where building the
## shadow version of every material held the first frame back for seconds.

const WORLD := preload("res://game/world/world.tscn")


func _sun(shadows: bool) -> DirectionalLight3D:
	var world := WORLD.instantiate()
	world.sun_shadows = shadows
	add_child_autofree(world)
	return world.get_node("Sun") as DirectionalLight3D


func test_shadows_on_away_from_phone_browsers() -> void:
	var world := WORLD.instantiate()
	assert_true(world.sun_shadows, "this machine is no phone browser")
	world.free()
	assert_true(_sun(true).shadow_enabled)


func test_no_shadows_when_switched_off() -> void:
	assert_false(_sun(false).shadow_enabled)
