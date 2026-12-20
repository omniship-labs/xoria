class_name XoriaPaintedMaterial
extends RefCounted
## The shared painted material (Technical design, The painted look). A land's
## plain surfaces (logs, stones, walls, roofs, rocks) come from their art as
## the engine's plain material, lit the engine's way. This puts the painted
## material (assets/art/painted.gdshader) in their place, so they take the
## painted light ramp with cool shadows (assets/art/painted_light.gdshaderinc)
## like the lands' plants and grounds, which include it in their own shaders.
##
## Only plain, solid, lit surfaces change. Anything glowing, see-through,
## unshaded, double-sided, metallic or normal-mapped keeps its own material,
## since the painted one doesn't draw those.

const SHADER := preload("res://assets/art/painted.gdshader")

## Painted copies, by the plain material they stand in for, so a material
## shared by many meshes stays one material (one draw state, and only one
## shader for the browser to build).
static var _painted := {}


## Swaps the plain materials of every mesh at or under root. The swap is made
## on the meshes themselves, the way the lands' import scripts set their
## shaders, so the props' fade (world.gd) finds them as it finds the others.
static func apply(root: Node) -> void:
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for node: MeshInstance3D in meshes:
		if node.material_override != null:
			node.material_override = painted(node.material_override)
			continue
		var mesh := node.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var own := node.get_surface_override_material(i)
			if own != null:
				var painted_own := painted(own)
				if painted_own != own:
					node.set_surface_override_material(i, painted_own)
				continue
			var from := mesh.surface_get_material(i)
			var to := painted(from)
			if to != from:
				mesh.surface_set_material(i, to)


## The painted stand-in for a material, or the material itself when it isn't
## a plain one.
static func painted(from: Material) -> Material:
	if not can_paint(from):
		return from
	if _painted.has(from):
		return _painted[from]
	var plain := from as StandardMaterial3D
	var to := ShaderMaterial.new()
	to.resource_name = plain.resource_name
	to.shader = SHADER
	to.set_shader_parameter("textured", plain.albedo_texture != null)
	to.set_shader_parameter("albedo", plain.albedo_texture)
	to.set_shader_parameter("albedo_colour", plain.albedo_color)
	to.set_shader_parameter("vertex_colour", plain.vertex_color_use_as_albedo)
	to.set_shader_parameter("uv_scale", plain.uv1_scale)
	to.set_shader_parameter("uv_offset", plain.uv1_offset)
	if plain.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		to.set_shader_parameter("cut", plain.alpha_scissor_threshold)
	to.render_priority = plain.render_priority
	_painted[from] = to
	return to


## Whether the painted material can draw this one: a plain, solid (or cut
## out), lit, one-sided surface.
static func can_paint(m: Material) -> bool:
	var plain := m as StandardMaterial3D
	if plain == null:
		return false
	return plain.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and plain.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED,
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR] \
		and plain.cull_mode == BaseMaterial3D.CULL_BACK \
		and not plain.emission_enabled \
		and not plain.normal_enabled \
		and plain.metallic == 0.0 \
		and plain.blend_mode == BaseMaterial3D.BLEND_MODE_MIX \
		and plain.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
		and not plain.vertex_color_is_srgb \
		and plain.next_pass == null
