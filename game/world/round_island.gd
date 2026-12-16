class_name XoriaRoundIsland
extends RefCounted
## The island is round (decision, 16 Dec: concept R2): the nine lands sit in
## the middle, and each outer land runs out to one circle round the board.
## Each land's own art stops wherever it was painted to stop, so here every
## land is trimmed to the circle, and the gap up to it is filled with that
## land's own ground and props (assets/art/island/island_fill.glb, built by
## art/island/scripts/island_edges.py, which trims the lands the same way).

## The rim's distance from the board's centre, in metres.
const RADIUS := 29.0
## A part at least this wide is squeezed in to the rim; a smaller one that
## reaches past it is left out.
const BIG := 4.0
const FILL_ART := "res://assets/art/island/island_fill.glb"


## Trims a land, just placed at its centre, to the circle and fills it out.
static func shape(land: int, node: Node3D) -> void:
	var centre := node.position
	trim(node, centre)
	if not ResourceLoader.exists(FILL_ART) or not XoriaLandArt.LANDS.has(land):
		return
	var fill := (load(FILL_ART) as PackedScene).instantiate()
	var part := fill.get_node_or_null(NodePath(XoriaLandArt.LANDS[land]))
	if part != null:
		_fill(part, node)
	fill.free()


## The land's parts that reach past the circle, round a centre in board space.
static func trim(node: Node3D, centre: Vector3) -> void:
	var parts := node.find_children("*", "MeshInstance3D", true, false)
	for found in parts:
		var mi := found as MeshInstance3D
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var xf := _within(mi, node)
		var box := xf * mi.mesh.get_aabb()
		if _reach(box, centre) <= RADIUS:
			continue
		if maxf(box.size.x, box.size.z) >= BIG:
			mi.mesh = _squeezed(mi.mesh, xf, centre)
		else:
			mi.get_parent().remove_child(mi)
			mi.free()


## The farthest a box's corners reach from the board's centre, seen from above.
static func _reach(box: AABB, centre: Vector3) -> float:
	var most := 0.0
	for x in [box.position.x, box.end.x]:
		for z in [box.position.z, box.end.z]:
			most = maxf(most, Vector2(centre.x + x, centre.z + z).length())
	return most


## A node's transform within the land.
static func _within(child: Node3D, node: Node3D) -> Transform3D:
	var xf := child.transform
	var up := child.get_parent()
	while up != node and up is Node3D:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


## A copy of the mesh with every point past the circle moved in onto it.
static func _squeezed(mesh: Mesh, xf: Transform3D, centre: Vector3) -> ArrayMesh:
	var back := xf.affine_inverse()
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var w := xf * points[i]
			var flat := Vector2(centre.x + w.x, centre.z + w.z)
			if flat.length() > RADIUS:
				flat = flat.normalized() * RADIUS
				w.x = flat.x - centre.x
				w.z = flat.y - centre.z
				points[i] = back * w
		arrays[Mesh.ARRAY_VERTEX] = points
		var kind := Mesh.PRIMITIVE_TRIANGLES
		if mesh is ArrayMesh:
			kind = (mesh as ArrayMesh).surface_get_primitive_type(s)
		out.add_surface_from_arrays(kind, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Adds the land's fill: its ground, rocks and copies of its own props. A
## mesh "<what>__<node>" wears that node's material; an empty "p__<node>__<n>"
## is where a copy of that node stands.
static func _fill(part: Node, node: Node3D) -> void:
	for child in part.get_children():
		var bits := String(child.name).split("__")
		if bits.size() < 2:
			continue
		if child is MeshInstance3D:
			var lender := _lender(node, bits[1])
			var mi := (child as MeshInstance3D).duplicate() as MeshInstance3D
			if lender is MeshInstance3D:
				for s in mi.mesh.get_surface_count():
					mi.set_surface_override_material(s, (lender as MeshInstance3D).get_active_material(0))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
		elif bits[0] == "p":
			var from := _lender(node, bits[1])
			if from == null:
				continue
			var copy := from.duplicate() as Node3D
			copy.name = String(child.name)
			copy.transform = (child as Node3D).transform
			node.add_child(copy)


## The land's node of that name. Blender numbers a second mesh of the same
## name (".001", "_001" here), so that number is dropped when needed.
static func _lender(node: Node3D, name: String) -> Node3D:
	var found := node.get_node_or_null(NodePath(name)) as Node3D
	if found == null and name.length() > 4 and name[-4] == "_" and name.right(3).is_valid_int():
		found = node.get_node_or_null(NodePath(name.left(-4))) as Node3D
	return found
