extends GutTest
## The soft shade baked into the painted lands (XoriaLandShade). The bake in
## assets/art/land_shade.res must match the lands as they stand; if a land's
## art changed, run tools/world/bake_shade.gd.

const WORLD := preload("res://game/world/world.tscn")
const S = preload("res://game/world/land_shade.gd")
const G = preload("res://game/world/board_geometry.gd")


func _world(shaded: bool = true) -> XoriaWorld:
	var world: XoriaWorld = WORLD.instantiate()
	world.use_baked_shade = shaded
	world.batch_props = false
	add_child_autofree(world)
	return world


func _land(world: XoriaWorld, land: int) -> Node3D:
	return world.lands.get_node("Land%d" % land) as Node3D


# --- The bake on disk --------------------------------------------------------

func test_baked_shade_matches_the_lands() -> void:
	assert_true(ResourceLoader.exists(S.BAKED), "baked shade is there")
	var baked := load(S.BAKED) as XoriaBakedShade
	assert_not_null(baked)
	var world := _world(false)
	for land in XoriaLandArt.LANDS:
		assert_eq(baked.fingerprints.get(land, ""), S.fingerprint(_land(world, land)),
			"%s changed since the bake: run tools/world/bake_shade.gd" % XoriaLandArt.LANDS[land])


func test_every_painted_land_has_a_little_shade_and_not_too_many_bands() -> void:
	var baked := load(S.BAKED) as XoriaBakedShade
	for land in XoriaLandArt.LANDS:
		var bands := baked.bands_of(land)
		assert_between(bands.size(), 1, S.MAX_BANDS, XoriaLandArt.LANDS[land])
		for i in bands:
			var size := S.image_size(baked.rects[i])
			assert_eq(baked.images[i].get_size(), size)
			assert_eq(baked.images[i].get_format(), Image.FORMAT_LA8)
			assert_eq(baked.rects[i], S.land_rect(land))
			assert_lt(baked.lows[i], baked.highs[i])


func test_the_ground_of_every_land_is_shaded_somewhere() -> void:
	var baked := load(S.BAKED) as XoriaBakedShade
	var ground := S.band_of(0.0)
	for land in XoriaLandArt.LANDS:
		var found := false
		for i in baked.bands_of(land):
			if baked.lows[i] <= 0.0 and baked.highs[i] >= 0.0 and S.cover(baked.images[i]) > 0.05:
				found = true
		assert_true(found, "%s's ground (band %d)" % [XoriaLandArt.LANDS[land], ground])


# --- In the world ------------------------------------------------------------

func test_the_world_lays_one_decal_per_band_on_each_land() -> void:
	var baked := load(S.BAKED) as XoriaBakedShade
	var world := _world()
	for land in XoriaLandArt.LANDS:
		var decals := _land(world, land).find_children("Shade*", "Decal", false, false)
		assert_eq(decals.size(), baked.bands_of(land).size(), XoriaLandArt.LANDS[land])
		for d: Decal in decals:
			assert_eq(d.cull_mask & S.KEEP_OUT_LAYER, 0, "the shade skips the keep-out layer")
			assert_not_null(d.texture_albedo)
			# Inside the land's rectangle, in the land's own space.
			var rect := S.land_rect(land)
			assert_almost_eq(Vector2(d.position.x, d.position.z), rect.get_center(), Vector2.ONE * 0.001)
			assert_almost_eq(Vector2(d.size.x, d.size.z), rect.size, Vector2.ONE * 0.001)


func test_no_shade_when_switched_off() -> void:
	var world := _world(false)
	assert_eq(world.find_children("Shade*", "Decal", true, false).size(), 0)


func test_the_signals_curtains_and_board_ground_are_kept_out() -> void:
	var world := _world()
	assert_eq((world.board.get_node("Ground") as GeometryInstance3D).layers, S.KEEP_OUT_LAYER)
	for land in XoriaLandArt.LANDS:
		assert_eq((world.lands.get_node("Signals%d" % land) as GeometryInstance3D).layers, S.KEEP_OUT_LAYER)
		assert_eq((world.effects.get_node("Curtain%d" % land) as GeometryInstance3D).layers, S.KEEP_OUT_LAYER)


func test_unlit_parts_of_a_land_are_kept_out_and_lit_ones_kept_in() -> void:
	var node := Node3D.new()
	add_child_autofree(node)
	var lit := MeshInstance3D.new()
	lit.mesh = BoxMesh.new()
	node.add_child(lit)
	var mist := MeshInstance3D.new()
	mist.mesh = QuadMesh.new()
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, blend_mix;\nvoid fragment() { ALBEDO = vec3(1.0); }\n"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mist.material_override = mat
	node.add_child(mist)
	var spray := GPUParticles3D.new()
	var drop := QuadMesh.new()
	drop.material = mat
	spray.draw_pass_1 = drop
	node.add_child(spray)
	var dust := GPUParticles3D.new()
	var speck := QuadMesh.new()
	speck.material = StandardMaterial3D.new()
	dust.draw_pass_1 = speck
	node.add_child(dust)
	S.keep_out(node)
	assert_eq(lit.layers, 1)
	assert_eq(mist.layers, S.KEEP_OUT_LAYER)
	assert_eq(spray.layers, S.KEEP_OUT_LAYER, "unlit particles too")
	assert_eq(dust.layers, 1, "lit ones keep the shade")


func test_a_marks_glow_takes_no_shade() -> void:
	var glow := XoriaMarks.build_glow(1, 0)
	assert_eq(glow.layers, S.KEEP_OUT_LAYER)
	glow.free()


# --- Materials ---------------------------------------------------------------

func test_unlit_and_soft_materials() -> void:
	var flat := StandardMaterial3D.new()
	assert_false(S.is_unlit(flat))
	assert_false(S.is_soft(flat))
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	assert_true(S.is_unlit(flat))
	var leaf := StandardMaterial3D.new()
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	assert_true(S.is_soft(leaf))
	var sway := ShaderMaterial.new()
	sway.shader = load("res://assets/art/land_sway.gdshader")
	assert_false(S.is_unlit(sway))
	assert_false(S.is_soft(sway), "a solid trunk")
	sway.set_shader_parameter("cut", 0.5)
	assert_true(S.is_soft(sway), "a needle card")
	var mist := ShaderMaterial.new()
	mist.shader = load("res://assets/art/mist.gdshader")
	assert_true(S.is_unlit(mist))
	# "unshaded" outside the render_mode line doesn't count.
	var lit := ShaderMaterial.new()
	lit.shader = Shader.new()
	lit.shader.code = "shader_type spatial;\nrender_mode cull_back;\n// not unshaded\nvoid fragment() {}\n"
	assert_false(S.is_unlit(lit))


# --- The maths of the bake ---------------------------------------------------

func test_land_rects_tile_the_board_and_reach_the_rim_at_its_edge() -> void:
	var middle := S.land_rect(4)
	assert_eq(middle, Rect2(-6, -6, 12, 12))
	var corner := S.land_rect(0)
	assert_eq(corner.end, Vector2(6, 6))
	assert_almost_eq(corner.position.x, -(29.0 - 12.0), 0.001, "out to the rim")
	var top := S.land_rect(1)
	assert_eq(top.position.x, -6.0)
	assert_eq(top.end.x, 6.0)
	assert_almost_eq(top.position.y, -17.0, 0.001)
	assert_eq(S.land_rect(8).position, Vector2(-6, -6))
	# Neighbouring lands meet without overlap, in board space.
	for land in 9:
		for other in 9:
			if land == other:
				continue
			var a := S.land_rect(land)
			a.position += Vector2(G.land_center(land).x, G.land_center(land).z)
			var b := S.land_rect(other)
			b.position += Vector2(G.land_center(other).x, G.land_center(other).z)
			assert_false(a.intersection(b).has_area(), "%d and %d" % [land, other])


func test_texels_cover_the_rect() -> void:
	var rect := S.land_rect(4)
	var size := S.image_size(rect)
	assert_eq(size, Vector2i(60, 60))
	assert_almost_eq(S.texel_point(rect, 0, 0), Vector2(-6 + S.TEXEL * 0.5, -6 + S.TEXEL * 0.5), Vector2.ONE * 0.0001)
	assert_lt(S.texel_point(rect, size.x - 1, size.y - 1).x, 6.0)


func test_bands_hold_the_ground_well_inside_and_tile_the_heights() -> void:
	var ground := S.band_of(0.0)
	assert_eq(S.band_of(-0.05), ground, "ground a little low")
	assert_eq(S.band_of(0.3), ground, "ground a little high")
	assert_eq(S.band_of(1.0), ground, "the feet and bodies of what stands on it")
	assert_eq(S.band_of(S.LOWEST - 0.01), -1)
	assert_eq(S.band_of(S.HIGHEST), -1)
	# The boxes meet edge to edge, so no height takes two shades.
	var last := S.band_of(S.HIGHEST - 0.01)
	for b in last + 1:
		var r := S.band_range(b)
		assert_eq(S.band_of(r.x + 0.001), b)
		assert_eq(S.band_of(r.y - 0.001), b)
		if b < last:
			assert_almost_eq(S.band_range(b + 1).x, r.y, 0.0001)


func test_spread_fills_a_band_edge_from_its_neighbours() -> void:
	var w := 4
	var depths := PackedFloat32Array([0.8, 0, 0, 0])
	var filled := PackedByteArray([1, 0, 0, 0])
	var out := S.spread(depths, filled, w, 1, 2)
	assert_almost_eq(out[1], 0.8, 0.0001)
	assert_almost_eq(out[2], 0.8, 0.0001)
	assert_eq(out[3], 0.0, "beyond the spread")
	assert_eq(filled, PackedByteArray([1, 1, 1, 0]))


func test_sky_directions_spread_over_the_sky_and_favour_the_top() -> void:
	var dirs := S.sky_directions(S.RAYS)
	assert_eq(dirs.size(), S.RAYS)
	var mean := Vector3.ZERO
	for d in dirs:
		assert_almost_eq(d.length(), 1.0, 0.0001)
		assert_gt(d.y, 0.0)
		mean += d
	mean /= dirs.size()
	assert_lt(Vector2(mean.x, mean.z).length(), 0.05, "even all round")
	assert_almost_eq(mean.y, 2.0 / 3.0, 0.03, "cosine-weighted")
	assert_eq(S.sky_directions(S.RAYS), dirs, "the same every time")


func test_directions_turn_to_face_a_surface() -> void:
	var dirs := S.sky_directions(16)
	for normal in [Vector3.UP, Vector3.RIGHT, Vector3(0.3, 0.8, -0.5).normalized(), Vector3.DOWN]:
		for d in S.turned(dirs, normal):
			assert_gt(d.dot(normal), 0.0)
			assert_almost_eq(d.length(), 1.0, 0.0001)


func test_near_and_solid_block_more_than_far_and_leafy() -> void:
	assert_eq(S.blocked(0.0, false), 1.0)
	assert_eq(S.blocked(S.REACH, false), 0.0)
	assert_gt(S.blocked(0.5, false), S.blocked(2.0, false))
	assert_almost_eq(S.blocked(0.0, true), S.SOFT_BLOCK, 0.0001)


func test_depth_runs_from_open_to_shaded() -> void:
	assert_eq(S.depth(0.0), 0.0)
	assert_eq(S.depth(1.0), 1.0)
	assert_gt(S.depth(0.5), S.depth(0.25))
	assert_between(S.depth(0.4), 0.0, 1.0)


func test_soften_averages_filled_texels_and_leaves_empty_ones() -> void:
	var w := 3
	var depths := PackedFloat32Array([0, 0, 0, 0, 1, 0, 0, 0, 0])
	var filled := PackedByteArray([1, 1, 1, 1, 1, 1, 1, 1, 0])
	var out := S.soften(depths, filled, w, w)
	assert_almost_eq(out[4], 4.0 / 15.0, 0.0001, "the middle, with one neighbour empty")
	assert_eq(out[8], 0.0, "an empty texel stays empty")
	assert_gt(out[1], 0.0)
	assert_eq(depths[4], 1.0, "the input is left alone")


func test_a_band_image_is_white_with_the_shade_in_its_alpha() -> void:
	var image := S.to_image(PackedFloat32Array([0.0, 0.5, 1.0, 0.0]), 2, 2)
	assert_eq(image.get_format(), Image.FORMAT_LA8)
	assert_eq(image.get_pixel(0, 0), Color(1, 1, 1, 0))
	assert_almost_eq(image.get_pixel(1, 0).a, 0.5, 0.01)
	assert_eq(image.get_pixel(0, 1).a, 1.0)
	assert_almost_eq(S.cover(image), 0.5, 0.0001)


func test_fingerprint_follows_the_meshes() -> void:
	var node := Node3D.new()
	add_child_autofree(node)
	var a := MeshInstance3D.new()
	a.name = "a"
	a.mesh = BoxMesh.new()
	node.add_child(a)
	var first := S.fingerprint(node)
	assert_eq(S.fingerprint(node), first, "the same land, the same print")
	a.position.x = 1.0
	assert_ne(S.fingerprint(node), first, "moved")
	a.position.x = 0.0
	(a.mesh as BoxMesh).subdivide_width = 3
	assert_ne(S.fingerprint(node), first, "reshaped")
	node.position = Vector3(5, 0, 5)
	a.position = Vector3.ZERO
	(a.mesh as BoxMesh).subdivide_width = 0
	assert_eq(S.fingerprint(node), first, "a land moved as a whole keeps its print")
