class_name XoriaBakedShade
extends Resource
## The soft shade baked into the painted lands (XoriaLandShade): how much of
## the sky each patch of ground and each low surface sees, worked out ahead of
## time by tools/world/bake_shade.gd. A test checks it still matches the lands.
##
## One entry per height band of a land: the band runs from low to high in the
## land's own space, over rect (the land's own x and z), and image holds the
## shade over it (luminance white, alpha how deep the shade is).

@export var lands := PackedInt32Array()
@export var lows := PackedFloat32Array()
@export var highs := PackedFloat32Array()
@export var rects: Array[Rect2] = []
@export var images: Array[Image] = []
## Each land's shape when it was baked (XoriaLandShade.fingerprint), by land.
@export var fingerprints := {}


func add_band(land: int, low: float, high: float, rect: Rect2, image: Image) -> void:
	lands.append(land)
	lows.append(low)
	highs.append(high)
	rects.append(rect)
	images.append(image)


## The indices of a land's bands.
func bands_of(land: int) -> Array[int]:
	var found: Array[int] = []
	for i in lands.size():
		if lands[i] == land:
			found.append(i)
	return found
