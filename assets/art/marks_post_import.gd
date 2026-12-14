@tool
extends EditorScenePostImport
## Gives a marks .glb the names docs/import-format.md asks for. The importer keeps
## names unique across the file, so the exporter tags each child "__cross" or
## "__ring"; this takes the tag off and puts the pieces in rising order.


func _post_import(scene: Node) -> Object:
	for mark in scene.get_children():
		var pieces := {}
		for child in mark.get_children():
			var tag := child.name.find("__")
			if tag >= 0:
				child.name = String(child.name).substr(0, tag)
			if child.name.begins_with("piece_"):
				pieces[String(child.name).trim_prefix("piece_").to_int()] = child
		for i in pieces.size():
			mark.move_child(pieces[i], i)
	return scene
