extends GutTest
## One scale for every land (issue #202): each land's props are measured
## against the scale reference in docs/design/02-art-bible.md, so trees,
## buildings, machines and set pieces match their neighbours across borders.
## The yardstick is a villager 1 m tall.

## The allowed size of each kind of prop, in metres: [shortest, tallest].
## Ships are measured by length, everything else by height.
const SIZES := {
	"door": [1.0, 1.4],
	"sheep": [0.33, 0.55],
	"cart": [0.8, 1.8],
	"young_tree": [1.2, 2.5],
	"house": [1.8, 2.8],
	"tree": [1.8, 4.5],
	"palm": [2.2, 4.0],
	"stone": [1.2, 2.6],
	"hall": [2.6, 4.5],
	"machine": [2.6, 4.0],
	"ship": [5.0, 7.0],
	"mast": [4.0, 6.0],
	"tall_tree": [3.0, 6.8],
	"landmark_tree": [5.0, 7.5],
	"rim": [5.0, 14.0],
}

## Which objects of each land are which kind of prop. A prop made of several
## objects (a crown and its trunk, a hull in three parts) is the objects of
## one kind standing at the same spot. With "whole", all the objects of the
## rule make one prop.
const PROPS := {
	"pine_wood": [
		{"kind": "tree", "name": "^(tree|edge)_"},
		{"kind": "young_tree", "name": "^young_"},
		{"kind": "tall_tree", "name": "^back_"},
		{"kind": "landmark_tree", "name": "^old_pine", "whole": true},
	],
	"snowy_ridge": [
		{"kind": "tree", "name": "^(tree|belt_[we]|back|cross)_"},
		{"kind": "house", "name": "^ice_hall"},
	],
	"cliff_falls": [
		{"kind": "palm", "name": "^palms(_\\d+)?$"},
	],
	"rust_wastes": [
		{"kind": "cart", "name": "^buggy"},
		{"kind": "machine", "name": "^(old_engine|engine_chimney)", "whole": true},
	],
	"village_green": [
		{"kind": "tree", "name": "^tree_"},
		{"kind": "hall", "name": "^bell_mill"},
		{"kind": "house", "name": "^(cottage|bakery|farmhouse)"},
		{"kind": "sheep", "name": "^sheep"},
	],
	"pirate_cove": [
		{"kind": "palm", "name": "^palm_\\d+$"},
		{"kind": "ship", "name": "^ship_(north|south|sailing)(_\\d+)?$"},
	],
	"blossom_hills": [
		{"kind": "tree", "name": "^(sakura|maple|almond|pine|festival_tree)_"},
		{"kind": "hall", "name": "^pagoda"},
		{"kind": "house", "name": "^tea_pavilion"},
	],
	"jungle_falls": [
		{"kind": "tree", "name": "^jungle_tree_"},
		{"kind": "landmark_tree", "name": "^kapok_"},
		{"kind": "rim", "name": "^mountain"},
	],
	"standing_stones": [
		{"kind": "stone", "name": "^stone_"},
		{"kind": "house", "name": "^hut_\\d+$"},
		{"kind": "door", "name": "^hut_door_"},
		{"kind": "sheep", "name": "^sheep"},
	],
}

## Objects of one prop stand closer together than this, in metres.
const SAME_SPOT := 0.35


func test_every_land_has_its_props_listed() -> void:
	for land in XoriaLandArt.LANDS:
		assert_true(PROPS.has(XoriaLandArt.LANDS[land]), "%s is measured" % XoriaLandArt.LANDS[land])


func test_props_follow_the_scale_reference() -> void:
	for land in XoriaLandArt.LANDS:
		var key: String = XoriaLandArt.LANDS[land]
		var root := XoriaLandArt.scene(land).instantiate() as Node3D
		add_child_autofree(root)
		var meshes := _meshes(root)
		for rule in PROPS[key]:
			var props := _props(meshes, rule)
			assert_gt(props.size(), 0, "%s has %s" % [key, rule["name"]])
			var lo: float = SIZES[rule["kind"]][0]
			var hi: float = SIZES[rule["kind"]][1]
			for p in props:
				var size: float = _length(p.points) if rule["kind"] == "ship" else p.box.size.y
				assert_between(size, lo, hi, "%s %s (%s): %.2f m" % [key, p.name, rule["kind"], size])


## The peaks and the crag that stand on the island's rim come with the island's
## own fill, not with the lands beside them (round_island.gd).
func test_the_rims_mountains_follow_the_scale_reference() -> void:
	var root := (load(XoriaRoundIsland.FILL_ART) as PackedScene).instantiate() as Node3D
	add_child_autofree(root)
	var found := {}
	for m in _meshes(root):
		for part: String in ["peaks", "crags"]:
			if part in m.name:
				found[part] = maxf(found.get(part, 0.0), m.box.size.y)
	for part: String in ["peaks", "crags"]:
		assert_true(found.has(part), part)
		assert_between(found.get(part, 0.0), SIZES["rim"][0], SIZES["rim"][1], "%s: %.2f m" % [part, found.get(part, 0.0)])


## A ship's length: the longest span across its hull seen from above, whichever
## way it heads (a box round a ship moored at a slant would read it short).
static func _length(points: PackedVector2Array) -> float:
	var hull := Geometry2D.convex_hull(points)
	var best := 0.0
	for a in hull:
		for b in hull:
			best = maxf(best, a.distance_to(b))
	return best


## Every mesh in a land, with its box in the land's own space.
static func _meshes(root: Node3D) -> Array:
	var out := []
	var inv := root.global_transform.affine_inverse()
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := inv * mi.global_transform
		var flat := PackedVector2Array()
		for v in mi.mesh.get_faces():
			var w := xf * v
			flat.append(Vector2(w.x, w.z))
		out.append({"name": String(mi.name), "box": xf * mi.mesh.get_aabb(), "points": flat})
	return out


## The props a rule names: its objects, joined where they stand at one spot.
static func _props(meshes: Array, rule: Dictionary) -> Array:
	var re := RegEx.create_from_string(rule["name"])
	var whole: bool = rule.get("whole", false)
	var props := []
	for m in meshes:
		if re.search(m.name) == null:
			continue
		var at := Vector2(m.box.get_center().x, m.box.get_center().z)
		var joined := false
		for p in props:
			if whole or p.at.distance_to(at) < SAME_SPOT:
				p.box = p.box.merge(m.box)
				p.points.append_array(m.points)
				joined = true
				break
		if not joined:
			props.append({"name": m.name, "at": at, "box": m.box, "points": m.points.duplicate()})
	return props
