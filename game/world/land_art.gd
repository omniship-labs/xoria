class_name XoriaLandArt
extends RefCounted
## Which lands have their painted art in the game. The rest stay grey until
## their art lands: add a line here (docs/import-format.md names the files).

## Land index to its key.
const LANDS := {0: "pine_wood", 1: "snowy_ridge", 2: "cliff_falls", 3: "rust_wastes", 4: "village_green", 5: "pirate_cove", 6: "blossom_hills", 7: "jungle_falls", 8: "standing_stones"}
## Marks can come in several looks, in <key>_marks<suffix>.glb.
const LOOKS := ["", "_b", "_c"]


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
	var key: String = LANDS[land]
	var found: Array[String] = []
	for suffix in LOOKS:
		var path := "res://assets/art/%s/%s_marks%s.glb" % [key, key, suffix]
		if ResourceLoader.exists(path):
			found.append(path)
	if found.is_empty():
		return null
	# A hash of the move, so the looks fall at random over the board, yet a
	# mark keeps its look through undo and loading.
	var set_scene := (load(found[posmod(hash(look), found.size())]) as PackedScene).instantiate()
	var part := set_scene.get_node("cross" if cross else "ring") as Node3D
	set_scene.remove_child(part)
	for child in part.find_children("*", "", true, false):
		child.owner = null
	part.owner = null
	set_scene.free()
	return part
