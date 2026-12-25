class_name XoriaWalkGround
extends Node3D
## The solid ground of the whole island, for walking about on it (Explore's
## Walk). It is made from the lands' own painted meshes, so it always fits the
## art: whatever XoriaWalkMap counts as hard (ground, stones, bridges, roofs)
## can be stood on, bumped into and climbed, and so can the trunks of trees, rope
## bridges. Leaves, grass, light and spray can be walked through.
##
## Only the land the walk starts on is made at once. The others follow a little
## each frame, the nearest first (build_some), or at once if somebody gets there
## sooner (need).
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
## A bed this far under the surface is under water, in metres; one deeper than
## this is deep enough to swim over as it is.
const UNDER := 0.004
const DEEP_ENOUGH := 1.5
const NO_WATER := -100.0
## Nobody walks nearer the island's rim than this, in metres.
const EDGE := 0.6
## The water is looked up in squares this wide, in metres.
const POND := 0.5
## How many triangles one piece of ground holds, and how many are made at a go.
const PIECE := 1000
const GO := 500
## A tree whose trunk is painted in one with its leaves gets the part of it
## this near its middle, in metres, up to this share of its height.
const TRUNK := 0.17
const TRUNK_SHARE := 0.6
const WHOLE_TREES := ["almond"]
## Meshes that are one tree each, by name, and none of those that aren't, or that
## spread wider than this in metres.
const TREES := ["tree", "almond", "palm", "sakura", "maple", "kapok", "pine"]
const NOT_TREES := ["roots", "border", "fronds", "rock", "batch", "ground"]
const WIDEST_TREE := 6.0
## A trunk is followed up in rings this far apart, each at most this far to the
## side of the one below, in metres.
const RING := 0.25
const BEND := 0.35
## How far under the very top of a tree they stop, in metres.
const TREETOP := 0.2
## A ladder is stepped onto from this near its end, in metres.
const LADDER_NEAR := 0.45
## A trunk is taken hold of from this far off its bark, in metres.
const TRUNK_NEAR := 0.4

var world: XoriaWorld
## The rope ladders: the foot and the top of each.
var ladders: Array[PackedVector3Array] = []
## The trees: a line up the middle of each, from the foot to the top, and how thick
## the trunk is at each point of it, with what the art calls it and its land.
var trees: Array[Dictionary] = []
## The water's surface, three points a triangle, and which of them lie over
## each square.
var _water := PackedVector3Array()
var _ponds := {}
## The highest water over each square.
var _tops := {}
## What is still to be made of each land: {mesh, surface, places, raft, trunk}.
var _todo: Array[Array] = []
## The one being made: its triangles in the land's art (corners, and which three
## make each, if they are shared), and how far it has got.
var _corners := PackedVector3Array()
var _index := PackedInt32Array()
var _size := 0
var _place := 0
var _at := 0
var _faces := PackedVector3Array()
## The bodies that ride the swell, with the raft each belongs to.
var _rafts: Array[Dictionary] = []


func _init() -> void:
	name = "WalkGround"


## Finds what there is to stand on, everywhere. False if no land has any art.
func prepare(of: XoriaWorld, walk: XoriaWalkMap = null) -> bool:
	world = of
	var to_board := world.board.global_transform.affine_inverse()
	var any := false
	_todo.clear()
	for land in 9:
		_todo.append([])
		var node := world.lands.get_node_or_null("Land%d" % land) as Node3D
		if node == null or not XoriaLandArt.has(land):
			continue
		any = true
		_find(node, _todo[land], to_board, world.night_lights(land))
	var island := world.get_node_or_null("Island")
	if island:
		for lip: Node in island.find_children("lip_*", "MeshInstance3D", true, false):
			var land := XoriaLandArt.LANDS.values().find(String(lip.name).trim_prefix("lip_"))
			if land >= 0:
				_add_jobs(lip as MeshInstance3D, _todo[XoriaLandArt.LANDS.keys()[land]], to_board, null)
	if walk:
		_find_ladders(walk)
	return any


func _find(node: Node3D, jobs: Array, to_board: Transform3D, lights: Node) -> void:
	for found in node.find_children("*", "GeometryInstance3D", true, false):
		if lights != null and (found == lights or lights.is_ancestor_of(found)):
			continue
		_add_jobs(found, jobs, to_board, node)


func _add_jobs(found: GeometryInstance3D, jobs: Array, to_board: Transform3D, land: Node3D) -> void:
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
		return
	var raft := _raft_of(found, land)
	if raft:
		places = [raft.global_transform.affine_inverse() * found.global_transform]
	if raft == null and found is MeshInstance3D and _is_tree(found.name, mesh, places[0]):
		jobs.append({"tree": found, "place": places[0], "raft": null})
	for s in mesh.get_surface_count():
		var material: Material = found.get_active_material(s) if found is MeshInstance3D \
			else (found.material_override if found.material_override else mesh.surface_get_material(s))
		if XoriaWalkMap.kind_of(material) == XoriaWalkMap.WATER_KIND:
			var points := _triangles(mesh, s)
			for xf in places:
				_add_water(xf * points)
			continue
		var trunk := false
		if not is_hard(material):
			trunk = WHOLE_TREES.any(func(tree: String) -> bool: return tree in String(found.name))
			if not trunk:
				continue
		jobs.append({"mesh": mesh, "surface": s, "places": places, "raft": raft, "trunk": trunk})


## The raft something is part of, which moves with the swell, or null.
static func _raft_of(node: Node, land: Node3D) -> Node3D:
	while land != null and node != null and node != land:
		if String(node.name).begins_with("raft_"):
			return node as Node3D
		node = node.get_parent()
	return null


## True for what they stand on, bump into and climb: more than the villagers' own
## walk map, which leaves out trunks and rope bridges.
static func is_hard(material: Material) -> bool:
	if material == null:
		return false
	return XoriaWalkMap.kind_of(material) == XoriaWalkMap.HARD_KIND \
		or material.resource_name.contains("bark") or material.resource_name.contains("rope")


## The rope ladders lean out over ledges, so they are climbed along their own
## line, as the villagers do.
func _find_ladders(walk: XoriaWalkMap) -> void:
	ladders.clear()
	for i in walk.link_count():
		if walk.link_kind(i) == XoriaWalkMap.Link.CLIMB:
			ladders.append(PackedVector3Array([walk.link_end(i, 0), walk.link_end(i, 1)]))


## The ladder that somebody at a spot, going a way, would step onto: [which, from
## which end, 0 for its foot and 1 for its top], or nothing.
func ladder_at(p: Vector3, way: Vector2) -> Array:
	for i in ladders.size():
		var line := ladders[i]
		var up := Vector2(line[1].x - line[0].x, line[1].z - line[0].z).normalized()
		for end in 2:
			var off := p - line[end]
			if absf(off.y) < 0.4 and Vector2(off.x, off.z).length() < LADDER_NEAR \
					and way.normalized().dot(up if end == 0 else -up) > 0.6:
				return [i, end]
	return []


func is_ready(land: int) -> bool:
	return _todo[land].is_empty()


## Makes sure that there is ground at a spot and just round it.
func need(p: Vector3, round_it := 1.0) -> void:
	for off: Vector2 in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var land := XoriaWalkMap.land_at(Vector2(p.x, p.z) + off * round_it)
		while not is_ready(land):
			_make_some(land)


## Makes more of the ground for about so many milliseconds, nearest first. True
## while there is more to make.
func build_some(near: Vector3, ms: float) -> bool:
	var until := Time.get_ticks_usec() + int(ms * 1000.0)
	while Time.get_ticks_usec() < until:
		var best := -1
		var best_far := INF
		for land in 9:
			var c := G.land_center(land)
			var far := maxf(absf(near.x - c.x), absf(near.z - c.z))
			# A land that has been begun is finished first.
			if not is_ready(land) and (far < best_far or land == _begun):
				best = land
				best_far = far if land != _begun else -1.0
		if best < 0:
			return false
		_make_some(best)
	return true


var _begun := -1


## Makes a few hundred triangles of a land's ground.
func _make_some(land: int) -> void:
	if _begun >= 0 and _begun != land:
		while not is_ready(_begun):
			_make_some(_begun)
	_begun = land
	var job: Dictionary = _todo[land][-1]
	if job.has("tree"):
		_todo[land].pop_back()
		_find_trunk(job.tree, job.place)
		_finish_piece(land, null)
		return
	if _size == 0:
		if job.trunk:
			_corners = _trunk_of(_triangles(job.mesh, job.surface))
			_index.clear()
		else:
			var arrays: Array = job.mesh.surface_get_arrays(job.surface)
			_corners = arrays[Mesh.ARRAY_VERTEX]
			_index = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		_size = _corners.size() if _index.is_empty() else _index.size()
		_place = 0
		_at = 0
	var end := mini(_at + GO * 3, _size)
	var part := _corners.slice(_at, end) if _index.is_empty() else PackedVector3Array()
	if not _index.is_empty():
		part.resize(end - _at)
		for i in end - _at:
			part[i] = _corners[_index[_at + i]]
	part = (job.places[_place] as Transform3D) * part
	if job.raft == null:
		_sink_beds(part)
	_faces.append_array(part)
	_at = end
	if _at >= _size:
		_at = 0
		_place += 1
		if _place >= job.places.size():
			_size = 0
			_todo[land].pop_back()
	_finish_piece(land, job.raft)


## Makes a body of what is gathered so far once it is enough, or nothing more
## belongs with it.
func _finish_piece(land: int, raft: Node3D) -> void:
	var next: Node3D = _todo[land][-1].raft if not is_ready(land) else null
	if _faces.size() >= PIECE * 3 or is_ready(land) or next != raft:
		_add_body(_faces, raft)
		_faces = PackedVector3Array()
	if is_ready(land):
		_begun = -1


func _add_body(faces: PackedVector3Array, raft: Node3D) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	# Solid from the outside only, so whoever ends up in a rock can walk out of it.
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body: PhysicsBody3D = StaticBody3D.new() if raft == null else AnimatableBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.add_child(holder)
	if raft:
		(body as AnimatableBody3D).sync_to_physics = false
		_rafts.append({"body": body, "raft": raft})
	add_child(body)
	if raft:
		body.global_transform = raft.global_transform


## Moves the rafts' solid parts to where the swell has the rafts now.
func ride_swell() -> void:
	for r in _rafts:
		(r.body as Node3D).global_transform = (r.raft as Node3D).global_transform


# --- Water ----------------------------------------------------------------------------

func _add_water(points: PackedVector3Array) -> void:
	for i in range(0, points.size() - 2, 3):
		var a := points[i]
		var b := points[i + 1]
		var c := points[i + 2]
		if absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) < 1e-9:
			continue
		var from := _water.size()
		_water.append_array([a, b, c])
		var low := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
		var high := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
		var reach := XoriaRoundIsland.RADIUS + 1.0
		low = low.clampf(-reach, reach)
		high = high.clampf(-reach, reach)
		for z in range(floori(low.y / POND), floori(high.y / POND) + 1):
			for x in range(floori(low.x / POND), floori(high.x / POND) + 1):
				var square := Vector2i(x, z)
				if not _ponds.has(square):
					_ponds[square] = PackedInt32Array()
				_ponds[square].append(from)
				_tops[square] = maxf(_tops.get(square, NO_WATER), maxf(a.y, maxf(b.y, c.y)))


## How high the water's surface is at a spot, or NO_WATER. Only water no higher
## than under counts: a pool up on a ledge is not over whoever walks below it.
func water_at(p: Vector2, under := INF) -> float:
	var best := NO_WATER
	var here := Vector2i(floori(p.x / POND), floori(p.y / POND))
	if not _ponds.has(here):
		return best
	for i: int in _ponds[here]:
		var a := _water[i]
		var b := _water[i + 1]
		var c := _water[i + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		var v := ((p.x - a.x) * (c.z - a.z) - (c.x - a.x) * (p.y - a.z)) / area
		var w := ((b.x - a.x) * (p.y - a.z) - (p.x - a.x) * (b.z - a.z)) / area
		if v >= -0.001 and w >= -0.001 and v + w <= 1.001:
			var y := a.y + v * (b.y - a.y) + w * (c.y - a.y)
			if y <= under:
				best = maxf(best, y)
	return best


func _sink_beds(points: PackedVector3Array) -> void:
	for i in points.size():
		var p := points[i]
		if p.y > _tops.get(Vector2i(floori(p.x / POND), floori(p.z / POND)), NO_WATER) - UNDER:
			continue
		var top := water_at(Vector2(p.x, p.z), p.y + DEEP_ENOUGH)
		if p.y < top - UNDER:
			points[i].y -= DEPTH


# --- The rim --------------------------------------------------------------------------

## How far from the island's middle its rim is, that way.
func rim_at(p: Vector3) -> float:
	return minf(XoriaRoundIsland.RADIUS, world.rim.edge_at(p.x, p.z) if world.rim else INF)


## A spot moved in from the island's rim.
func inside(p: Vector3, room: float = EDGE) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var most := rim_at(p)
	if flat.length() <= most - room:
		return p
	flat = flat.normalized() * (most - room)
	return Vector3(flat.x, p.y, flat.y)


# --- Trees ----------------------------------------------------------------------------

static func _is_tree(called: String, mesh: Mesh, place: Transform3D) -> bool:
	var size := (place * mesh.get_aabb()).size
	return TREES.any(func(t: String) -> bool: return t in called) \
		and not NOT_TREES.any(func(t: String) -> bool: return t in called) \
		and maxf(size.x, size.z) < WIDEST_TREE and size.y > 1.0


## Follows a tree's trunk up from its foot, and on from where the bark ends to the
## top of its leaves.
func _find_trunk(tree: MeshInstance3D, place: Transform3D) -> void:
	var bark := PackedVector3Array()
	var all := PackedVector3Array()
	for s in tree.mesh.get_surface_count():
		var points: PackedVector3Array = place * (tree.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		all.append_array(points)
		if is_hard(tree.get_active_material(s)):
			bark.append_array(points)
	if bark.is_empty():
		bark = place * _trunk_of(_triangles(tree.mesh, 0))
	if bark.is_empty():
		return
	var low := INF
	for p in bark:
		low = minf(low, p.y)
	var rings := {}
	for p in bark:
		var ring := floori((p.y - low) / RING)
		if not rings.has(ring):
			rings[ring] = PackedVector3Array()
		rings[ring].append(p)
	var line := PackedVector3Array()
	var thick := PackedFloat32Array()
	var order := rings.keys()
	order.sort()
	for ring: int in order:
		var middle := Vector3.ZERO
		var near := PackedVector3Array()
		for p: Vector3 in rings[ring]:
			if line.is_empty() or Vector2(p.x - line[-1].x, p.z - line[-1].z).length() < BEND:
				near.append(p)
				middle += p
		if near.is_empty():
			continue
		middle /= near.size()
		var wide := 0.0
		for p in near:
			wide += Vector2(p.x - middle.x, p.z - middle.z).length() / near.size()
		if near.size() < 4 and not thick.is_empty():
			wide = thick[-1] * 0.85  # too few points to tell by
		if line.is_empty():
			middle.y = low
		line.append(middle)
		thick.append(clampf(wide, 0.03, 0.5))
	var high := -INF
	for p in all:
		high = maxf(high, p.y)
	var top := Vector3.ZERO
	var n := 0
	for p in all:
		if p.y > high - RING:
			top += p
			n += 1
	top = top / n
	top.y = high - TREETOP
	while line.size() > 1 and line[-1].y > top.y - RING:
		line.remove_at(line.size() - 1)
		thick.remove_at(thick.size() - 1)
	line.append(top)
	thick.append(0.03)
	trees.append({"line": line, "thick": thick, "called": String(tree.name),
		"land": XoriaWalkMap.land_at(Vector2(line[0].x, line[0].z))})


## The tree whose trunk somebody at a spot is pushing at, or -1.
func tree_at(p: Vector3, way: Vector2) -> int:
	for i in trees.size():
		var line: PackedVector3Array = trees[i].line
		if absf(line[0].x - p.x) > 3.0 or absf(line[0].z - p.z) > 3.0 \
				or p.y < line[0].y - 0.4 or p.y > line[-1].y - 0.5:
			continue
		var trunk := trunk_at(i, p.y + 0.3)
		var to := Vector2(trunk.x - p.x, trunk.z - p.z)
		if to.length() < maxf(trunk.w, trunk_at(i, p.y).w) + TRUNK_NEAR and to.normalized().dot(way.normalized()) > 0.6:
			return i
	return -1


## The middle of a tree's trunk at a height, with its thickness as w.
func trunk_at(tree: int, y: float) -> Vector4:
	var line: PackedVector3Array = trees[tree].line
	var thick: PackedFloat32Array = trees[tree].thick
	for i in range(1, line.size()):
		if y <= line[i].y or i == line.size() - 1:
			var t := clampf((y - line[i - 1].y) / maxf(line[i].y - line[i - 1].y, 0.001), 0.0, 1.0)
			var at := line[i - 1].lerp(line[i], t)
			return Vector4(at.x, y, at.z, lerpf(thick[i - 1], thick[i], t))
	return Vector4(line[0].x, y, line[0].z, thick[0])


# --- Meshes ---------------------------------------------------------------------------

## The triangles of a tree's trunk: those close round the middle of its foot.
static func _trunk_of(points: PackedVector3Array) -> PackedVector3Array:
	var low := INF
	var high := -INF
	for p in points:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var foot := Vector2.ZERO
	var n := 0
	for p in points:
		if p.y < low + 0.1:
			foot += Vector2(p.x, p.z)
			n += 1
	foot /= maxi(n, 1)
	var top := lerpf(low, high, TRUNK_SHARE)
	var out := PackedVector3Array()
	for i in range(0, points.size() - 2, 3):
		var near := true
		for k in 3:
			var p := points[i + k]
			near = near and p.y < top and Vector2(p.x, p.z).distance_to(foot) < TRUNK
		if near:
			out.append_array([points[i], points[i + 1], points[i + 2]])
	return out


static func _triangles(mesh: Mesh, surface: int) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return points
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if index.is_empty():
		return points
	var out := PackedVector3Array()
	out.resize(index.size())
	for i in index.size():
		out[i] = points[index[i]]
	return out
