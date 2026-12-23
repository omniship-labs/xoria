extends SceneTree
## Bakes the painted lands' soft shade (XoriaLandShade) and saves it to
## assets/art/land_shade.res. Run it again whenever a land's art changes
## (tests/test_land_shade.gd fails until you do); it takes a minute or two:
##   godot --headless --path . -s tools/world/bake_shade.gd
##
## Every land's meshes go into the physics world as still bodies; then for
## each land, each spot on its grid and each surface facing up there, rays
## over the sky above it count how much of it is blocked.

const S = preload("res://game/world/land_shade.gd")

## Collision layers: solid things, and cut-out leaves that let some sky by.
const SOLID := 1
const SOFT := 2

var _space: PhysicsDirectSpaceState3D
var _down := PhysicsRayQueryParameters3D.new()
var _sky := PhysicsRayQueryParameters3D.new()
var _dirs := S.sky_directions(S.RAYS)


func _initialize() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	world.use_baked_shade = false
	world.batch_props = false
	root.add_child(world)
	_bake.call_deferred(world)


func _bake(world: XoriaWorld) -> void:
	var started := Time.get_ticks_msec()
	var bodies := 0
	for land in XoriaLandArt.LANDS:
		bodies += _add_bodies(world.lands.get_node("Land%d" % land) as Node3D)
	print("bodies: ", bodies)
	await physics_frame
	await physics_frame
	_space = root.world_3d.direct_space_state
	# Straight down: only surfaces facing up, solid or leaves.
	_down.collision_mask = SOLID | SOFT
	_down.hit_back_faces = false
	_sky.collision_mask = SOLID | SOFT
	_sky.hit_back_faces = true

	var baked := XoriaBakedShade.new()
	for land in XoriaLandArt.LANDS:
		var node := world.lands.get_node("Land%d" % land) as Node3D
		_bake_land(baked, land, node)
		baked.fingerprints[land] = S.fingerprint(node)
	var err := ResourceSaver.save(baked, S.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("wrote ", S.BAKED, " ", error_string(err), " in ",
		(Time.get_ticks_msec() - started) / 1000.0, " s")
	quit(0 if err == OK else 1)


## Every lit mesh under a land as a still body, solid or soft.
func _add_bodies(node: Node3D) -> int:
	var added := 0
	for found in node.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat and S.is_unlit(mat):
				continue
			var faces := _faces(mi.mesh, i)
			if faces.is_empty():
				continue
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var body := StaticBody3D.new()
			body.collision_layer = SOFT if mat and S.is_soft(mat) else SOLID
			body.collision_mask = 0
			var col := CollisionShape3D.new()
			col.shape = shape
			body.add_child(col)
			root.add_child(body)
			body.global_transform = mi.global_transform
			added += 1
	return added


## One surface's triangles, three points each.
func _faces(mesh: Mesh, surface: int) -> PackedVector3Array:
	if mesh is PrimitiveMesh:  # a sphere, box or the like: one surface
		return mesh.get_faces()
	if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
		return PackedVector3Array()
	var arrays := mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index = arrays[Mesh.ARRAY_INDEX]
	if index == null or (index as PackedInt32Array).is_empty():
		return verts
	var out := PackedVector3Array()
	out.resize(index.size())
	for i in index.size():
		out[i] = verts[index[i]]
	return out


func _bake_land(baked: XoriaBakedShade, land: int, node: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var rect := S.land_rect(land)
	var size := S.image_size(rect)
	var w := size.x
	var h := size.y
	var xf := node.global_transform
	var bands := int(ceil((S.HIGHEST - S.LOWEST) / S.BAND))
	var depths: Array[PackedFloat32Array] = []
	var filled: Array[PackedByteArray] = []
	for b in bands:
		var d := PackedFloat32Array()
		d.resize(w * h)
		var f := PackedByteArray()
		f.resize(w * h)
		depths.append(d)
		filled.append(f)
	var top := S.HIGHEST + 12.0
	for z in h:
		for x in w:
			var p := S.texel_point(rect, x, z)
			var from := xf * Vector3(p.x, top, p.y)
			var to := xf * Vector3(p.x, S.LOWEST - 0.5, p.y)
			for hit_n in 8:  # every surface facing up, from the top down
				_down.from = from
				_down.to = to
				var hit := _space.intersect_ray(_down)
				if hit.is_empty():
					break
				var at: Vector3 = hit.position
				var normal: Vector3 = hit.normal
				from = at + Vector3.DOWN * 0.02
				var local := xf.affine_inverse() * at
				var band := S.band_of(local.y)
				if normal.y < 0.25 or band < 0:
					continue
				# One surface per band and spot: the higher one, which is the
				# one seen from above.
				var i := z * w + x
				if filled[band][i] == 0:
					filled[band][i] = 1
					depths[band][i] = S.depth(_blocked_share(at, normal))
	var kept := []
	for b in bands:
		var soft := S.soften(depths[b], filled[b], w, h)
		var share := S.cover(S.to_image(soft, w, h))
		soft = S.spread(soft, filled[b], w, h, S.SPREAD)
		var image := S.to_image(soft, w, h)
		if share >= S.MIN_COVER:
			kept.append([share, b, image])
	# The bands with the most shade, if there are too many.
	kept.sort_custom(func(a, b): return a[0] > b[0])
	kept = kept.slice(0, S.MAX_BANDS)
	kept.sort_custom(func(a, b): return a[1] < b[1])
	for k in kept:
		var span := S.band_range(k[1])
		baked.add_band(land, span.x, span.y, rect, k[2])
	print("%s: %dx%d, bands %s, %.1f s" % [XoriaLandArt.LANDS[land], w, h,
		str(kept.map(func(k): return "%d (%.0f%%)" % [k[1], k[0] * 100.0])),
		(Time.get_ticks_msec() - t0) / 1000.0])


## The share of the sky over a surface that is blocked nearby.
func _blocked_share(at: Vector3, normal: Vector3) -> float:
	var origin := at + normal * S.LIFT
	var sum := 0.0
	for dir in S.turned(_dirs, normal):
		_sky.from = origin
		_sky.to = origin + dir * S.REACH
		var hit := _space.intersect_ray(_sky)
		if hit.is_empty():
			continue
		var soft := (hit.collider as CollisionObject3D).collision_layer == SOFT
		sum += S.blocked(origin.distance_to(hit.position), soft)
	return sum / _dirs.size()
