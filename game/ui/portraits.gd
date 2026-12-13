class_name XoriaPortraits
extends RefCounted
## Pictures of the computer players, shown when you play the computer or
## Mirrow (MJ, 13 Dec): on the level cards in New game and on the computer's
## chip in play. The Graphics track draws them; until a picture exists the
## screens look as they do without one.
##
## One square picture per level, named after it:
##     assets/art/players/beginner.png, casual.png, strong.png, expert.png,
##     mirrow.png
## About 256 by 256 px with a transparent background; shown at 40 to 56 px.

const NAMES := ["beginner", "casual", "strong", "expert", "mirrow"]

## Where the pictures live (tests point it elsewhere).
static var folder := "res://assets/art/players/"
static var _cache := {}


## The picture for a level (XoriaComputerLevels.Level), or null if none yet.
static func for_level(level: int) -> Texture2D:
	if level < 0 or level >= NAMES.size():
		return null
	var path: String = folder + NAMES[level] + ".png"
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	if path.begins_with("res://"):
		if ResourceLoader.exists(path):
			tex = load(path)
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			tex = ImageTexture.create_from_image(img)
	_cache[path] = tex
	return tex


## Forget loaded pictures (after the folder changes).
static func clear_cache() -> void:
	_cache.clear()
