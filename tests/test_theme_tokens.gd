extends GutTest
## Theme tokens (issue #21): the export from design-beacon gives every palette
## colour in Light and Dark, each one unique, and text reads on glass in both.

const PAL = preload("res://game/ui/palette.gd")


func test_both_themes_have_every_palette_colour() -> void:
	var light: Dictionary = XoriaThemeTokens.LIGHT
	var dark: Dictionary = XoriaThemeTokens.DARK
	assert_eq(light.keys(), dark.keys())
	for key in dark:
		assert_true(key in PAL, "palette has %s" % key)


func test_no_two_colours_of_a_theme_are_the_same() -> void:
	# The switch finds a colour's token by its value, so each must be unique.
	for tokens in [XoriaThemeTokens.LIGHT, XoriaThemeTokens.DARK]:
		var keys: Array = tokens.keys()
		for i in keys.size():
			for j in range(i + 1, keys.size()):
				assert_false((tokens[keys[i]] as Color).is_equal_approx(tokens[keys[j]]),
					"%s and %s differ" % [keys[i], keys[j]])


func _lum(c: Color) -> float:
	var f := func(v: float) -> float:
		return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


## WCAG contrast ratio of two opaque colours.
func _wcag(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## A see-through colour over an opaque one.
func _over(top: Color, under: Color) -> Color:
	return Color(lerpf(under.r, top.r, top.a), lerpf(under.g, top.g, top.a),
		lerpf(under.b, top.b, top.a), 1.0)


func test_text_reads_on_glass_in_both_themes() -> void:
	for tokens in [XoriaThemeTokens.LIGHT, XoriaThemeTokens.DARK]:
		# Glass over the screen's wash over the world: the wash stands in for it.
		var glass := _over(tokens.GLASS, tokens.BACKDROP)
		for key in ["CREAM", "SOFT", "MUTED", "DANGER", "COMPUTER"]:
			assert_gt(_wcag(tokens[key], glass), 4.5, "%s on glass" % key)
		assert_gt(_wcag(tokens.INK, tokens.PRIMARY), 4.5, "text on a primary pill")
