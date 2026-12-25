extends GutTest
## Each land's model stays light (issue #71). A land rebuilt from its script
## comes out about a quarter heavier than it needs to be: run
## art/tools/lighten_land.py on it before it goes in. If a land really grew,
## raise its budget here on purpose.

## The most triangles each model may hold: what it has today and a little room.
## Backs on props one can see into, and banks and a floor under the ground, so
## nothing can be looked through (test_no_holes.gd, 25 Dec).
const BUDGET := {
	"blossom_hills/blossom_hills": 18700,  # the pond runs out to the rim (24 Dec)
	"cliff_falls/cliff_falls": 65000,  # backs for what can be seen from behind, and the tarns (24 Dec)
	"jungle_falls/jungle_falls": 24000,
	"pine_wood/pine_wood": 62000,
	"pirate_cove/pirate_cove": 40400,  # backs for what can be seen from behind (24 Dec)
	"rust_wastes/rust_wastes": 14000,
	"snowy_ridge/snowy_ridge": 53500,  # the river runs through it to the village green (24 Dec)
	"standing_stones/standing_stones": 21500,  # cracked slabs, broader stones, stone huts and the rune circle (rebuild, 24 Dec)
	"village_green/village_green": 51300,  # backs for what can be seen from behind (24 Dec)
	"island/island_fill": 48500,  # the crag, the peaks and the cove's headland are rock out to the rim (24 Dec)
	# The cliffs on every side and what grows on them (24 Dec). A game draws few of them: the rest are left
	# out while they can't be seen (XoriaIslandSides).
	"island/island": 168000,
}


func test_every_land_is_within_its_budget() -> void:
	for model: String in BUDGET:
		var count := _triangles(model)
		assert_gt(count, 1000, "%s has its art" % model)
		assert_lte(count, BUDGET[model], "%s holds %d triangles" % [model, count])


func test_every_land_has_a_budget() -> void:
	for land: int in XoriaLandArt.LANDS:
		var name: String = XoriaLandArt.LANDS[land]
		assert_true(BUDGET.has("%s/%s" % [name, name]), "%s has a budget" % name)


func _triangles(model: String) -> int:
	var scene := (load("res://assets/art/%s.glb" % model) as PackedScene).instantiate()
	var count := 0
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			count += mesh.surface_get_array_index_len(s) / 3
	scene.free()
	return count
