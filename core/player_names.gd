class_name XoriaPlayerNames
extends RefCounted
## Playful default names for a player, offered the first time the game opens
## (UX spec, First open). Two words from the sky and the land, such as Sunny
## Cloud; the player can shuffle or type their own.

const MAX_LENGTH := 16

const FIRST: Array[String] = ["Sunny", "Misty", "Breezy", "Starry", "Snowy", "Mossy",
	"Rainy", "Amber", "Silver", "Dusky", "Golden", "Rosy", "Stormy", "Frosty", "Sleepy", "Lucky"]
const SECOND: Array[String] = ["Cloud", "Comet", "Breeze", "Fern", "Brook", "Kite",
	"Lantern", "Pine", "Wave", "Ridge", "Meadow", "Pebble", "Puddle", "Acorn", "Ember", "Willow"]


## A random name, never the same as avoid.
static func random(rng: RandomNumberGenerator = null, avoid: String = "") -> String:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	while true:
		var n := "%s %s" % [FIRST[rng.randi_range(0, FIRST.size() - 1)],
			SECOND[rng.randi_range(0, SECOND.size() - 1)]]
		if n != avoid:
			return n
	return ""


## A typed name made fit to show: control characters dropped, spaces squeezed,
## cut to MAX_LENGTH. May be empty.
static func clean(name: String) -> String:
	var out := ""
	for ch in name:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(MAX_LENGTH).strip_edges()
