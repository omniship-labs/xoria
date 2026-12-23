extends SceneTree
## Bakes the simple shapes that throw the lands' shadows on a phone
## (XoriaShadowShapes) and saves them to assets/art/land_shadows.res. Run it
## again whenever a land's art changes (tests/test_shadow_shapes.gd fails
## until you do); it takes a few seconds:
##   godot --headless --path . -s tools/world/bake_shadows.gd

const S = preload("res://game/world/shadow_shapes.gd")


func _initialize() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	world.light_shadows = true
	world.use_shadow_shapes = false
	root.add_child(world)
	_bake.call_deferred(world)


func _bake(world: XoriaWorld) -> void:
	var baked := XoriaShadowShapes.new()
	for land in XoriaLandArt.LANDS.size():
		var node := world.lands.get_node("Land%d" % land) as Node3D
		var props := S.covered(node)
		var shape := shape_of(props, node)
		baked.shapes.append(shape)
		baked.fingerprints.append(S.fingerprint(props))
		baked.middles.append(S.middle(props, node))
		print("%s: %d props, %d triangles" % [XoriaLandArt.LANDS[land], props.size(),
			shape.surface_get_array_index_len(0) / 3])
	var err := ResourceSaver.save(baked, S.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("wrote ", S.BAKED, " ", error_string(err))
	quit(0 if err == OK else 1)


## One plain mesh that throws the shadows of all these props of a land.
func shape_of(props: Array[GeometryInstance3D], land_root: Node3D) -> ArrayMesh:
	var points := PackedVector3Array()
	for g in props:
		var faces := S.mesh_of(g).get_faces()
		for at in S.places_of(g, land_root):
			points.append_array(_simplified(at * faces, S.clump_of(g)))
	return _joined(points)


## The same outline with far fewer triangles. Corners in the same small cube
## become one, which joins loose leaves and stones into a few clumps; then
## every corner the outline can do without goes.
func _simplified(points: PackedVector3Array, clump: float) -> PackedVector3Array:
	var places := PackedVector3Array()
	var sums := PackedVector3Array()
	var counts := PackedInt32Array()
	var cells := {}
	var index := PackedInt32Array()
	for p in points:
		var cell := Vector3i((p / clump).round())
		if not cells.has(cell):
			cells[cell] = sums.size()
			sums.append(Vector3.ZERO)
			counts.append(0)
		var i: int = cells[cell]
		sums[i] += p
		counts[i] += 1
		index.append(i)
	for i in sums.size():
		places.append(sums[i] / counts[i])
	var seen := {}
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in places:
		tool.add_vertex(p)
	var plain := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var tri := [index[t], index[t + 1], index[t + 2]]
		if tri[0] == tri[1] or tri[1] == tri[2] or tri[2] == tri[0]:
			continue
		# The shape is drawn from both sides, so a back is the same as a front.
		var key := tri.duplicate()
		key.sort()
		if seen.has(key):
			continue
		seen[key] = true
		for i: int in tri:
			tool.add_index(i)
			plain.append(i)
	var out := PackedVector3Array()
	if plain.is_empty():
		return out
	var box := AABB(places[0], Vector3.ZERO)
	for p in places:
		box = box.expand(p)
	var fewer := tool.generate_lod(S.ERROR / box.get_longest_axis_size())
	# A small prop can vanish altogether, and then every corner is the same:
	# that one stays as it is.
	for i in fewer if fewer.count(0) < fewer.size() else plain:
		out.append(places[i])
	return out


func _joined(points: PackedVector3Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in points:
		tool.add_vertex(p)
	tool.index()
	var look := StandardMaterial3D.new()
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(look)
	return tool.commit()
