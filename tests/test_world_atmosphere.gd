extends GutTest
## The air round the island (atmosphere.gd, sky_dome.gdshader): towering
## clouds in the sky, haze that softens far land on flights, in Explore and
## at the title, low mist on the seams and round the rim, and shafts of light.
## At the play view the fields stay crisp (art bible, Keeping play readable).

const A = preload("res://game/world/atmosphere.gd")
const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")

## The title's resting shot on a wide screen (camera_rig.gd).
const TITLE_EYE := Vector3(-9.0, 7.0, 24.0)
## The snowy ridge's peaks on the north rim, and the land under the title shot.
const NORTH_PEAKS := Vector3(0.0, 8.0, -22.0)
const NEAR_LAND := Vector3(-6.0, 0.0, 14.0)


func test_steep_views_are_the_play_look_and_level_ones_scenic() -> void:
	assert_eq(A.scenic_for_pitch(-30.0), 0.0, "the shallowest play view, and the launch's long lens")
	assert_eq(A.scenic_for_pitch(-60.0), 0.0, "whole-world view")
	assert_eq(A.scenic_for_pitch(-70.0), 0.0, "steepest play view")
	assert_eq(A.scenic_for_pitch(-90.0), 0.0, "straight down")
	assert_eq(A.scenic_for_pitch(-14.0), 1.0, "the title's drone shot")
	assert_eq(A.scenic_for_pitch(0.0), 1.0, "a level drone flight")
	var mid := A.scenic_for_pitch(-23.0)
	assert_between(mid, 0.01, 0.99, "a flight blends between them")


## The camera rig's own play views, on a phone held upright, in a phone's
## browser and on a wide screen: every land gets the play look.
func test_every_lands_real_play_view_is_the_play_look() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	var rig := (load("res://game/camera/camera_rig.tscn") as PackedScene).instantiate() as XoriaCameraRig
	rig.world = world
	add_child_autofree(rig)
	await wait_process_frames(1)
	for land in 9:
		assert_eq(A.scenic_for_pitch(rig.land_pitch(land)), 0.0, "land %d before steepening" % land)
		assert_eq(A.scenic_for_pitch(rig.land_pose(land)["pitch"]), 0.0, "land %d" % land)
	assert_eq(A.scenic_for_pitch(rig.world_pose()["pitch"]), 0.0, "whole world")


## Leaves are a picture times a vertex colour: near-black vertex colours turned
## the pine wood's trees into silhouettes.
func test_the_pine_woods_leaves_keep_their_colour() -> void:
	var land := (load("res://assets/art/pine_wood/pine_wood.glb") as PackedScene).instantiate()
	autofree(land)
	var checked := 0
	for found in land.find_children("*", "MeshInstance3D", true, false):
		var mesh := (found as MeshInstance3D).mesh
		if mesh == null or not String(found.name).begins_with("edge_"):
			continue
		for s in mesh.get_surface_count():
			var colours = mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
			var mat := mesh.surface_get_material(s)
			if colours == null or mat == null or not mat.resource_name.begins_with("tufts"):
				continue
			var sum := 0.0
			for c in colours as PackedColorArray:
				sum += c.get_luminance()
			assert_gt(sum / colours.size(), 0.35, "leaves of %s" % found.name)
			checked += 1
	assert_gt(checked, 0, "found the trees round the edge")


func test_the_play_look_keeps_the_haze_past_the_board() -> void:
	var haze := A.haze_for(40.0, 0.0)
	assert_eq(haze.begin, XoriaWorld.HAZE_BEGIN)
	assert_eq(haze.end, XoriaWorld.HAZE_END)
	# Every corner of the board from the play view is nearer than the haze
	# (tests/test_world_haze.gd has the camera poses); here the plain sum.
	assert_eq(A.haze_at(haze, G.HALF_BOARD * 2.0 + 40.0), 0.0)


func test_scenic_haze_softens_the_far_peaks_and_keeps_their_colour() -> void:
	var haze := A.haze_for(TITLE_EYE.length(), 1.0)
	var far := A.haze_at(haze, TITLE_EYE.distance_to(NORTH_PEAKS))
	var near := A.haze_at(haze, TITLE_EYE.distance_to(NEAR_LAND))
	assert_between(far, 0.001, 0.15, "the snowy peaks stand back a little, never washed out (%.2f)" % far)
	assert_lt(near, 0.001, "the land under the drone stays clear (%.2f)" % near)
	# Seen along the ground the mist is deep, so there is less of it.
	assert_lt(A.MIST_SCENIC, A.MIST_PLAY)


func test_a_far_camera_never_turns_the_island_white() -> void:
	# The launch's first view on a tall phone stands about 340 m back.
	for d in [90.0, 200.0, 340.0]:
		var haze := A.haze_for(d, 1.0)
		var near_edge := A.haze_at(haze, d - XoriaRoundIsland.RADIUS)
		var far_edge := A.haze_at(haze, d + XoriaRoundIsland.RADIUS)
		assert_lt(near_edge, 0.02, "near edge clear %.0f m back" % d)
		assert_lt(far_edge, 0.35, "far edge only lightly hazed %.0f m back (%.2f)" % [d, far_edge])


func test_mist_keeps_off_the_fields_at_the_play_view() -> void:
	# The middle of every land, where its fields are, has none.
	for land in 9:
		var c := G.land_center(land)
		assert_eq(A.mist_mask(Vector2(c.x, c.z), 0.0), 0.0, "land %d" % land)
	# Along the seams between lands, and thick past the board out to the rim.
	assert_gt(A.mist_mask(Vector2(6.0, 0.0), 0.0), 0.5, "on a seam")
	assert_gt(A.mist_mask(Vector2(24.0, 0.0), 0.0), 0.9, "past the board")
	assert_eq(A.mist_mask(Vector2(45.0, 0.0), 0.0), 0.0, "none out in the open sky")


func test_scenic_views_lay_thin_mist_over_the_lands_too() -> void:
	var m := A.mist_mask(Vector2(0.0, 0.0), 1.0)
	assert_between(m, 0.4, 0.7, "a thin bank over the middle land")


func test_the_apps_thin_the_mist_to_match_the_web() -> void:
	assert_eq(A.mist_share(true), 1.0)
	assert_between(A.mist_share(false), 0.3, 0.6)


func test_the_shafts_fade_at_the_play_view_and_at_night() -> void:
	assert_eq(A.shaft_strength(1.0, false, 0.0), 0.0, "none over the play view")
	var day := A.shaft_strength(1.0, false, 1.0)
	var night := A.shaft_strength(1.0, true, 1.0)
	assert_gt(day, 0.0)
	assert_between(night, 0.001, day * 0.5, "moonlight is much fainter")
	assert_eq(A.shaft_strength(0.0, false, 1.0), 0.0, "no light, no shafts")


func test_a_low_sun_still_throws_steep_shafts() -> void:
	# A DirectionalLight3D shines along its -Z: here almost along the ground.
	var forward := Vector3(1.0, -0.05, 0.0).normalized()
	var axis := A.shaft_axis(forward)
	assert_gt(axis.y, 0.0, "up towards the light")
	assert_lt(rad_to_deg(axis.angle_to(Vector3.UP)), A.SHAFT_MAX_LEAN + 0.01)
	assert_lt(axis.x, 0.0, "leaning back towards the sun")
	assert_almost_eq(A.shaft_axis(Vector3.DOWN), Vector3.UP, Vector3.ONE * 0.001)


func test_the_air_takes_no_baked_shade() -> void:
	for phone: bool in [false, true]:
		var air := A.new()
		air.phone = phone
		add_child_autofree(air)
		var parts: Array[Node] = air.find_children("*", "GeometryInstance3D", true, false)
		assert_gt(parts.size(), A.SHAFTS.size())
		for part: GeometryInstance3D in parts:
			assert_eq(part.layers, XoriaLandShade.KEEP_OUT_LAYER, part.name)


func test_the_world_builds_its_atmosphere() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	assert_not_null(world.atmosphere)
	assert_not_null(world.atmosphere.get_node_or_null("GroundMist"))
	assert_eq(world.atmosphere.shafts.size(), A.SHAFTS.size())
	var env := (world.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_eq(world.atmosphere.env, env)
	var sky := env.sky.sky_material as ShaderMaterial
	assert_not_null(sky, "a painted sky with clouds")
	assert_eq(sky.shader.resource_path, "res://game/world/sky_dome.gdshader")
	assert_eq(world.atmosphere.sky_mat, sky)


func test_the_sky_follows_the_light() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(1)
	var sky := world.atmosphere.sky_mat
	world.set_night(true)
	assert_eq(sky.get_shader_parameter("sky_top"), XoriaWorld.NIGHT.sky_top)
	assert_eq(sky.get_shader_parameter("cloud_lit"), XoriaWorld.NIGHT.cloud)
	world.set_night(false)
	assert_eq(sky.get_shader_parameter("sky_top"), XoriaWorld.MORNING.sky_top)


func test_the_haze_follows_the_camera() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.make_current()
	var env := world.atmosphere.env
	# The play view over the middle land.
	cam.global_transform = Transform3D(M.pose_basis(-34.0), M.pose_position(Vector3.ZERO, 30.0, -34.0))
	world.atmosphere.follow_camera(cam)
	assert_eq(env.fog_depth_begin, XoriaWorld.HAZE_BEGIN, "crisp at the play view")
	assert_eq(world.atmosphere.scenic, 0.0)
	# A drone low over the south edge, looking north.
	cam.global_transform = Transform3D(M.pose_basis(-8.0), Vector3(0, 3, 20))
	world.atmosphere.follow_camera(cam)
	assert_eq(world.atmosphere.scenic, 1.0)
	assert_lt(env.fog_depth_begin, XoriaWorld.HAZE_BEGIN * 0.5, "the haze comes in on a flight")
	assert_eq(world.atmosphere.mist_mat.get_shader_parameter("scenic"), 1.0)


func test_reduced_motion_holds_the_air_still() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(1)
	world.set_reduced_motion(true)
	assert_true(world.atmosphere.still)
	var before: float = world.atmosphere.mist_mat.get_shader_parameter("clock")
	await wait_process_frames(3)
	assert_eq(world.atmosphere.mist_mat.get_shader_parameter("clock"), before)


func test_small_gpus_take_fewer_steps_through_the_mist() -> void:
	assert_lt(A.MIST_STEPS_SMALL, A.MIST_STEPS)
	var code: String = (load("res://game/world/sky_dome.gdshader") as Shader).code
	var lite := code.find("#if CURRENT_RENDERER == RENDERER_COMPATIBILITY || CURRENT_RENDERER == RENDERER_MOBILE")
	assert_gt(lite, -1, "the web and the phones draw the sky with fewer octaves")
	assert_gt(code.find("AT_CUBEMAP_PASS"), -1, "reflections leave the clouds out")


## Reading the picture's depth makes a phone's graphics chip draw it in two
## goes, which cost more than anything else in the performance check (issue #71).
func test_a_phones_air_never_reads_the_pictures_depth() -> void:
	var air := A.new()
	air.phone = true
	add_child_autofree(air)
	var shaders: Array[Shader] = [(air.mist.material_override as ShaderMaterial).shader]
	assert_eq((air.land_mist.material_override as ShaderMaterial).shader, shaders[0])
	for shaft: MeshInstance3D in air.shafts:
		var shader := (shaft.material_override as ShaderMaterial).shader
		if shader not in shaders:
			shaders.append(shader)
	assert_eq(shaders.size(), 2, "the mist and the shafts")
	for shader in shaders:
		assert_true(shader.code.contains("#define NO_DEPTH") or not shader.code.contains("depth_tex"),
			shader.resource_path)
	var shared := FileAccess.get_file_as_string("res://game/world/light_shafts.gdshaderinc")
	assert_lt(shared.find("#ifndef NO_DEPTH"), shared.find("hint_depth_texture"))
	assert_false(FileAccess.get_file_as_string("res://game/world/ground_mist.gdshaderinc").contains("depth_tex"))


func test_a_phones_sheets_cover_the_seams_and_the_rim_and_leave_the_rest_for_scenic_views() -> void:
	var play := A.sheet_mesh(false).get_faces()
	var over_lands := A.sheet_mesh(true).get_faces()
	assert_gt(play.size(), 0)
	assert_gt(over_lands.size(), 0)
	assert_false(_covers(play, Vector2(0.9, 0.5)), "the middle of a land stays clear of sheets in play")
	assert_true(_covers(over_lands, Vector2(0.9, 0.5)))
	for spot: Vector2 in [Vector2(6.1, 0.7), Vector2(-0.7, 17.9), Vector2(24.1, 0.7)]:
		assert_gt(A.mist_mask(spot, 0.0), 0.0)
		assert_true(_covers(play, spot), str(spot))
		assert_false(_covers(over_lands, spot), "no spot has both")


func test_a_phones_sheets_hold_as_much_mist_as_the_layer() -> void:
	var total := 0.0
	var low := A.MIST_GROUND
	for sheet: Array in A.SHEETS:
		assert_between(sheet[0], low, sheet[1], "each lies inside its share")
		total += A.mist_between(low, sheet[1])
		low = sheet[1]
	assert_almost_eq(total, A.mist_between(A.MIST_GROUND, INF), 0.0001)


func test_a_phones_sheets_over_the_lands_show_only_in_scenic_views() -> void:
	var air := A.new()
	air.phone = true
	add_child_autofree(air)
	air.scenic = 0.0
	air._push_light()
	assert_true(air.mist.visible)
	assert_false(air.land_mist.visible)
	air.scenic = 1.0
	air._push_light()
	assert_true(air.land_mist.visible)


func _covers(faces: PackedVector3Array, spot: Vector2) -> bool:
	for i in range(0, faces.size(), 3):
		if Geometry2D.point_is_inside_triangle(spot, Vector2(faces[i].x, faces[i].z),
				Vector2(faces[i + 1].x, faces[i + 1].z), Vector2(faces[i + 2].x, faces[i + 2].z)):
			return true
	return false


func test_added_light_in_the_sky_takes_no_haze() -> void:
	# The haze on added light fills the whole quad with its colour.
	for path in ["res://game/world/light_shafts.gdshader", "res://assets/art/rainbow.gdshader"]:
		var code: String = (load(path) as Shader).code
		assert_gt(code.find("fog_disabled"), -1, path)


## Setting anything on the sky's material makes the engine rebuild the sky's
## reflections over the next several frames, which showed as a stutter once a
## second while the clouds drifted.
func test_the_drifting_clouds_leave_the_skys_material_alone() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	var changes := [0]
	world.atmosphere.sky_mat.changed.connect(func() -> void: changes[0] += 1)
	var before := world.atmosphere._drift
	for i in 30:
		world.atmosphere._process(0.1)
	assert_gt(world.atmosphere._drift, before, "the clouds do drift")
	assert_eq(changes[0], 0)
	assert_false(world.atmosphere.sky_mat.shader.code.contains("uniform float drift"),
		"the drift is a global uniform")
	assert_true(ProjectSettings.has_setting("shader_globals/xoria_sky_drift"))
	assert_false("sky_mat.set_shader_parameter" in FileAccess.get_file_as_string("res://game/world/atmosphere.gd"))


func _clock(elevation: float, azimuth: float) -> XoriaSkyClock:
	var sky := XoriaSkyClock.new()
	sky.sun_elevation = elevation
	sky.sun_azimuth = azimuth
	return sky


func test_the_light_waits_until_the_sun_has_moved_enough_to_matter() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	var sun := world.get_node("Sun") as DirectionalLight3D
	world.set_sky(_clock(40.0, 150.0))
	var first := sun.rotation_degrees
	world.set_sky(_clock(40.004, 150.004))
	assert_eq(sun.rotation_degrees, first, "one second later: nothing to redraw")
	world.set_sky(_clock(40.2, 150.2))
	assert_ne(sun.rotation_degrees, first, "a minute later: the light follows")
	# Back from the Dark theme, the same sky lights the world again.
	world.set_night(true)
	world.set_sky(_clock(40.2, 150.2))
	assert_false(world.night)
	assert_almost_eq(sun.rotation_degrees.x, -40.2, 0.01)
