class_name XoriaPalette
extends RefCounted
## UI colours and fonts in one place, for the Light and Dark themes (issue
## #21). Dark follows the mockups on MJ's canvas "Xoria visuals and UX".

## The theme in use: Light (morning) or Dark (night). XoriaUI.apply_theme()
## changes it; set_dark() alone only swaps the colours below.
static var dark := true
## High contrast (Settings, Accessibility): solid panels, stronger edges and
## lines, brighter small text. XoriaUI.apply_contrast() changes it.
static var high_contrast := false

## Every colour comes from game/ui/theme_tokens.gd (made from design-beacon's
## tokens by tools/theme/export_theme.mjs), never a raw value here. The names
## say what a colour is for in the Dark look of the mockups; in Light the
## same name holds its morning partner (CREAM is then dark text, and so on).

## Player colours in the interface: cross a bright sky blue, ring an
## amber-orange. The marks and glows in the world keep their own colours.
static var CROSS: Color
static var RING: Color
## A computer player's name (Wisp, Mist and the rest), whichever mark it
## plays, so it never reads as a person's (decision, 22 Dec).
static var COMPUTER: Color

## Text: strong, body, muted, and the text on a primary pill.
static var CREAM: Color
static var SOFT: Color
static var MUTED: Color
static var INK: Color

## The wash over the world behind a screen, and the top and bottom fade.
static var BACKDROP: Color
static var PANEL_SOFT: Color

## Glass panels and their edge.
static var GLASS: Color
static var GLASS_EDGE: Color
static var GLASS_SHADOW: Color

## Buttons: a normal pill and the primary pill.
static var BUTTON: Color
static var BUTTON_EDGE: Color
static var BUTTON_HOVER: Color
static var PRIMARY: Color
static var PRIMARY_HOVER: Color

## Segmented controls and switches.
static var TRACK: Color
static var TRACK_EDGE: Color
static var SWITCH_OFF: Color
static var DIVIDER: Color
static var FOCUS: Color

## A button that throws something away, such as Mirrow's Forget.
static var DANGER: Color
static var DANGER_EDGE: Color

## A friend's dot: close by, or away. Rows of friends and saved games.
static var NEAR: Color
static var AWAY: Color
## A soft box around a row in a list, and its edge.
static var ROW: Color
static var ROW_EDGE: Color

## Lands on the small maps.
static var MAP_LAND: Color
static var MAP_TIED: Color


static func _static_init() -> void:
	set_dark(true)


## Fills every colour from the Light or Dark tokens.
static func set_dark(on: bool) -> void:
	dark = on
	var tokens: Dictionary = XoriaPalette.tokens(on)
	for key in tokens:
		(XoriaPalette as Script).set(key, tokens[key])


## The tokens of one theme, by palette name, with High contrast's changes
## when it is on (or `hc` says so).
static func tokens(is_dark: bool, hc: Variant = null) -> Dictionary:
	var base: Dictionary = XoriaThemeTokens.DARK if is_dark else XoriaThemeTokens.LIGHT
	if not (high_contrast if hc == null else bool(hc)):
		return base
	return contrasted(base)


## High contrast from a theme's tokens. Every token keeps a colour no other
## token has, so switching back and forth finds each one again.
static func contrasted(base: Dictionary) -> Dictionary:
	var t := base.duplicate()
	var alpha := {
		"GLASS": 0.96, "PANEL_SOFT": 0.85, "BUTTON": 0.93, "GLASS_EDGE": 0.55, "BUTTON_EDGE": 0.62,
		"TRACK": 0.16, "TRACK_EDGE": 0.46, "DIVIDER": 0.36, "ROW": 0.1, "ROW_EDGE": 0.42,
		"SWITCH_OFF": 0.38, "DANGER_EDGE": 0.85,
	}
	for key in alpha:
		var c: Color = t[key]
		t[key] = Color(c.r, c.g, c.b, alpha[key])
	# In Light the glass edge is white on cream: give it the dark edge colour.
	var edge: Color = t["BUTTON_EDGE"]
	if (t["GLASS_EDGE"] as Color).r > 0.9 and edge.r < 0.5:
		t["GLASS_EDGE"] = Color(edge.r, edge.g, edge.b, 0.5)
	# Small text moves most of the way to the strong text colour.
	t["MUTED"] = (t["MUTED"] as Color).lerp(t["CREAM"], 0.6)
	t["SOFT"] = (t["SOFT"] as Color).lerp(t["CREAM"], 0.5)
	t["FOCUS"] = Color(t["CROSS"], 0.95)
	return t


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
