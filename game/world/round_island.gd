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
## A part at least this wide is cut off at the rim; a smaller one that reaches
## past it is left out.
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
		if String(mi.name).ends_with("_fall"):
			mi.mesh = _drawn_in(mi.mesh, xf, centre)
		elif maxf(box.size.x, box.size.z) >= BIG:
			var cut := _cut(mi.mesh, xf, centre)
			if cut.get_surface_count() > 0:
				mi.mesh = cut
			else:
				mi.get_parent().remove_child(mi)
				mi.free()
		else:
			mi.get_parent().remove_child(mi)
			mi.free()


## A copy of a fall's mesh with every point past the circle pulled in to it, so
## that it hangs on the rim.
static func _drawn_in(mesh: Mesh, xf: Transform3D, centre: Vector3) -> ArrayMesh:
	var out := ArrayMesh.new()
	var back := xf.affine_inverse()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var w := xf * points[i]
			var flat := Vector2(centre.x + w.x, centre.z + w.z)
			if flat.length() > RADIUS:
				flat = flat.normalized() * RADIUS
				points[i] = back * Vector3(flat.x - centre.x, w.y, flat.y - centre.z)
		arrays[Mesh.ARRAY_VERTEX] = points
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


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


## A copy of the mesh cut off at the circle. A triangle that crosses it is cut
## where it crosses, so the ground keeps its slope and its picture up to the rim.
static func _cut(mesh: Mesh, xf: Transform3D, centre: Vector3) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var count := points.size()
		var index := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			index = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index = PackedInt32Array(range(count))
		var flat := PackedVector2Array()
		for p in points:
			var w := xf * p
			flat.append(Vector2(centre.x + w.x, centre.z + w.z))
		var kept := PackedInt32Array()
		# The corners made by cutting: between which two, and how far along.
		var cuts: Array[Vector3] = []
		var known := {}
		for t in range(0, index.size(), 3):
			var corner := PackedInt32Array()
			for k in 3:
				var a := index[t + k]
				var b := index[t + (k + 1) % 3]
				var a_in := flat[a].length_squared() <= RADIUS * RADIUS
				if a_in:
					corner.append(a)
				if a_in == (flat[b].length_squared() <= RADIUS * RADIUS):
					continue
				var side := Vector2i(mini(a, b), maxi(a, b))
				if not known.has(side):
					known[side] = count + cuts.size()
					cuts.append(Vector3(side.x, side.y, _crossing(flat[side.x], flat[side.y])))
				corner.append(known[side])
			for k in range(2, corner.size()):
				kept.append_array([corner[0], corner[k - 1], corner[k]])
		if kept.is_empty():
			continue
		for kind in Mesh.ARRAY_INDEX:
			if arrays[kind] != null:
				arrays[kind] = _with_cuts(arrays[kind], count, cuts, kind)
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	return out


## How far along from a to b the circle is crossed, one of them being inside it.
static func _crossing(a: Vector2, b: Vector2) -> float:
	var d := b - a
	var half := a.dot(d) / d.length_squared()
	var root := sqrt(maxf(half * half - (a.length_squared() - RADIUS * RADIUS) / d.length_squared(), 0.0))
	return clampf(-half + root if a.length_squared() <= RADIUS * RADIUS else -half - root, 0.0, 1.0)


## One of a surface's arrays with the numbers of the corners made by cutting added.
static func _with_cuts(array: Variant, count: int, cuts: Array[Vector3], kind: int) -> Variant:
	var wide: int = array.size() / count
	for c in cuts:
		for k in wide:
			var a: Variant = array[int(c.x) * wide + k]
			var b: Variant = array[int(c.y) * wide + k]
			var mixed: Variant = lerp(a, b, c.z)
			if kind == Mesh.ARRAY_NORMAL:
				mixed = (mixed as Vector3).normalized()
			elif kind == Mesh.ARRAY_TANGENT and k == 3:
				mixed = a  # which way round the picture lies
			array.append(mixed)
	return array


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
			if bits[0] != "crags":  # those stand high enough to shade the land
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
