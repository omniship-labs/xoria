extends GutTest
## The simple shapes that throw the lands' shadows on a phone (issue #71).

const WORLD := preload("res://game/world/world.tscn")

var _plain: XoriaWorld
var _phone: XoriaWorld


func before_all() -> void:
	_plain = _world(true, false)
	_phone = _world(true, true)


func after_all() -> void:
	_plain.free()
	_phone.free()


func _world(light: bool, shapes: bool) -> XoriaWorld:
	var world: XoriaWorld = WORLD.instantiate()
	world.light_shadows = light
	world.use_shadow_shapes = shapes
	add_child(world)
	return world


func _land(world: XoriaWorld, land: int) -> Node3D:
	return world.lands.get_node("Land%d" % land) as Node3D


func test_shapes_match_the_lands() -> void:
	var baked := load(XoriaShadowShapes.BAKED) as XoriaShadowShapes
	for land: int in XoriaLandArt.LANDS:
		var node := _land(_plain, land)
		var props := XoriaShadowShapes.covered(node)
		var old := "%s's shadow shape is out of date: run tools/world/bake_shadows.gd" % XoriaLandArt.LANDS[land]
		assert_eq(XoriaShadowShapes.fingerprint(props), baked.fingerprints[land], old)
		assert_almost_eq(XoriaShadowShapes.middle(props, node), baked.middles[land], Vector3.ONE * 0.001, old)


func test_one_light_shape_casts_for_each_land() -> void:
	for land: int in XoriaLandArt.LANDS:
		var props := XoriaShadowShapes.covered(_land(_plain, land))
		var full := 0
		for g in props:
			full += XoriaShadowShapes.mesh_of(g).get_faces().size() / 3 \
				* XoriaShadowShapes.places_of(g, _land(_plain, land)).size()
		var node := _land(_phone, land)
		var caster := node.get_node(XoriaShadowShapes.NODE) as MeshInstance3D
		assert_eq(caster.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "never seen itself")
		assert_lt(caster.mesh.get_faces().size() / 3, full * 2 / 3, "%s is lighter" % XoriaLandArt.LANDS[land])
		assert_eq(XoriaShadowShapes.covered(node).size(), 0, "nothing casts twice")
		# A shape reaches as far as its props, give or take a clump.
		var box := AABB()
		for g in props:
			for at in XoriaShadowShapes.places_of(g, _land(_plain, land)):
				var part: AABB = at * XoriaShadowShapes.mesh_of(g).get_aabb()
				box = part if box.size == Vector3.ZERO else box.merge(part)
		var reach := caster.mesh.get_aabb()
		assert_true(box.grow(0.05).encloses(reach), "%s stays inside its props" % XoriaLandArt.LANDS[land])
		assert_almost_eq(reach.end.y, box.end.y, 0.35, "%s is as tall" % XoriaLandArt.LANDS[land])


func test_moving_and_cut_out_props_keep_their_own_shadows() -> void:
	for path in ["Land3/buggy", "Land0/deer_0", "Land0/old_pine"]:
		var g := _phone.lands.get_node(path) as GeometryInstance3D
		assert_eq(g.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, path)


func test_a_desktop_has_none() -> void:
	var world := _world(false, true)
	for land: int in XoriaLandArt.LANDS:
		assert_null(_land(world, land).get_node_or_null(XoriaShadowShapes.NODE))
	world.free()


func test_a_changed_land_keeps_its_own_shadows() -> void:
	var shapes := XoriaShadowShapes.new()
	shapes.shapes.append(ArrayMesh.new())
	shapes.fingerprints.append(1)
	var land := Node3D.new()
	var rock := MeshInstance3D.new()
	rock.mesh = BoxMesh.new()
	land.add_child(rock)
	add_child_autofree(land)
	assert_eq(shapes.apply(0, land), 0)
	assert_eq(rock.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
