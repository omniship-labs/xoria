class_name XoriaPropBatch
extends RefCounted
## Draws the many copies of one small prop (a fern, a pebble, a mushroom) in
## a single call. A painted land carries hundreds of separate objects, most of
## them copies of a few meshes, and every object costs the phone a draw call
## (Pine Wood alone has 266). Here the copies of one mesh that share
## their look become one MultiMeshInstance3D, with each copy's place kept, so
## the land looks the same and costs far less.
##
## What is left alone: props tall enough to fade (see XoriaPropFade), anything
## with a name or a job the game looks up (rafts, fields, routes), nodes that
## carry a script, children or their own surface materials, and meshes used
## only once. A swaying plant
## still sways on its own: the sway shader reads each plant's own foot from
## its instance's transform, as it does for a lone mesh.

## Lower than this and a prop never fades (the same line as XoriaPropFade).
const MAX_HEIGHT := XoriaPropFade.MIN_HEIGHT
## Fewer copies than this are left as they are.
const MIN_COPIES := 2
## Groups that may not be batched, by the start of a node's name. The land
## detail (land_detail.gd) leaves them alone too. "telescope": the standing
## stones' night keeper shows it at night and hides it by day, so the land
## detail must not show it again.
const KEEP_NAMES := ["raft_", "field_", "route_", "telescope"]

## The meta key under which a batch node keeps its copies' places (in the
## land's space), in instance order.
const PLACES := &"copy_places"

## How many objects the last batch call replaced, and with how many.
static var last_replaced := 0
static var last_made := 0


## Batches the small copies under a land scene. Returns the number of
## MultiMeshInstance3D nodes made.
static func batch(land_root: Node3D) -> int:
	last_replaced = 0
	last_made = 0
	var groups := {}
	for mi: MeshInstance3D in land_root.find_children("*", "MeshInstance3D", true, false):
		var key = _key(mi, land_root)
		if key == null:
			continue
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	var to_land := land_root.global_transform.affine_inverse()
	var index := 0
	for key in groups:
		var copies: Array = groups[key]
		if copies.size() < MIN_COPIES:
			continue
		var first: MeshInstance3D = copies[0]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = first.mesh
		multi.instance_count = copies.size()
		var places: Array[Transform3D] = []
		for i in copies.size():
			var mi: MeshInstance3D = copies[i]
			var place := to_land * mi.global_transform
			places.append(place)
			multi.set_instance_transform(i, place)
		var node := MultiMeshInstance3D.new()
		node.name = "batch_%d_%s" % [index, String(first.mesh.resource_name if first.mesh.resource_name != "" else "mesh")]
		node.multimesh = multi
		# Kept beside the MultiMesh: a headless run has no renderer to read
		# the places back from.
		node.set_meta(PLACES, places)
		node.cast_shadow = first.cast_shadow
		node.layers = first.layers
		node.material_override = first.material_override
		land_root.add_child(node)
		for mi: MeshInstance3D in copies:
			mi.get_parent().remove_child(mi)
			mi.free()
		index += 1
		last_replaced += copies.size()
		last_made += 1
	return last_made


## What copies must share to be drawn together, or null when this node is
## not one to batch.
static func _key(mi: MeshInstance3D, land_root: Node3D):
	if mi.mesh == null or not mi.visible or mi.get_script() != null:
		return null
	if mi.get_child_count() > 0 or mi.skeleton != NodePath("") or mi.skin != null:
		return null
	if mi.is_in_group(XoriaWorld.MARK_REACTOR_GROUP):
		return null
	var n: Node = mi
	while n != null and n != land_root:
		for prefix in KEEP_NAMES:
			if String(n.name).begins_with(prefix):
				return null
		n = n.get_parent()
	var box := land_root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
	if box.end.y >= MAX_HEIGHT or box.size.x > XoriaPropFade.MAX_WIDTH or box.size.z > XoriaPropFade.MAX_WIDTH:
		return null
	# A MultiMeshInstance3D has no per-surface overrides, so a node with one stays.
	for i in mi.get_surface_override_material_count():
		if mi.get_surface_override_material(i) != null:
			return null
	return [mi.mesh.get_instance_id(), mi.material_override.get_instance_id() if mi.material_override else 0,
		mi.cast_shadow, mi.layers, mi.gi_mode, mi.transparency]


## The places of a batch node's copies, in the land's space.
static func places_of(node: MultiMeshInstance3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.assign(node.get_meta(PLACES, []))
	return out
