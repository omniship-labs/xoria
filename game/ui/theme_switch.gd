class_name XoriaThemeSwitch
extends RefCounted
## Moves the interface between Light (morning) and Dark (night) without
## building it again (issue #21). Every colour the UI uses comes from the
## palette, so each one is a token of the theme it was made in: swap each for
## the same token of the other theme, keeping its own see-through amount when it
## is a token at another alpha (such as a disabled button). Drawn controls read
## the palette as they draw, so they only need a redraw.
##
## A node with meta "fixed_colours" keeps its colours and those of everything
## under it (the logo, the QR code).

const PAL = preload("res://game/ui/palette.gd")
const FIXED := &"fixed_colours"

## The setting's System, Light, Dark or Sky as dark or not. System follows
## the device where it can say; where it can't, Dark, the look of the mockups.
## Sky is Light while the sun is up and Dark after sunset (`sky` or now).
static func is_dark(choice: int, sky: XoriaSkyClock = null) -> bool:
	match choice:
		XoriaSettings.ThemeChoice.LIGHT:
			return false
		XoriaSettings.ThemeChoice.DARK:
			return true
		XoriaSettings.ThemeChoice.SKY:
			return not (sky if sky else XoriaSkyClock.now()).is_day()
	if DisplayServer.is_dark_mode_supported():
		return DisplayServer.is_dark_mode()
	return true


## The colour that stands for `c` in the other theme. A colour that is no token
## of `from` stays as it is.
static func swap(c: Color, from: Dictionary, to: Dictionary) -> Color:
	var same_rgb := ""
	for key in from:
		var t: Color = from[key]
		if t.is_equal_approx(c):
			return to[key]
		if same_rgb.is_empty() or (t.a == 1.0 and (from[same_rgb] as Color).a != 1.0):
			if _rgb_equal(t, c):
				same_rgb = key
	if same_rgb.is_empty():
		return c
	var n: Color = to[same_rgb]
	return Color(n.r, n.g, n.b, c.a)


static func _rgb_equal(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.002 and absf(a.g - b.g) < 0.002 and absf(a.b - b.b) < 0.002


static func swap_stylebox(box: StyleBox, from: Dictionary, to: Dictionary) -> void:
	var flat := box as StyleBoxFlat
	if flat == null:
		return
	flat.bg_color = swap(flat.bg_color, from, to)
	flat.border_color = swap(flat.border_color, from, to)
	flat.shadow_color = swap(flat.shadow_color, from, to)


## Every colour and box in a Theme.
static func swap_theme(theme: Theme, from: Dictionary, to: Dictionary) -> void:
	for type in theme.get_color_type_list():
		for name in theme.get_color_list(type):
			theme.set_color(name, type, swap(theme.get_color(name, type), from, to))
	for type in theme.get_stylebox_type_list():
		for name in theme.get_stylebox_list(type):
			swap_stylebox(theme.get_stylebox(name, type), from, to)


## A node and everything under it: theme overrides, a ColorRect's colour, a
## script's own Color variables, then a redraw.
static func swap_tree(node: Node, from: Dictionary, to: Dictionary, seen := {}) -> void:
	if node.has_meta(FIXED):
		return
	if node is Control or node is CanvasItem:
		for p in node.get_property_list():
			var pname: String = p.name
			var usage: int = p.usage
			var is_override := pname.begins_with("theme_override_colors/") \
				or pname.begins_with("theme_override_styles/")
			var is_script_var := usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0
			if not (is_override or is_script_var or (node is ColorRect and pname == "color")):
				continue
			var v: Variant = node.get(pname)
			if v is Color:
				node.set(pname, swap(v, from, to))
			elif v is StyleBox and not seen.has(v):
				# A box can be shared between buttons: swap it once.
				seen[v] = true
				swap_stylebox(v, from, to)
		(node as CanvasItem).queue_redraw()
	for child in node.get_children(true):
		swap_tree(child, from, to, seen)
