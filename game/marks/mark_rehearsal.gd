class_name XoriaMarkRehearsal
extends Node3D
## Draws every mark and all it brings with it once, before anyone plays: the
## dust, the ring of light, the halo, each land's own reaction (petals,
## butterflies, fireflies) and the lights of a won land. The graphics driver
## prepares a look the first time it is drawn, and that held the first mark on
## a land up for a moment (issue #71). It happens behind the launch screen,
## which hides it.
##
## What was prepared is thrown away with the last material that uses it, so
## the materials are kept.

const R = preload("res://core/rules.gd")

## How far in front of the camera it all happens, in metres.
const DISTANCE := 12.0

## The materials rehearsed, kept for as long as the game runs.
static var kept: Array[Material] = []

## What the lands threw up, which sits under them and not here.
var _reactions: Array[Node] = []


## Whether this has been done since the game started.
static func is_done() -> bool:
	return not kept.is_empty()


## Puts it all in front of the camera, reading the marks that are not in memory
## yet. Free this node once a frame is drawn.
func start(world: XoriaWorld, camera: Camera3D) -> void:
	name = "MarkRehearsal"
	world.effects.add_child(self)
	var spot := camera.global_transform.translated_local(Vector3.FORWARD * DISTANCE)
	global_transform = Transform3D(global_basis, spot.origin)
	for player: int in [R.CROSS, R.RING]:
		var mark := Node3D.new()
		mark.set_meta("player", player)
		add_child(mark)
		XoriaMarks.throw_dust(mark)
		XoriaMarks.ring_of_light(mark)
		for land in 9:
			mark.add_child(XoriaMarks.build_glow(player, land))
	for light in XoriaLandResults.rehearse_lights():
		add_child(light)
	for land in 9:
		for look in XoriaLandArt.every_look(land):
			add_child(look)
		for reaction in world.rehearse_reactions(land, spot.origin):
			_reactions.append(reaction)
			_keep(reaction)
	for child in find_children("*", "GeometryInstance3D", true, false):
		_keep(child)


func _exit_tree() -> void:
	for reaction in _reactions:
		if is_instance_valid(reaction):
			reaction.queue_free()


static func _keep(node: Node) -> void:
	for material in materials_of(node):
		if material not in kept:
			kept.append(material)


## Every material a node draws or moves its particles with.
static func materials_of(node: Node) -> Array[Material]:
	var found: Array[Material] = []
	if node is GeometryInstance3D:
		found.append(node.material_override)
	if node is GPUParticles3D:
		found.append(node.process_material)
		for i in node.draw_passes:
			found.append_array(_of_mesh(node.get_draw_pass_mesh(i)))
	elif node is CPUParticles3D or node is MeshInstance3D:
		found.append_array(_of_mesh(node.mesh))
	return found.filter(func(material: Material) -> bool: return material != null)


static func _of_mesh(mesh: Mesh) -> Array[Material]:
	var out: Array[Material] = []
	if mesh:
		for i in mesh.get_surface_count():
			out.append(mesh.surface_get_material(i))
	return out
