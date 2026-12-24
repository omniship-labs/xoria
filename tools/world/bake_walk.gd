extends SceneTree
## Works out where villagers can stand on the painted lands and saves it to
## assets/art/walk_map.res. Run again whenever a land's art changes
## (tests/test_walk_map.gd fails until you do):
##   godot --headless --path . -s tools/world/bake_walk.gd [-- print]
## print also draws each land as text: a letter for each stretch of ground,
## a tilde for open water, a dot for the rest.


func _initialize() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	world.batch_props = false
	root.add_child(world)
	_save.call_deferred(world)


func _save(world: XoriaWorld) -> void:
	var map := XoriaWalkMap.new()
	map.build(world)
	if "print" in OS.get_cmdline_user_args():
		for l in 9:
			_print_land(map, l)
		for i in map.link_count():
			print(XoriaWalkMap.Link.keys()[map.link_kind(i)], " ", map.link_end(i, 0), " ", map.link_end(i, 1))
	var err := ResourceSaver.save(map.to_baked(), XoriaWalkMap.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("wrote ", XoriaWalkMap.BAKED, " ", error_string(err))
	quit(0 if err == OK else 1)


func _print_land(map: XoriaWalkMap, l: int) -> void:
	print("land ", l)
	var n := XoriaWalkMap.LAND_CELLS
	for z in n:
		var row := ""
		for x in n:
			@warning_ignore("integer_division")
			var c: int = ((l / 3 + 1) * n + z) * XoriaWalkMap.SIZE + (l % 3 + 1) * n + x
			var s := map.stretches[c]
			row += char(97 + s % 26) if s != 0 else ("~" if map.waters[c] != 0 else ".")
		print(row)
