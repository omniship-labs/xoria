class_name XoriaLandArt
extends RefCounted
## Which lands have their painted art in the game. The rest stay grey until
## their art lands: add a line here (docs/import-format.md names the files).

## Land index to its key.
const LANDS := {0: "pine_wood", 1: "snowy_ridge", 2: "cliff_falls", 3: "rust_wastes", 4: "village_green", 5: "pirate_cove", 6: "blossom_hills", 7: "jungle_falls", 8: "standing_stones"}
## Marks can come in several looks, in <key>_marks<suffix>.glb.
const LOOKS := ["", "_b", "_c"]

## Each land's mark scenes once found: land -> Array of paths.
static var _mark_paths := {}
## The mark scenes loaded so far, by path. Kept, because reading one again
## means unpacking its textures from disk (up to 50 ms on a desktop, far more
## on a phone), which showed as a hitch at every tap and every mark.
static var _mark_scenes := {}
## The mark scenes a worker thread is reading ahead of time, by path.
static var _warming := {}


static func has(land: int) -> bool:
	return LANDS.has(land)


static func scene(land: int) -> PackedScene:
	var key: String = LANDS[land]
	return load("res://assets/art/%s/%s.glb" % [key, key]) as PackedScene


## A copy of a land's own cross or ring, or null if it has none. The look
## follows from the field, so undo and loading show the same one again.
static func mark(land: int, cross: bool, look: int) -> Node3D:
	if not has(land):
		return null
	var found := _paths(land)
	if found.is_empty():
		return null
	# A hash of the move, so the looks fall at random over the board, yet a
	# mark keeps its look through undo and loading.
	var set_scene := _mark_scene(found[posmod(hash(look), found.size())]).instantiate()
	var part := set_scene.get_node("cross" if cross else "ring") as Node3D
	set_scene.remove_child(part)
	for child in part.find_children("*", "", true, false):
		child.owner = null
	part.owner = null
	set_scene.free()
	return part


## Every look of a land's marks, cross and ring together (XoriaMarkRehearsal).
static func every_look(land: int) -> Array[Node]:
	var out: Array[Node] = []
	for path in _paths(land):
		out.append(_mark_scene(path).instantiate())
	return out


## The files of a land's marks, one per look.
static func _paths(land: int) -> Array[String]:
	if not _mark_paths.has(land):
		var found: Array[String] = []
		var key: String = LANDS[land]
		for suffix in LOOKS:
			var path := "res://assets/art/%s/%s_marks%s.glb" % [key, key, suffix]
			if ResourceLoader.exists(path):
				found.append(path)
		_mark_paths[land] = found
	return _mark_paths[land]


## Reads a land's marks ahead of time on a worker thread, so the first mark
## there is ready when it is wanted. The web build has no threads: there each
## look is read once, the first time it is placed.
static func warm_marks(land: int) -> void:
	if not has(land) or OS.has_feature("web"):
		return
	for path in _paths(land):
		if _mark_scenes.has(path) or _warming.has(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_warming[path] = true


## Whether every look of a land's marks is in memory.
static func marks_ready(land: int) -> bool:
	return has(land) and _paths(land).all(func(path: String) -> bool:
		return _mark_scenes.has(path) or (_warming.has(path)
			and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED))


static func _mark_scene(path: String) -> PackedScene:
	if not _mark_scenes.has(path):
		var scene: PackedScene = null
		if _warming.has(path):
			_warming.erase(path)
			scene = ResourceLoader.load_threaded_get(path) as PackedScene
		if scene == null:
			scene = load(path) as PackedScene
		_mark_scenes[path] = scene
	return _mark_scenes[path]
