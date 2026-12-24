class_name XoriaIslandSides
extends Node
## Leaves out the island's cliffs, and what hangs on them, while the camera
## stands where it can't see them. They all face outward, so from over the
## lands, which is nearly every view of a game, only the lip that rolls over
## the rim shows, and that has meshes of its own (art/island/scripts/island_cliffs.py).

## Which way each outer land's cliff faces, in degrees from east turning north,
## and how far it runs to each side.
const FACES := {
	"cliff_falls": 45.0, "snowy_ridge": 90.0, "pine_wood": 135.0, "rust_wastes": 180.0,
	"blossom_hills": 225.0, "jungle_falls": 270.0, "standing_stones": 315.0, "pirate_cove": 0.0,
}
const TO_THE_SIDE := 14.0
const AT_A_CORNER := 36.0
## The wall can't be seen from closer in than this (metres from the middle)...
const WALL_FROM := 28.0
## ...and what hangs on it, small as it is, is left out a little further in.
const PLANTS_FROM := 21.0
## A phone's screen is small, so there the plants go from this far away on.
const PHONE_PLANTS_RANGE := 34.0
## A camera lower than this looks up at the cliffs from under the island.
const OVER := 0.6

## The outline of the cliffs, seen from the side: how far out, how high. No
## part of them stands outside it, but for the rock's tip, which leans.
const OUTLINE: Array[Vector2] = [Vector2(26.5, 4.0), Vector2(30.5, 4.0), Vector2(30.0, -8.0), Vector2(20.0, -15.0)]
## The box round the tip: from the middle out, and from where down.
const TIP := 5.0
const TIP_FROM := -14.0
const LOWEST := -22.5
## Two lands' cliffs grow into each other: this much further to each side, in degrees.
const BLEND := 4.0

## land -> its meshes: [the wall], [what hangs on it].
var _walls := {}
var _plants := {}
## land -> points round its stretch of the cliffs.
var _hulls := {}
var _seen_from := Transform3D()


static func on(island: Node3D) -> XoriaIslandSides:
	var sides := XoriaIslandSides.new()
	sides.name = "Sides"
	for land: String in FACES:
		sides._hulls[land] = hull(land)
		sides._walls[land] = _found(island, ["cliff_" + land])
		sides._plants[land] = _found(island, ["green_" + land, "solid_" + land])
		if XoriaPhoneTier.is_phone():
			for node: GeometryInstance3D in sides._plants[land]:
				node.visibility_range_end = PHONE_PLANTS_RANGE
	return sides


static func _found(island: Node3D, names: Array[String]) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for name in names:
		var node := island.find_child(name, true, false) as Node3D
		if node != null:
			out.append(node)
	return out


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_transform == _seen_from:
		return
	_seen_from = camera.global_transform
	look_from(camera.global_position, camera.get_frustum())


## Shows what a camera at this place can see. frustum: the planes round its
## view, facing out, or none for a view all round.
func look_from(eye: Vector3, frustum: Array[Plane] = []) -> void:
	for land: String in FACES:
		var far := how_far_out(land, eye)
		var there := far > PLANTS_FROM and not _outside(_hulls[land], frustum)
		for node in _walls[land]:
			node.visible = there and far > WALL_FROM
		for node in _plants[land]:
			node.visible = there


static func _outside(points: PackedVector3Array, frustum: Array[Plane]) -> bool:
	for plane in frustum:
		var out := true
		for p in points:
			if plane.distance_to(p) < 0.0:
				out = false
				break
		if out:
			return true
	return false


## Points round a land's stretch of the cliffs, which none of it lies outside.
## Closer round it than its box, which reaches far in under the lands.
static func hull(land: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	var half := AT_A_CORNER if fmod(FACES[land], 90.0) > 1.0 else TO_THE_SIDE
	for x: float in [-TIP, TIP]:
		for z: float in [-TIP, TIP]:
			out.append(Vector3(x, TIP_FROM, z))
			out.append(Vector3(x, LOWEST, z))
	for k in 5:
		var a := deg_to_rad(FACES[land] + (half + BLEND) * (k - 2) / 2.0)
		for p in OUTLINE:
			out.append(Vector3(cos(a) * p.x, p.y, -sin(a) * p.x))
	return out


## How far out over a land's rim this place lies: the most it reaches from the
## middle of the island in any direction the land's cliff faces.
static func how_far_out(land: String, eye: Vector3) -> float:
	if eye.y < OVER:
		return INF
	var flat := Vector2(eye.x, -eye.z)
	var half := AT_A_CORNER if fmod(FACES[land], 90.0) > 1.0 else TO_THE_SIDE
	var off := absf(angle_difference(flat.angle(), deg_to_rad(FACES[land])))
	return flat.length() * cos(clampf(off - deg_to_rad(half), 0.0, PI))
