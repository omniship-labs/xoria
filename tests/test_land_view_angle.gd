extends GutTest
## Each land has its own play view slant (land_tilt). The land in play sits
## in the middle of the space between the top bar and the controls, and on a
## tall phone screen the view looks further down until the land fills a good
## share of that space, instead of showing the land in play as a thin strip
## under the top bar behind the land in front of it.

const M = preload("res://game/camera/camera_math.gd")
const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")

var world: XoriaWorld


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)


## A rig looking through a screen of this size.
func rig_on(size: Vector2i) -> XoriaCameraRig:
	var screen := SubViewport.new()
	screen.size = size
	add_child_autofree(screen)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	screen.add_child(rig)
	rig.set_process(false)
	return rig


## The land's field corners on screen: (lowest y, highest y, widest |x|).
func on_screen(rig: XoriaCameraRig, l: int, pose: Dictionary) -> Vector3:
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
	var lo := INF
	var hi := -INF
	var wide := 0.0
	for p in rig.land_corners(l):
		var s := M.screen_point(p, eye, pose["pitch"], rig.vfov, rig.aspect())
		lo = minf(lo, s.y)
		hi = maxf(hi, s.y)
		wide = maxf(wide, absf(s.x))
	return Vector3(lo, hi, wide)


func test_the_land_sits_in_the_middle_between_the_controls() -> void:
	for size in [Vector2i(1280, 720), Vector2i(390, 844)]:
		var rig := rig_on(size)
		var middle := ((1.0 - 2.0 * rig.top_share()) - (1.0 - 2.0 * rig.bottom_share())) * 0.5
		for l in 9:
			var s := on_screen(rig, l, rig.land_pose(l))
			assert_almost_eq((s.x + s.y) * 0.5, middle, 0.02, "land %d at %s" % [l, str(size)])
			assert_lt(s.z, 1.0, "land %d fits the width at %s" % [l, str(size)])


func test_a_phone_held_upright_looks_further_down_until_the_land_fills_the_screen() -> void:
	var rig := rig_on(Vector2i(390, 844))
	var band := (1.0 - 2.0 * rig.top_share()) + (1.0 - 2.0 * rig.bottom_share())
	for l in 9:
		var pose := rig.land_pose(l)
		assert_lte(float(pose["pitch"]), rig.land_pitch(l), "land %d never looks flatter" % l)
		var s := on_screen(rig, l, pose)
		if float(pose["pitch"]) > XoriaCameraRig.STEEPEST_PLAY_PITCH:
			assert_gte((s.y - s.x) * 1.06 / band, XoriaCameraRig.MIN_LAND_FILL - 0.001,
				"land %d fills the space between the controls" % l)
	assert_lt(float(rig.land_pose(1)["pitch"]), rig.land_pitch(1), "a flat land looks further down")


func test_flights_between_lands_at_different_slants_stay_low_flights() -> void:
	var rig := rig_on(Vector2i(390, 844))
	var a := rig.land_pose(1)
	var b := rig.land_pose(2)
	assert_ne(float(a["pitch"]), float(b["pitch"]), "cliff falls' raised fields need less steepening")
	assert_true(rig._is_level(a, b), "land to land flies low")
	assert_false(rig._is_level(a, rig.world_pose()), "land to the whole world rises")


func test_each_land_has_its_own_slant_on_a_wide_screen() -> void:
	var rig := rig_on(Vector2i(1280, 720))
	for l in 9:
		assert_almost_eq(float(rig.land_pose(l)["pitch"]), rig.play_pitch - rig.land_tilt[l], 0.001,
			"land %d" % l)
	assert_ne(rig.land_tilt[0], rig.land_tilt[1], "not every land looks the same way")
	assert_true(rig._is_level(rig.land_pose(1), rig.land_pose(7)), "land to land still flies low")
