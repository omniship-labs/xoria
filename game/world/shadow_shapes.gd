class_name XoriaShadowShapes
extends Resource
## Simple shapes that throw the lands' sun shadows on a phone (issue #71).
##
## A shadow only needs an outline, and a phone's shadow map is coarse: one of
## its pixels covers a hand's width or more. So each land has one plain shape,
## joined from its still, solid props and simplified to within ERROR. The
## shape is never seen itself; it casts, and the props it stands for stop.
## That is one draw in place of dozens, with a fraction of the triangles.
##
## The shapes stand still, so the shadows of solid trees no longer sway.
## Props that move, swing on ropes or have cut-out leaves keep casting their
## own shadows. tools/world/bake_shadows.gd works the shapes out;
## tests/test_shadow_shapes.gd fails when a land's art has changed since.

const BAKED := "res://assets/art/land_shadows.res"
## The name of the node that casts for a land.
const NODE := "ShadowShape"
## How far, in metres, a shape's outline may stray from the props'.
const ERROR := 0.06
## Corners in the same cube of this many metres are joined into one.
const CLUMP := 0.15
## The same for leaves, which are many small points in one soft shadow.
const LEAF_CLUMP := 0.3
## Props the game moves or animates, by the start of their names.
const MOVES: Array[String] = ["raft", "sheep", "mill_sails", "deer", "jay", "buggy"]
## Shaders that leave a solid prop where it stands, or bend it only a little.
const STILL: Array[String] = ["painted", "ground_wind", "heath_ground", "land_sway", "jungle_sway",
		"cliff_rock"]

## Each land's shape in the land's own space, by land.
@export var shapes: Array[ArrayMesh] = []
## What each shape was made from (fingerprint), by land.
@export var fingerprints := PackedInt64Array()
## The middle of the props each shape was made from, by land, so the test sees
## a prop that only moved.
@export var middles := PackedVector3Array()


## Puts a land's shape in and stops the props it stands for casting. Does
## nothing if the land no longer matches: its props then cast as before.
## Returns how many nodes stopped.
func apply(land: int, land_root: Node3D) -> int:
	if land >= shapes.size() or shapes[land] == null:
		return 0
	var props := covered(land_root)
	if fingerprint(props) != fingerprints[land]:
		push_warning("land %d's shadow shape is out of date: run tools/world/bake_shadows.gd" % land)
		return 0
	for g in props:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var caster := MeshInstance3D.new()
	caster.name = NODE
	caster.mesh = shapes[land]
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	land_root.add_child(caster)
	return props.size()


## The props under a land that a shape can stand for: those that still cast a
## shadow (XoriaPhoneTier.trim_shadows runs first), stay put and are solid.
static func covered(land_root: Node3D) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for g: GeometryInstance3D in land_root.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or not g.visible \
				or g.get_script() != null or _moves(g, land_root):
			continue
		var mesh := mesh_of(g)
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var solid := true
		for s in mesh.get_surface_count():
			solid = solid and _is_solid(_material(g, mesh, s))
		if solid:
			out.append(g)
	return out


## The mesh a node draws, if it draws one.
static func mesh_of(g: GeometryInstance3D) -> Mesh:
	if g is MeshInstance3D:
		return (g as MeshInstance3D).mesh
	if g is MultiMeshInstance3D and g.has_meta(XoriaPropBatch.PLACES):
		return (g as MultiMeshInstance3D).multimesh.mesh
	return null


## Where a node's mesh stands in the land, once for each copy.
static func places_of(g: GeometryInstance3D, land_root: Node3D) -> Array[Transform3D]:
	var here := land_root.global_transform.affine_inverse() * g.global_transform
	var out: Array[Transform3D] = [here]
	if g is MultiMeshInstance3D:
		out.assign(XoriaPropBatch.places_of(g).map(func(at: Transform3D) -> Transform3D: return here * at))
	return out


## A number that changes when the props do: how many there are, with how many
## corners and copies. Whole numbers only, so every device works out the same.
static func fingerprint(props: Array[GeometryInstance3D]) -> int:
	var parts := []
	for g in props:
		var mesh := mesh_of(g)
		var corners := 0
		for s in mesh.get_surface_count():
			corners += (mesh as ArrayMesh).surface_get_array_index_len(s) if mesh is ArrayMesh else 1
		var copies := XoriaPropBatch.places_of(g).size() if g is MultiMeshInstance3D else 1
		parts.append(Vector2i(corners, copies))
	parts.sort()
	return hash(parts)


## The mean of the middles of all these props and their copies.
static func middle(props: Array[GeometryInstance3D], land_root: Node3D) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for g in props:
		for at in places_of(g, land_root):
			sum += at * mesh_of(g).get_aabb().get_center()
			count += 1
	return sum / maxi(count, 1)


## How coarse a prop's shape may be.
static func clump_of(g: GeometryInstance3D) -> float:
	var mesh := mesh_of(g)
	for s in mesh.get_surface_count():
		var mat := _material(g, mesh, s) as ShaderMaterial
		if mat and mat.shader.resource_path.contains("_sway"):
			return LEAF_CLUMP
	return CLUMP


static func _moves(g: Node, land_root: Node) -> bool:
	var node := g
	while node != null and node != land_root:
		for start in MOVES:
			if String(node.name).begins_with(start) or String(node.name).begins_with("p__" + start):
				return true
		node = node.get_parent()
	return false


static func _material(g: GeometryInstance3D, mesh: Mesh, surface: int) -> Material:
	if g.material_override != null:
		return g.material_override
	if g is MeshInstance3D:
		return (g as MeshInstance3D).get_active_material(surface)
	return mesh.surface_get_material(surface)


static func _is_solid(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	if mat is ShaderMaterial:
		var shader := (mat as ShaderMaterial).shader
		var cut: Variant = (mat as ShaderMaterial).get_shader_parameter("cut")
		return shader.resource_path.get_file().get_basename() in STILL and (cut == null or float(cut) == 0.0)
	return mat == null
