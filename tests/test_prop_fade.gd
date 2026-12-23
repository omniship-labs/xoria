extends GutTest
## Props in the way of the fields in play fade (issue #188).

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")
const WORLD := preload("res://game/world/world.tscn")
const PITCH := -60.0


## A thin pole of points from the ground up to a height, at x, z.
func _pole(x: float, z: float, height: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 12:
		var y := height * i / 11.0
		for d in [Vector3(-0.3, 0, 0), Vector3(0.3, 0, 0), Vector3(0, 0, 0.3)]:
			out.append(Vector3(x, y, z) + d)
	return out


func _hides(points: PackedVector3Array) -> bool:
	var eye := M.pose_position(Vector3(0, 0, 3), 22.0, PITCH)
	var centres: Array[Vector3] = [Vector3.ZERO]
	return XoriaPropFade.hides(points, centres, eye, M.pose_basis(PITCH))


func test_a_tall_pole_just_south_of_a_field_hides_it() -> void:
	# The camera looks north and down, so a pole in front stands over the field.
	assert_true(_hides(_pole(0.0, 2.2, 6.0)))


func test_a_pole_north_of_a_field_does_not_hide_it() -> void:
	assert_false(_hides(_pole(0.0, -2.6, 6.0)))


func test_a_pole_off_to_the_side_does_not_hide_it() -> void:
	assert_false(_hides(_pole(3.0, 0.0, 6.0)))


func test_a_short_stump_in_front_does_not_hide_it() -> void:
	assert_false(_hides(_pole(0.0, 2.2, 0.4)))


func test_the_old_pine_fades_in_its_lands_play_view_and_comes_back() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = preload("res://game/camera/camera_rig.tscn").instantiate()
	rig.world = world
	add_child_autofree(rig)
	# From the play view's slant, whatever stands in front of a field fades.
	world.fade_props_for(0, rig.land_pose(0), true)
	assert_gt(world.faded_props().size(), 0, "something tall stands in front of a field")
	world.clear_prop_fade(true)
	# From the steeper 30 degree slant, that is the Old Pine.
	rig.play_pitch = -60.0
	world.fade_props_for(0, rig.land_pose(0), true)
	var names := world.faded_props().map(func(n: Node) -> String: return String(n.name))
	assert_has(names, "old_pine", "the Old Pine stands in front of two fields")
	assert_does_not_have(names, "painters_camp", "low props never fade")
	world.clear_prop_fade(true)
	assert_eq(world.faded_props().size(), 0)


## The fade is a plain material uniform: a faded prop dithers through its own
## copy of the material and goes back to the shared one, so the lands' many
## props take no slots in the instance uniform buffer browsers cap at 4096.
func test_a_faded_plant_fades_through_its_own_material_and_gives_it_back() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = preload("res://game/camera/camera_rig.tscn").instantiate()
	rig.world = world
	add_child_autofree(rig)
	# The steeper slant, where the Old Pine stands in front of two fields.
	rig.play_pitch = -60.0
	world.fade_props_for(0, rig.land_pose(0), true)
	var swapped := 0
	for n in world.faded_props():
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		for i in mi.mesh.get_surface_count():
			var own := mi.get_surface_override_material(i) as ShaderMaterial
			if own:
				swapped += 1
				assert_gt(float(own.get_shader_parameter("fade")), 0.0, "the copy carries the fade")
				assert_ne(own, mi.mesh.surface_get_material(i), "not the material the land shares")
	assert_gt(swapped, 0, "a swaying plant in the way got its own material")
	var faded := world.faded_props()
	world.clear_prop_fade(true)
	for n in faded:
		var mi := n as MeshInstance3D
		if mi:
			for i in mi.mesh.get_surface_count():
				assert_null(mi.get_surface_override_material(i), "solid again on the shared material")


func test_nothing_on_a_land_fades_in_another_lands_far_view() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = preload("res://game/camera/camera_rig.tscn").instantiate()
	rig.world = world
	add_child_autofree(rig)
	world.fade_props_for(8, rig.land_pose(8), true)
	var land8 := world.lands.get_node("Land8")
	for prop: Node in world.faded_props():
		assert_true(land8.is_ancestor_of(prop), "%s is far from the bottom-right land" % prop.name)


func test_fields_are_tested_where_their_markers_are() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var centres := world.field_centres(0)
	assert_eq(centres.size(), 9)
	for f in 9:
		assert_lt(centres[f].distance_to(G.field_center(R.move_of(0, f))), 0.05)


## in_the_way rules props out by their box first; it must agree with the full
## test of every prop's points, on every land.
func test_the_quick_box_test_never_changes_which_props_fade() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = preload("res://game/camera/camera_rig.tscn").instantiate()
	rig.world = world
	add_child_autofree(rig)
	var hidden := 0
	for land in 9:
		var pose := rig.land_pose(land)
		var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
		var basis := M.pose_basis(pose["pitch"])
		var centres := world.field_centres(land)
		var found := world.prop_fade.in_the_way(centres, pose)
		for prop in world.prop_fade.props:
			var c: Vector3 = prop["centre"]
			if Vector2(c.x - pose["target"].x, c.z - pose["target"].z).length() > 16.0:
				continue
			var full := XoriaPropFade.hides(prop["points"], centres, eye, basis)
			hidden += int(full)
			assert_eq(found.has(prop["node"]), full, "land %d %s" % [land, prop["node"].name])
	assert_gt(hidden, 0, "some props do hide a field")
