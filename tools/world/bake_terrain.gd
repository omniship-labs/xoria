extends SceneTree
## Works the terrain height map out from the painted lands and saves it to
## assets/art/terrain_heights.res, so the game loads it instead of walking
## every triangle at launch. Run again whenever a land's art changes
## (tests/test_terrain_bake.gd fails until you do):
##   godot --headless --path . -s tools/world/bake_terrain.gd


func _initialize() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	world.use_baked_terrain = false
	world.batch_props = false
	root.add_child(world)
	_save.call_deferred(world)


func _save(world: XoriaWorld) -> void:
	var err := ResourceSaver.save(world.terrain.to_baked(), XoriaWorld.BAKED_TERRAIN)
	print("wrote ", XoriaWorld.BAKED_TERRAIN, " ", error_string(err))
	quit(0 if err == OK else 1)
