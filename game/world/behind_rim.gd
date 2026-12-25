class_name XoriaBehindRim
extends Node
## Leaves out the lands while Explore's drone is down beside the cliffs and the
## island's own rock stands before them. The engine draws whatever is in front
## of the camera, seen or not, and here that would be the cliffs and most of
## the lands behind them at once, more than a phone draws anywhere else.
##
## Each land is known by the highest point in every block of a coarse grid. A
## block shows if the line from the camera to its top clears the rim.

const G := preload("res://game/world/board_geometry.gd")
## A block's side, in metres.
const BLOCK := 4.0
## A land's things may lean this far over its neighbours'.
const OVERLAP := 2.0
## Sails, flags and people may stand this much over what the map knows.
const SPARE := 1.0
## Nothing is left out from higher than this: the ground hides little there.
const UNDER := -1.0
## The rim's lowest ground, and the closest in that it runs.
const LIP := -0.5
const CLOSEST := 27.5
## The pirate cove's sea falls over the rim, so it always shows.
const ALWAYS: Array[int] = [5]

var world: XoriaWorld
## land -> its blocks: x and z of the middle, and the height in y.
var _blocks: Array[PackedVector3Array] = []
var _seen_from := Vector3.INF
var _any_hidden := false


static func on(for_world: XoriaWorld) -> XoriaBehindRim:
	var it := XoriaBehindRim.new()
	it.name = "BehindRim"
	it.world = for_world
	for land in 9:
		it._blocks.append(blocks(land, for_world.terrain, for_world.rim))
	return it


## The blocks a land's things stand in.
static func blocks(land: int, terrain: XoriaTerrainHeights, rim: XoriaRimShape) -> PackedVector3Array:
	var c := G.land_center(land)
	var half := G.LAND_SIZE * 0.5 + OVERLAP
	var from := Vector2(c.x - half, c.z - half)
	var to := Vector2(c.x + half, c.z + half)
	# The outer lands run on to the rim.
	for axis in 2:
		if from[axis] < -G.HALF_BOARD:
			from[axis] = -XoriaRimShape.HALF
		if to[axis] > G.HALF_BOARD:
			to[axis] = XoriaRimShape.HALF
	var out := PackedVector3Array()
	var x := from.x + BLOCK * 0.5
	while x < to.x + BLOCK * 0.5:
		var z := from.y + BLOCK * 0.5
		while z < to.y + BLOCK * 0.5:
			if Vector2(x, z).length() < 30.0 + BLOCK:
				var top := rim.highest_near(x, z, BLOCK * 0.5)
				if maxf(absf(x), absf(z)) < XoriaTerrainHeights.EDGE:
					top = maxf(top, terrain.highest_near(x, z, BLOCK * 0.5))
				out.append(Vector3(x, top + SPARE, z))
			z += BLOCK
		x += BLOCK
	return out


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := world.board.global_transform.affine_inverse() * camera.global_position
	if eye.is_equal_approx(_seen_from):
		return
	_seen_from = eye
	look_from(eye)


## Shows the lands that a camera at this spot (board space) can see.
func look_from(eye: Vector3) -> void:
	var below := eye.y < UNDER
	if not below and not _any_hidden:
		return
	_any_hidden = false
	for land in 9:
		var node := world.lands.get_node_or_null("Land%d" % land) as Node3D
		if node == null:
			continue
		node.visible = not below or land in ALWAYS or in_sight(_blocks[land], eye)
		_any_hidden = _any_hidden or not node.visible


## Does the top of any of these blocks clear the rim, seen from below it?
static func in_sight(land_blocks: PackedVector3Array, eye: Vector3) -> bool:
	var e := Vector2(eye.x, eye.z)
	var out := e.length()
	if out <= CLOSEST:
		return false
	for block in land_blocks:
		# The block's nearest point, the least hidden.
		var p := Vector2(clampf(e.x, block.x - BLOCK * 0.5, block.x + BLOCK * 0.5),
			clampf(e.y, block.z - BLOCK * 0.5, block.z + BLOCK * 0.5))
		var way := p - e
		var far := way.length()
		if far < 0.01:
			return true
		# Where the line comes in over the rim.
		way /= far
		var along := -e.dot(way)
		var inside := CLOSEST * CLOSEST - (out * out - along * along)
		if inside <= 0.0:
			return true
		var rim_at := along - sqrt(inside)
		if rim_at >= far or eye.y + (block.y - eye.y) * rim_at / far > LIP:
			return true
	return false
