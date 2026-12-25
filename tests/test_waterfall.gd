extends GutTest
## The waterfalls (issue #531): each land's flat ribbons become rounded sheets
## of falling water when the land is imported (assets/art/waterfall.gd).

const FALLS := preload("res://assets/art/waterfall.gd")
const FALLING := preload("res://assets/art/falling_water.gdshader")
const ICE := preload("res://assets/art/fall_ice.gdshader")
## Every mesh that pours, by land.
const POURING := {
	"cliff_falls": ["bright_fall", "stream"],
	"jungle_falls": ["mountain"],
	"pirate_cove": ["headland_fall", "sea_fall"],
}


func _mesh(land: String, name: String) -> ArrayMesh:
	var scene := (load("res://assets/art/%s/%s.glb" % [land, land]) as PackedScene).instantiate()
	var mesh := (scene.find_child(name) as MeshInstance3D).mesh as ArrayMesh
	scene.free()
	return mesh


func test_every_fall_pours() -> void:
	for land: String in POURING:
		for name: String in POURING[land]:
			var mesh := _mesh(land, name)
			var surface := FALLS.surface_of(mesh)
			assert_gt(surface, -1, "%s's %s has falling water" % [land, name])
			var look := mesh.surface_get_material(surface) as ShaderMaterial
			assert_eq(look.shader, FALLING)
			assert_not_null(look.get_shader_parameter("patterns"))
			for p: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if not p.is_finite():
					fail_test("%s's %s has a broken point" % [land, name])
					return


## The shadow mesh is made before the falls are rebuilt, so it no longer matches.
func test_no_stale_shadow_mesh() -> void:
	for land: String in POURING:
		for name: String in POURING[land]:
			assert_null(_mesh(land, name).shadow_mesh, "%s's %s" % [land, name])


## Falling water is one see-through layer: a second one over the same pixels,
## or a read of the scene's depth, is what phones pay most for.
func test_it_stays_cheap_on_phones() -> void:
	for path in ["falling_water", "fall_spray", "fall_ice"]:
		var code := (load("res://assets/art/%s.gdshader" % path) as Shader).code
		assert_false(code.contains("hint_depth_texture") or code.contains("hint_screen_texture"), path)
	assert_true(FALLING.code.contains("cull_back"), "the far side of a rounded sheet isn't drawn")
	assert_true(FALLING.code.contains("uniform float fade"), "it fades with the cliff it runs down")


func _straight(height: float) -> FALLS.Ribbon:
	var points: Array[Vector3] = [Vector3(0, height, 0), Vector3(0, height * 0.5, 0.1), Vector3(0, 0, 0.2)]
	return FALLS.ribbon(points, Vector3.RIGHT, 0.6, 0.8)


func _poured(run: FALLS.Ribbon) -> Array:
	var flat := QuadMesh.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat.get_mesh_arrays())
	FALLS.pour(mesh, 0, [run] as Array[FALLS.Ribbon])
	return mesh.surface_get_arrays(0)


func test_water_speeds_up_as_it_falls() -> void:
	var rows := FALLS._flow(_straight(4.0))
	var speeds: Array[float] = []
	for i in range(1, rows.size()):
		speeds.append((rows[i].at as Vector3).distance_to(rows[i - 1].at) / (rows[i].time - rows[i - 1].time))
	for i in range(1, speeds.size()):
		assert_gte(speeds[i], speeds[i - 1] - 0.001)
	assert_gt(speeds[-1], speeds[0] * 2.0, "much faster at the foot than at the lip")
	assert_lte(speeds[-1], FALLS.TOP_SPEED + 0.001)
	assert_gt(float(rows[-1].white), float(rows[0].white), "it whitens on the way down")


func test_the_sheet_faces_out_and_has_a_body() -> void:
	var run := _straight(4.0)
	run.pool = false
	var arrays := _poured(run)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var deepest := -INF
	var nearest := INF
	for i in at.size():
		if absf(at[i].y - 2.0) < 0.15:
			deepest = maxf(deepest, at[i].z)
			nearest = minf(nearest, at[i].z)
	assert_gt(deepest - nearest, 0.05, "rounded across, so it isn't a flat strip from the side")
	for t in range(0, index.size(), 3):
		var a := at[index[t]]
		# Godot's front faces are wound clockwise.
		var face := (at[index[t + 2]] - a).cross(at[index[t + 1]] - a)
		assert_gt(face.dot(normals[index[t]]), 0.0, "drawn from the front")
		if face.dot(normals[index[t]]) <= 0.0:
			return


func test_a_pool_gets_foam_and_open_air_does_not() -> void:
	var run := _straight(3.0)
	var foam := func(arrays: Array) -> int:
		return Array(arrays[Mesh.ARRAY_COLOR]).filter(func(c: Color) -> bool: return c.b > 0.5).size()
	assert_gt(foam.call(_poured(run)), 0)
	run.pool = false
	run.thins_over = 2.0
	var arrays := _poured(run)
	assert_eq(foam.call(arrays), 0)
	var lowest := 0
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in at.size():
		if at[i].y < at[lowest].y:
			lowest = i
	assert_almost_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray)[lowest].a, 0.0, 0.01, "thins away to nothing")


func test_the_snowy_ridges_fall_stays_frozen() -> void:
	var mesh := _mesh("snowy_ridge", "frozen_fall")
	assert_eq((mesh.surface_get_material(0) as ShaderMaterial).shader, ICE)
	assert_gt(mesh.get_aabb().size.y, 3.0)


## A ledge on the way stops the fall for a moment: it lands, throws up drops
## and starts again slower.
func test_a_ledge_breaks_a_fall_and_open_air_does_not() -> void:
	assert_eq(FALLS.landings(_straight(4.0)).size(), 0)
	var points: Array[Vector3] = [Vector3(0, 6, 0), Vector3(0, 4.5, 0.1), Vector3(0, 3, 0.2), Vector3(0, 2.95, 1.0),
			Vector3(0, 1.5, 1.2), Vector3(0, 0, 1.3)]
	var run := FALLS.ribbon(points, Vector3.RIGHT, 0.6, 0.8)
	var hits := FALLS.landings(run)
	assert_gt(hits.size(), 0)
	assert_almost_eq((hits[0].at as Vector3).y, 3.0, 0.3)
	var rows := FALLS._flow(run)
	var before := 0.0
	var after := INF
	for row in rows:
		if row.at.y > 3.1:
			before = maxf(before, row.speed)
		elif row.at.y > 2.9:
			after = minf(after, row.speed)
	assert_lt(after, before * 0.5, "most of its speed is spent on the ledge")


## A fall down the cliff falls' crag and the one off the rim below it are one
## run of water: nothing is missing between them, and nothing runs sideways.
func test_the_crags_falls_run_on_over_the_rim() -> void:
	var island := (load("res://assets/art/island/island.glb") as PackedScene).instantiate()
	var mesh := (island.find_child("spill_water_cliff_falls") as MeshInstance3D).mesh
	var at: PackedVector3Array = mesh.surface_get_arrays(FALLS.surface_of(mesh))[Mesh.ARRAY_VERTEX]
	for angle: float in [33.98, 58.28]:
		var out := Vector3(cos(deg_to_rad(angle)), 0, -sin(deg_to_rad(angle)))
		var side := out.cross(Vector3.UP)
		for step in 24:
			var high := 3.0 - 0.25 * step
			var near := Array(at).filter(func(p: Vector3) -> bool:
				return absf(p.y - high) < 0.45 and absf(p.dot(side)) < 0.25 and p.dot(out) > 20.0)
			assert_gt(near.size(), 0, "water at %.2f m, %.0f degrees round" % [high, angle])
	island.free()
