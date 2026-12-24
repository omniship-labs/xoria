class_name XoriaWalkGround
extends StaticBody3D
## The solid ground of one land, for walking about in it (Explore's Walk). It
## is made from the land's own painted meshes when the walk starts, so it
## always fits the art: whatever XoriaWalkMap counts as hard (ground, stones,
## bridges, roofs, trunks) can be stood on and bumped into, and plants, light
## and spray can be walked through.
##
## The painted beds of the canals lie just under the water, too shallow to swim
## in. Here whatever lies under a water surface is pushed DEPTH further down,
## which nobody sees, because the water is painted solid.
##
## Everything is in board space (metres), as a child of the board.

const G = preload("res://game/world/board_geometry.gd")
## Its own physics layer: nothing else in the game uses physics.
const LAYER := 1
## How much deeper the water is to swim in than it is painted, in metres.
const DEPTH := 1.0
## A bed this far under the surface is under water, in metres.
const UNDER := 0.004
const NO_WATER := -100.0
## Nobody walks nearer the land's edge than this, in metres: the walk is on
## one land only for now.
const EDGE := 0.35

var land := 4
## The water's surface, three points a triangle.
var _water := PackedVector3Array()


func _init() -> void:
	name = "WalkGround"
	collision_layer = LAYER
	collision_mask = 0


## Makes the ground of a land from its art. False if the land has none.
func build(world: XoriaWorld, of_land: int) -> bool:
	land = of_land
	var node := world.lands.get_node_or_null("Land%d" % land) as Node3D
	if node == null or not XoriaLandArt.has(land):
		return false
	var to_board := world.board.global_transform.affine_inverse()
	var lights := world.night_lights(land)
	var hard: Array[PackedVector3Array] = []
	for found in node.find_children("*", "GeometryInstance3D", true, false):
		if lights != null and (found == lights or lights.is_ancestor_of(found)):
			continue
		var mesh: Mesh = null
		var places: Array[Transform3D] = []
		if found is MeshInstance3D:
			mesh = found.mesh
			places.append(to_board * found.global_transform)
		elif found is MultiMeshInstance3D and found.multimesh:
			mesh = found.multimesh.mesh
			for i in found.multimesh.instance_count:
				places.append(to_board * found.global_transform * found.multimesh.get_instance_transform(i))
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var material: Material = found.get_active_material(s) if found is MeshInstance3D \
				else (found.material_override if found.material_override else mesh.surface_get_material(s))
			var kind := XoriaWalkMap.kind_of(material)
			if kind == XoriaWalkMap.SOFT_KIND:
				continue
			var points := _triangles(mesh, s)
			for xf in places:
				if kind == XoriaWalkMap.WATER_KIND:
					_water.append_array(xf * points)
				else:
					hard.append(xf * points)
	var faces := PackedVector3Array()
	var highest := NO_WATER
	for p in _water:
		highest = maxf(highest, p.y)
	for points in hard:
		for i in points.size():
			var p := points[i]
			if p.y < highest and p.y < water_at(Vector2(p.x, p.z)) - UNDER:
				points[i].y -= DEPTH
		faces.append_array(points)
	if faces.is_empty():
		return false
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	add_child(holder)
	return true


## How high the water's surface is at a spot, or NO_WATER.
func water_at(p: Vector2) -> float:
	var best := NO_WATER
	for i in range(0, _water.size() - 2, 3):
		var a := _water[i]
		var b := _water[i + 1]
		var c := _water[i + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 1e-9:
			continue
		var v := ((p.x - a.x) * (c.z - a.z) - (c.x - a.x) * (p.y - a.z)) / area
		var w := ((b.x - a.x) * (p.y - a.z) - (p.x - a.x) * (b.z - a.z)) / area
		if v >= -0.001 and w >= -0.001 and v + w <= 1.001:
			best = maxf(best, a.y + v * (b.y - a.y) + w * (c.y - a.y))
	return best


## A spot moved in from the land's edge.
func inside(p: Vector3, room: float = EDGE) -> Vector3:
	var c := G.land_center(land)
	var half := G.LAND_SIZE * 0.5 - room
	return Vector3(clampf(p.x, c.x - half, c.x + half), p.y, clampf(p.z, c.z - half, c.z + half))


static func _triangles(mesh: Mesh, surface: int) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return points
	var out := PackedVector3Array()
	for i: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
		out.append(points[i])
	return out
