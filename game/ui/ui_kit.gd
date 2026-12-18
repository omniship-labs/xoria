class_name XoriaUI
extends RefCounted
## Small helpers so every screen looks the same, from the mockups on MJ's
## canvas: the theme, glass panels, pill buttons, round icon buttons, section
## labels, segmented controls and switches. Built in code so the palette is the
## one place colours live.

const PAL = preload("res://game/ui/palette.gd")

static var _theme: Theme
## The smallest size anything tappable is given, in UI pixels (Apple's and
## WCAG's 44 point target).
const MIN_TOUCH := 44
## Whether _theme was last coloured for Dark.
static var _theme_dark := true


## How much bigger the interface draws for the player's text size
## (XoriaScreens sets it; screens read it to lay themselves out).
static var text_scale := 1.0


## Turns High contrast on or off for the palette, the shared theme and
## everything under `root`, in the current theme.
static func apply_contrast(on: bool, root: Node = null) -> void:
	if PAL.high_contrast == on:
		return
	var from := PAL.tokens(PAL.dark)
	var to := PAL.tokens(PAL.dark, on)
	if _theme:
		XoriaThemeSwitch.swap_theme(_theme, PAL.tokens(_theme_dark), PAL.tokens(_theme_dark, on))
	PAL.high_contrast = on
	PAL.set_dark(PAL.dark)
	if root:
		XoriaThemeSwitch.swap_tree(root, from, to)


## Moves the palette, the shared theme and everything under `root` to Light
## (morning) or Dark (night). Does nothing if the theme is already that one.
static func apply_theme(dark: bool, root: Node = null) -> void:
	var from := PAL.tokens(PAL.dark)
	var to := PAL.tokens(dark)
	if _theme and _theme_dark != dark:
		XoriaThemeSwitch.swap_theme(_theme, PAL.tokens(_theme_dark), to)
		_theme_dark = dark
	if PAL.dark == dark:
		return
	PAL.set_dark(dark)
	if root:
		XoriaThemeSwitch.swap_tree(root, from, to)


static func theme() -> Theme:
	if _theme:
		return _theme
	_theme_dark = PAL.dark
	var t := Theme.new()
	t.default_font = PAL.reading(400)
	t.default_font_size = 16
	t.set_color("font_color", "Label", PAL.CREAM)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
			"font_hover_pressed_color"]:
		t.set_color(c, "Button", PAL.CREAM)
	t.set_color("font_disabled_color", "Button", Color(PAL.CREAM, 0.38))
	t.set_font("font", "Button", PAL.reading(600))
	t.set_font_size("font_size", "Button", 16)
	t.set_stylebox("normal", "Button", pill(PAL.BUTTON, PAL.BUTTON_EDGE))
	t.set_stylebox("hover", "Button", pill(PAL.BUTTON_HOVER, PAL.BUTTON_EDGE))
	t.set_stylebox("pressed", "Button", pill(PAL.BUTTON_HOVER, PAL.CREAM))
	t.set_stylebox("hover_pressed", "Button", pill(PAL.BUTTON_HOVER, PAL.CREAM))
	t.set_stylebox("disabled", "Button", pill(Color(PAL.BUTTON, 0.35), Color(PAL.BUTTON_EDGE, 0.12)))
	var focus := pill(Color(0, 0, 0, 0), PAL.FOCUS)
	focus.set_border_width_all(2)
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("panel", "PanelContainer", glass(28, 30))
	# Text fields: a soft sunken box, as the tracks of segmented controls.
	var field := pill(PAL.TRACK, PAL.TRACK_EDGE, 16)
	field.set_corner_radius_all(14)
	field.content_margin_top = 10
	field.content_margin_bottom = 10
	t.set_stylebox("normal", "LineEdit", field)
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = PAL.FOCUS
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_color("font_color", "LineEdit", PAL.CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(PAL.MUTED, 0.7))
	t.set_color("caret_color", "LineEdit", PAL.CREAM)
	t.set_color("selection_color", "LineEdit", Color(PAL.CROSS, 0.35))
	t.set_color("font_selected_color", "LineEdit", PAL.CREAM)
	# Primary buttons: cream pills with dark text.
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", pill(PAL.PRIMARY, PAL.PRIMARY))
	t.set_stylebox("hover", "PrimaryButton", pill(PAL.PRIMARY_HOVER, PAL.PRIMARY_HOVER))
	t.set_stylebox("pressed", "PrimaryButton", pill(PAL.PRIMARY_HOVER, PAL.PRIMARY_HOVER))
	t.set_stylebox("disabled", "PrimaryButton", pill(Color(PAL.PRIMARY, 0.4), Color(PAL.PRIMARY, 0.4)))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
			"font_hover_pressed_color"]:
		t.set_color(c, "PrimaryButton", PAL.INK)
	t.set_color("font_disabled_color", "PrimaryButton", Color(PAL.INK, 0.5))
	# Segments of a segmented control: no fill unless chosen.
	t.set_type_variation("Segment", "Button")
	var clear := pill(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	clear.set_border_width_all(0)
	t.set_stylebox("normal", "Segment", clear)
	t.set_stylebox("hover", "Segment", pill(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0)))
	t.set_stylebox("disabled", "Segment", clear)
	t.set_stylebox("pressed", "Segment", pill(PAL.PRIMARY, PAL.PRIMARY))
	t.set_stylebox("hover_pressed", "Segment", pill(PAL.PRIMARY, PAL.PRIMARY))
	t.set_font_size("font_size", "Segment", 15)
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(c, "Segment", PAL.SOFT)
	t.set_color("font_pressed_color", "Segment", PAL.INK)
	t.set_color("font_hover_pressed_color", "Segment", PAL.INK)
	t.set_color("font_disabled_color", "Segment", Color(PAL.SOFT, 0.35))
	_theme = t
	return t


## A pill: fully rounded, with a 1 px edge.
static func pill(fill: Color, edge: Color, pad_x: int = 24) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = edge
	b.set_border_width_all(1)
	b.set_corner_radius_all(999)
	b.corner_detail = 12
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = 6
	b.content_margin_bottom = 6
	b.anti_aliasing = true
	return b


## A glass panel: dark see-through fill, a faint warm edge and a soft shadow.
static func glass(radius: int = 28, pad: int = 30) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = PAL.GLASS
	b.border_color = PAL.GLASS_EDGE
	b.set_border_width_all(1)
	b.set_corner_radius_all(radius)
	b.corner_detail = 10
	b.shadow_color = PAL.GLASS_SHADOW
	b.shadow_size = 30
	b.shadow_offset = Vector2(0, 10)
	b.set_content_margin_all(pad)
	return b


static func glass_panel(radius: int = 28, pad_y: int = 30, pad_x: int = 36) -> PanelContainer:
	var p := PanelContainer.new()
	var box := glass(radius, pad_y)
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	p.add_theme_stylebox_override("panel", box)
	return p


## A pill button with a short label that says what it does. At least 44 px
## tall; main actions are 52.
static func button(text: String, enabled: bool = true, primary: bool = false, height: int = 48) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL
	if primary:
		b.theme_type_variation = "PrimaryButton"
	return b


## A pill button with a drawn icon before its word, such as Undo or All lands.
## Change it later with set_icon_pill().
static func icon_pill(kind: int, text: String, primary: bool = false, height: int = 44) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_NONE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var icon := XoriaIcon.new(kind)
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var word := label(text, 15, PAL.CREAM, 600)
	word.autowrap_mode = TextServer.AUTOWRAP_OFF
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(word)
	b.set_meta("icon", icon)
	b.set_meta("word", word)
	row.minimum_size_changed.connect(func() -> void:
		b.custom_minimum_size.x = row.get_combined_minimum_size().x + 36)
	set_icon_pill(b, kind, text, primary)
	return b


## Changes an icon pill's icon, word and whether it is the cream primary pill.
static func set_icon_pill(b: Button, kind: int, text: String, primary: bool) -> void:
	var icon: XoriaIcon = b.get_meta("icon")
	var word: Label = b.get_meta("word")
	icon.kind = kind
	word.text = text
	b.tooltip_text = text
	b.accessibility_name = text
	b.theme_type_variation = "PrimaryButton" if primary else ""
	var ink := PAL.INK if primary else PAL.CREAM
	icon.colour = ink
	word.add_theme_color_override("font_color", ink)


## A round 44 by 44 button with a drawn icon, and a tooltip saying what it does.
static func icon_button(kind: int, tip: String, enabled: bool = true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	b.tooltip_text = tip
	# The icon has no words: screen readers read the tooltip's.
	b.accessibility_name = tip
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	var round := pill(PAL.BUTTON, PAL.BUTTON_EDGE, 0)
	b.add_theme_stylebox_override("normal", round)
	b.add_theme_stylebox_override("hover", pill(PAL.BUTTON_HOVER, PAL.BUTTON_EDGE, 0))
	b.add_theme_stylebox_override("pressed", pill(PAL.BUTTON_HOVER, PAL.CREAM, 0))
	b.add_theme_stylebox_override("disabled", pill(Color(PAL.BUTTON, 0.35), Color(PAL.BUTTON_EDGE, 0.12), 0))
	var icon := XoriaIcon.new(kind)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(icon)
	b.set_meta("icon", icon)
	return b


## A title in the display font (never below 24 px).
static func title(text: String, size: int = 44, bold: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", PAL.DISPLAY_FONT_BOLD if bold else PAL.DISPLAY_FONT)
	l.add_theme_font_size_override("font_size", maxi(size, PAL.DISPLAY_MIN_SIZE))
	l.add_theme_color_override("font_color", PAL.CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func label(text: String, size: int = 16, colour: Color = PAL.CREAM, weight: int = 400) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", PAL.reading(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## The largest font size, from size down to at least min_size, at which the
## longest word of a label fits width, so a long name (Stormbreaker,
## Thunderhead) is never broken in the middle of the word.
static func fit_words_size(l: Label, width: float, size: int, min_size: int) -> int:
	var font := l.get_theme_font("font")
	if font == null or width <= 0.0:
		return size
	var widest := 0.0
	for word in l.text.split(" ", false):
		widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	if widest <= width:
		return size
	return clampi(floori(size * width / widest), min_size, size)


## A segment with only a little room beside its words, so a two-way choice
## with long words fits a narrow screen (on) or the theme's roomy pill (off).
static func slim_segment(b: Button, on: bool, pad: int = 8) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		if not on:
			b.remove_theme_stylebox_override(state)
			continue
		var box := theme().get_stylebox(state, "Segment").duplicate() as StyleBoxFlat
		box.content_margin_left = pad
		box.content_margin_right = pad
		b.add_theme_stylebox_override(state, box)


## A section label: small, semibold, uppercase and spaced out.
static func section(text: String) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", PAL.spaced(PAL.reading(600), 0.08, 13))
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", PAL.MUTED)
	return l


## A segmented control: a pill track of segments, one chosen. Returns the
## track; its segments are in meta "segments" in order.
static func segmented(labels: Array, chosen: int = 0) -> PanelContainer:
	var track := PanelContainer.new()
	var box := pill(PAL.TRACK, PAL.TRACK_EDGE, 5)
	box.set_content_margin_all(5)
	track.add_theme_stylebox_override("panel", box)
	# A BoxContainer, so a narrow screen can stack the segments (vertical).
	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	track.add_child(row)
	track.set_meta("row", row)
	var group := ButtonGroup.new()
	var segments: Array[Button] = []
	for i in labels.size():
		var b := Button.new()
		b.theme_type_variation = "Segment"
		b.text = labels[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == chosen
		# 44 px tall: the smallest comfortable touch target.
		b.custom_minimum_size = Vector2(0, MIN_TOUCH)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_ALL
		row.add_child(b)
		segments.append(b)
	track.set_meta("segments", segments)
	return track


## A segment with a mark icon before its words (Who starts).
static func add_mark_to_segment(b: Button, player: int) -> void:
	var icon := XoriaIcon.new(XoriaIcon.CROSS if player == XoriaRules.CROSS else XoriaIcon.RING)
	icon.colour = PAL.colour_of(player)
	icon.custom_minimum_size = Vector2(18, 18)
	icon.size = Vector2(18, 18)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(icon)
	b.text = "     " + b.text
	b.resized.connect(func() -> void:
		var w := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			b.get_theme_font_size("font_size")).x
		icon.position = Vector2((b.size.x - w) * 0.5 - 4, (b.size.y - 18) * 0.5))


## A dark overlay over the world, behind a screen's panel.
static func overlay(parent: Control, alpha: float = 0.55) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(PAL.BACKDROP, alpha)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	return bg


## A centred glass panel holding a column, for Rules.
static func centred_panel(parent: Control, min_width: float = 380) -> VBoxContainer:
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(centre)
	var panel := glass_panel()
	panel.custom_minimum_size = Vector2(min_width, 0)
	centre.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(col)
	return col


## The title wordmark (see XoriaLogo). `size` is the height of the letters.
static func logo(size: int = 140, _sub_em: float = 0.38) -> Control:
	return XoriaLogo.new(size)


## A dark wash at the top and bottom of the screen, so the UI reads over the
## world: about 30% at the top and 50% at the bottom.
class Vignette:
	extends Control

	func _init() -> void:
		name = "Vignette"
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y
		var w := size.x
		var black := Color(XoriaPalette.BACKDROP, 0.0)
		var top := PackedColorArray([Color(black, 0.3), Color(black, 0.3), black, black])
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.28),
			Vector2(0, h * 0.28)]), top)
		var bottom := PackedColorArray([black, black, Color(black, 0.5), Color(black, 0.5)])
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.62), Vector2(w, h * 0.62), Vector2(w, h),
			Vector2(0, h)]), bottom)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
