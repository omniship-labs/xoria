extends GutTest
## Every script and scene under game/ loads, so a parse error in a scene
## script fails CI even before anyone opens it.


func _files(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		var path := dir.path_join(name)
		if d.current_is_dir():
			if not name.begins_with("."):
				_files(path, out)
		elif name.ends_with(".gd") or name.ends_with(".tscn") or name.ends_with(".gdshader"):
			out.append(path)
		name = d.get_next()


func test_game_scripts_and_scenes_load() -> void:
	var files: Array[String] = []
	_files("res://game", files)
	_files("res://core", files)
	assert_gt(files.size(), 0)
	for path in files:
		var res := load(path)
		assert_not_null(res, path)
		if res is GDScript:
			assert_true(res.can_instantiate(), "%s compiles" % path)
		elif res is PackedScene:
			var node: Node = res.instantiate()
			assert_not_null(node, "%s instantiates" % path)
			node.free()
