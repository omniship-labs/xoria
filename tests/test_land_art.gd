extends GutTest
## Painted lands (issue #82): each one listed loads with its fields in place,
## and its own marks are used on it.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const WORLD := preload("res://game/world/world.tscn")


## Fields may sit anywhere in their land (issue #185), but each stays inside
## the land's square and nearer its own spot on the grid than any other, so
## the fields keep their order for the keyboard and the rules.
func test_painted_lands_have_their_fields_in_place() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	for land in XoriaLandArt.LANDS:
		var node := world.lands.get_node("Land%d" % land) as Node3D
		var middle := G.land_center(land)
		for field in 9:
			assert_not_null(node.find_child("field_%d" % field, true, false), "field_%d" % field)
			var at := world.fields.center(R.move_of(land, field))
			assert_lt(absf(at.x - middle.x), G.LAND_SIZE / 2.0, "inside the land")
			assert_lt(absf(at.z - middle.z), G.LAND_SIZE / 2.0, "inside the land")
			var own := _flat(at).distance_to(_flat(G.field_center(R.move_of(land, field))))
			for other in 9:
				if other != field:
					var d := _flat(at).distance_to(_flat(G.field_center(R.move_of(land, other))))
					assert_lt(own, d, "land %d field %d nearest its own spot" % [land, field])


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## The village green's Bell Mill stands in the corner by cliff falls, whose rock
## once cut through its roof and walls: it must keep to its own land.
func test_the_bell_mill_stands_inside_its_own_land() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var land := world.lands.get_node("Land4") as Node3D
	var mill := land.find_child("bell_mill", true, false) as MeshInstance3D
	assert_not_null(mill)
	var box := land.global_transform.affine_inverse() * mill.global_transform * mill.get_aabb()
	var half := G.LAND_SIZE / 2.0
	assert_lt(box.end.x, half, "clear of the pirate cove")
	assert_gt(box.position.z, -half, "clear of the snowy ridge and cliff falls")


## The windmill's sails turn on their own, and the whole circle they sweep
## stays over the green, above head height and clear of the mill's walls.
func test_the_windmill_sails_turn_inside_their_own_land() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var land := world.lands.get_node("Land4") as Node3D
	var sails := land.find_child("mill_sails", true, false) as MeshInstance3D
	assert_not_null(sails)
	var axis: Vector3 = sails.get("axis")
	assert_ne(sails.get("speed"), 0.0, "the sails turn")
	var half := G.LAND_SIZE / 2.0
	var home := land.global_transform.affine_inverse() * sails.global_transform
	var low := Vector3(INF, INF, INF)
	var high := -low
	for step in 24:
		var turned := home * Transform3D(Basis(axis, TAU * step / 24.0), Vector3.ZERO)
		for p in sails.mesh.get_faces():
			var at := turned * p
			low = low.min(at)
			high = high.max(at)
	assert_lt(high.x, half, "clear of the pirate cove")
	assert_gt(low.z, -half, "clear of the snowy ridge")
	assert_gt(low.y, 1.1, "over a villager's head")


## Cliff falls' meadows are modelled: in the middle of every field the turf is
## level with the top a mark stands on, and what grows there stays low, so
## the mark lies on it.
func test_the_cliff_meadows_leave_the_marks_clear() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var land := world.lands.get_node("Land2") as Node3D
	for part in [["field_turf", -0.03, 0.02], ["field_stones", -0.12, 0.1], ["field_meadow", -0.05, 0.2]]:
		var mi := land.find_child(part[0], true, false) as MeshInstance3D
		assert_not_null(mi, part[0])
		var points := mi.mesh.get_faces()
		for field in 9:
			var middle := world.fields.rest_pose(R.move_of(2, field)).origin
			var lowest := INF
			var highest := -INF
			for p in points:
				var at := mi.global_transform * p - middle
				if _flat(at).length() < 1.2:
					lowest = minf(lowest, at.y)
					highest = maxf(highest, at.y)
			assert_lt(highest, part[2], "%s on field %d stays under the mark" % [part[0], field])
			if highest > -INF:
				assert_gt(lowest, part[1], "%s on field %d sits on its stack" % [part[0], field])


func test_a_painted_land_uses_its_own_marks() -> void:
	var marks := XoriaMarks.new()
	add_child_autofree(marks)
	for player in [R.CROSS, R.RING]:
		var field := 0 if player == R.CROSS else 1
		var m := marks.place(R.move_of(0, field), player)
		assert_not_null(m.get_node_or_null("piece_0"))
		assert_not_null(m.get_node_or_null("seam"))
		var glow := m.get_node_or_null("glow") as MeshInstance3D
		assert_not_null(glow, "a soft halo round every mark")
		var light: Color = (glow.material_override as ShaderMaterial).get_shader_parameter("glow_colour")
		assert_eq(light, XoriaMarks.GLOW_COLOURS[0], "the land's own light for both players")


func test_every_land_has_its_own_glow() -> void:
	assert_eq(XoriaMarks.GLOW_COLOURS.size(), 9)
	var seen := {}
	for land in 9:
		var light := XoriaMarks.glow_colour(land)
		seen[light] = true
		for player in [R.CROSS, R.RING]:
			assert_ne(light, XoriaMarks.colour_of(player), "never a player's colour")
	assert_eq(seen.size(), 9, "no two lands share a light")


## Decision (22 Dec): the standing stones' marks are only ever stone.
func test_standing_stones_marks_are_always_stone() -> void:
	for look in 12:
		for cross in [true, false]:
			var m := XoriaLandArt.mark(8, cross, look)
			for mesh: MeshInstance3D in m.find_children("piece_*", "MeshInstance3D", true, false):
				for i in mesh.mesh.get_surface_count():
					var made_of := mesh.mesh.surface_get_material(i).resource_name
					assert_true(made_of.begins_with("mark-stone") or made_of.begins_with("mark-runes"), made_of)
			m.free()


func test_painted_ghost_is_see_through() -> void:
	var g := XoriaMarks.build(R.RING, true, 0, 0)
	assert_null(g.get_node_or_null("seam"))
	assert_null(g.get_node_or_null("glow"), "no halo until the mark is placed")
	var piece := g.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert_eq(piece.material_override, XoriaMarks.ghost_material(R.RING))
	g.free()


func test_grey_lands_keep_grey_marks() -> void:
	# every land is painted now, so a mark with no land stands in for a grey one
	var m := XoriaMarks.build(R.CROSS, false, -1, 0)
	assert_not_null(m.get_node_or_null("glow"))
	m.free()


func test_land_pictures_are_lossy() -> void:
	# The web build downloads every land's pictures before the title shows;
	# lossless ones made it several times larger.
	var checked := 0
	for key in XoriaLandArt.LANDS.values():
		var dir := "res://assets/art/%s/" % key
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".png.import"):
				continue
			var cfg := ConfigFile.new()
			assert_eq(cfg.load(dir + file), OK)
			assert_eq(int(cfg.get_value("params", "compress/mode")), 1, file + " should be lossy")
			checked += 1
	assert_gt(checked, 50)


func test_a_land_has_each_picture_once() -> void:
	# A repeat is unpacked again at launch and takes up memory again.
	for key in XoriaLandArt.LANDS.values():
		var dir := "res://assets/art/%s/" % key
		var seen := {}
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".png"):
				continue
			var holds := FileAccess.get_sha256(dir + file)
			assert_false(seen.has(holds), "%s is the same picture as %s: run art/tools/share_textures.py and import again"
				% [file, seen.get(holds, "")])
			seen[holds] = file
