class_name XoriaMarkRehearsal
extends Node3D
## Draws every mark and all it brings with it once, before anyone plays: the
## dust, the ring of light, the halo, each land's own reaction (petals,
## butterflies, fireflies) and the lights of a won land. The graphics driver
## prepares a look the first time it is drawn, and that held the first mark on
## a land up for a moment (issue #71). It happens behind the launch screen,
## which hides it.
##
## The lands themselves are drawn in full for the same moment: what is too small
## to see from the title or outside its view, and the weather, which would otherwise be prepared as
## the camera first comes down to each land.
##
## What was prepared is thrown away with the last material that uses it, so
## the materials are kept.

const R = preload("res://core/rules.gd")

## How far in front of the camera it all happens, in metres.
const DISTANCE := 12.0

## Frames it has to be drawn for. Particles seen in one frame are only moved in
## the next, and what moves them (slow to prepare where it swirls: seconds in a
## phone's browser) is prepared then.
const FRAMES := 3
## A margin that has a part of the world drawn wherever the camera looks, in
## metres (the most the engine takes).
const ANYWHERE := 16384.0

## The picture is drawn this small meanwhile: what is prepared is the same, and
## nobody sees it.
const SCALE := 0.25

## The materials rehearsed, kept for as long as the game runs.
static var kept: Array[Material] = []

## What the lands threw up, which sits under them and not here.
var _reactions: Array[Node] = []
## How far away each part of the world is still drawn and how far outside the
## view, to put back.
var _reach := {}
## The weather started for it, to stop again.
var _weather: Array[GPUParticles3D] = []
var _viewport: Viewport
var _scale := 1.0


## Whether this has been done since the game started.
static func is_done() -> bool:
	return not kept.is_empty()


## Puts it all in front of the camera, reading the marks that are not in memory
## yet. Free this node once FRAMES frames are drawn.
func start(world: XoriaWorld, camera: Camera3D) -> void:
	name = "MarkRehearsal"
	world.effects.add_child(self)
	_viewport = camera.get_viewport()
	_scale = _viewport.scaling_3d_scale
	_viewport.scaling_3d_scale = SCALE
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
	for part: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if is_ancestor_of(part):
			continue
		_reach[part] = Vector2(part.visibility_range_end, part.extra_cull_margin)
		part.visibility_range_end = 0.0
		part.extra_cull_margin = ANYWHERE
		if XoriaLandWeather.is_weather(part) and not (part as GPUParticles3D).emitting:
			_weather.append(part)
			(part as GPUParticles3D).emitting = true


func _exit_tree() -> void:
	if _viewport and _viewport.scaling_3d_scale == SCALE:  # a turned phone has set it afresh
		_viewport.scaling_3d_scale = _scale
	for part: Variant in _reach:
		if is_instance_valid(part):
			part.visibility_range_end = _reach[part].x
			part.extra_cull_margin = _reach[part].y
	for weather: Variant in _weather:
		if is_instance_valid(weather):
			weather.emitting = false
			weather.restart()
			weather.emitting = false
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
