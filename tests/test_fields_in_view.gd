extends GutTest
## No field stands in front of the field behind it: from the play view of
## every land, on a wide screen and on a phone held upright, a raised field's
## top never covers more than a sliver of the field just north of it (jungle
## falls' east platforms hid the north-east field this way).

const M = preload("res://game/camera/camera_math.gd")
const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")

## Half the width of the spot a mark stands on, in metres.
const MARK_HALF := 1.2
## The most of a field's depth on screen the field in front of it may cover.
const MAX_COVERED := 0.01

var world: XoriaWorld


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)


func rig_on(size: Vector2i) -> XoriaCameraRig:
	var screen := SubViewport.new()
	screen.size = size
	add_child_autofree(screen)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	screen.add_child(rig)
	rig.set_process(false)
	return rig


## How much of the back field's depth on screen the front field's top covers.
func covered(rig: XoriaCameraRig, pose: Dictionary, l: int, back: int, front: int) -> float:
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
	var tops := rig.field_tops(l)
	var rb := MARK_HALF
	var rf := MARK_HALF + 0.15
	var b := tops[back]
	var f := tops[front]
	var y := func(p: Vector3) -> float:
		return M.screen_point(p, eye, pose["pitch"], rig.vfov, rig.aspect()).y
	var back_far: float = y.call(b - Vector3(0, 0, rb))
	var back_near: float = y.call(b + Vector3(0, 0, rb))
	var front_far: float = y.call(f - Vector3(0, 0, rf))
	return clampf((front_far - back_near) / maxf(back_far - back_near, 0.0001), 0.0, 1.0)


func test_no_field_hides_the_one_behind_it() -> void:
	for size in [Vector2i(1280, 720), Vector2i(390, 844)]:
		var rig := rig_on(size)
		for l in 9:
			var pose := rig.land_pose(l)
			for front in range(3, 9):
				var c := covered(rig, pose, l, front - 3, front)
				assert_lt(c, MAX_COVERED, "land %d: field %d covers %d%% of field %d at %s" % [
					l, front, roundi(c * 100.0), front - 3, str(size)])
