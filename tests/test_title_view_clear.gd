extends GutTest
## Nothing tall stands close in front of the title's resting shot: the logo
## and the snowy ridge behind it are what the title shows, on phones and wide
## screens alike (the jungle's mountain once stood in the way).

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")
const M = preload("res://game/camera/camera_math.gd")
## The jungle's north edge. Things south of it stand close to the camera; the
## village and the lands beyond it are what the shot looks at.
const NEAR_EDGE := 6.0
## How much of the shot's middle band may be hidden by near things.
const MOST_HIDDEN := 0.05


## The share of the shot's middle band (logo down to the ridge's foot) where
## a sightline meets something tall south of NEAR_EDGE, going by the height map.
func _hidden(rig: XoriaCameraRig, heights: XoriaTerrainHeights, layout: int, aspect: float) -> float:
	rig.title_layout = layout
	var pose := rig.title_pose()
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"], pose["yaw"])
	var turn := M.pose_basis(pose["pitch"], pose["yaw"])
	var half := tan(deg_to_rad(rig.vfov) / 2.0)
	var hidden := 0
	var all := 0
	for ix in 21:
		for iy in 6:
			var x := lerpf(-0.8, 0.8, ix / 20.0) * half * aspect
			var y := lerpf(0.15, 0.6, iy / 5.0) * half
			var ray := (turn * Vector3(x, y, -1.0)).normalized()
			all += 1
			var d := 1.0
			while (eye + ray * d).z > NEAR_EDGE:
				var p := eye + ray * d
				if p.y < heights.height_at(p.x, p.z):
					hidden += 1
					break
				d += 0.2
	return float(hidden) / all


func test_nothing_tall_stands_in_front_of_the_title() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	var heights := world.terrain
	for shot in [["phone", 1, 390.0 / 844.0], ["tablet", 0, 4.0 / 3.0], ["wide", 0, 16.0 / 9.0]]:
		var share := _hidden(rig, heights, shot[1], shot[2])
		gut.p("%s: %.3f hidden" % [shot[0], share])
		assert_lt(share, MOST_HIDDEN, "the %s title is clear of near things" % shot[0])
