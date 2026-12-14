class_name XoriaPalette
extends RefCounted
## UI colours and fonts in one place, from the mockups on MJ's canvas "Xoria
## visuals and UX". Placeholder values until the design-beacon theme export
## lands (issue #21): then these come from its tokens, never raw values, and
## nothing else in game/ui changes.

## Player colours: cross a bright sky blue, ring an amber-orange. Used for the
## marks, the land glow, the ground and the UI.
const CROSS := Color("55c8ff")
const RING := Color("ffa04d")

## Text.
const CREAM := Color("fff8ee")
const SOFT := Color("efe2cf")
const MUTED := Color("e6d9c6")
const INK := Color("2a1a0c")

## Behind panels, and the dark overlay over the world behind a screen.
const BACKDROP := Color("0d0b09")
const PANEL_SOFT := Color(0.051, 0.043, 0.035, 0.55)

## Glass panels and their edge.
const GLASS := Color(24 / 255.0, 19 / 255.0, 14 / 255.0, 0.66)
const GLASS_EDGE := Color(1.0, 236 / 255.0, 210 / 255.0, 0.18)
const GLASS_SHADOW := Color(0, 0, 0, 0.28)

## Buttons: a normal pill and the primary (cream) pill.
const BUTTON := Color(24 / 255.0, 19 / 255.0, 14 / 255.0, 0.7)
const BUTTON_EDGE := Color(1.0, 236 / 255.0, 210 / 255.0, 0.28)
const BUTTON_HOVER := Color(48 / 255.0, 38 / 255.0, 28 / 255.0, 0.85)
const PRIMARY := Color("ffe7c2")
const PRIMARY_HOVER := Color("fff2dc")

## Segmented controls and switches.
const TRACK := Color(0, 0, 0, 0.28)
const TRACK_EDGE := Color(1.0, 236 / 255.0, 210 / 255.0, 0.14)
const SWITCH_OFF := Color(1.0, 248 / 255.0, 238 / 255.0, 0.16)
const DIVIDER := Color(1.0, 236 / 255.0, 210 / 255.0, 0.1)
const FOCUS := Color(1.0, 248 / 255.0, 238 / 255.0, 0.9)

## A button that throws something away, such as Mirrow's Forget.
const DANGER := Color("ffb4a0")
const DANGER_EDGE := Color(1.0, 150 / 255.0, 120 / 255.0, 0.5)

## A friend's dot: close by, or away. Rows of friends and saved games.
const NEAR := Color("7ee08a")
const AWAY := Color("8f826f")
## A soft box around a row in a list, and its edge.
const ROW := Color(1.0, 248 / 255.0, 238 / 255.0, 0.06)
const ROW_EDGE := Color(1.0, 236 / 255.0, 210 / 255.0, 0.12)

## Lands on the small maps.
const MAP_LAND := Color(0.36, 0.34, 0.31)
const MAP_TIED := Color(0.5, 0.5, 0.5)

const DISPLAY_FONT := preload("res://assets/ui/fonts/Almendra-Regular.ttf")
const DISPLAY_FONT_BOLD := preload("res://assets/ui/fonts/Almendra-Bold.ttf")
## Almendra is only for the logo, titles and big moments, at 24 px or above.
const DISPLAY_MIN_SIZE := 24

## The reading font, Inter 4.1 (SIL OFL, see LICENSING.md), by weight. If a
## file is missing the engine's default font stands in.
const READING_FILES := {
	400: "res://assets/ui/fonts/Inter-Regular.ttf",
	500: "res://assets/ui/fonts/Inter-Medium.ttf",
	600: "res://assets/ui/fonts/Inter-SemiBold.ttf",
	700: "res://assets/ui/fonts/Inter-Bold.ttf",
}
static var _reading := {}


static func colour_of(player: int) -> Color:
	return CROSS if player == XoriaRules.CROSS else RING


## The reading font at a weight (400, 500, 600 or 700).
static func reading(weight: int = 400) -> Font:
	if _reading.has(weight):
		return _reading[weight]
	var f: Font = null
	var path: String = READING_FILES.get(weight, READING_FILES[400])
	if ResourceLoader.exists(path):
		f = load(path)
	else:
		var v := FontVariation.new()
		v.base_font = ThemeDB.fallback_font
		v.variation_embolden = clampf((weight - 400) / 300.0, 0.0, 1.0) * 0.9
		f = v
	_reading[weight] = f
	return f


## A font with extra space between letters, in em (0.08 = 0.08 em).
static func spaced(base: Font, em: float, size: int) -> Font:
	var v := FontVariation.new()
	v.base_font = base
	v.spacing_glyph = roundi(em * size)
	return v
