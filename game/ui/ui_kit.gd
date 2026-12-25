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
## Reduced motion (main sets it from the settings): screens, switches and
## choices change at once instead of easing.
static var reduced_motion := false
## How long a switch, a choice or a screen takes to ease into place, seconds.
const EASE_TIME := 0.2


## Eases a number kept in node's meta `key` towards `to`, calling apply with
## each value on the way (and once at the end). Jumps straight there with
## reduced motion, or while the node isn't on screen, so nothing waits on a
## hidden or headless animation.
static func ease_value(node: Node, key: String, to: float, apply: Callable,
		time: float = EASE_TIME) -> void:
	var from := float(node.get_meta(key, to))
	var tween_key := key + "_tween"
	var old: Tween = node.get_meta(tween_key) if node.has_meta(tween_key) else null
	if old and old.is_valid():
		old.kill()
	var shown := node.is_inside_tree() and (not (node is CanvasItem) or (node as CanvasItem).is_visible_in_tree())
	if reduced_motion or not shown or is_equal_approx(from, to) or time <= 0.0:
		node.set_meta(key, to)
		apply.call(to)
		return
	var tw := node.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void:
		node.set_meta(key, v)
		apply.call(v), from, to, time)
	node.set_meta(tween_key, tw)


## a at t 0, b at t 1 (exactly, so the theme switch still recognises the
## colour), and a blend between.
static func mix(a: Color, b: Color, t: float) -> Color:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	return a.lerp(b, t)


## Fades a control in from clear, unless motion is reduced.
static func fade_in(c: CanvasItem, time: float = EASE_TIME) -> void:
	c.set_meta("fade", 0.0)
	c.modulate.a = 0.0 if not reduced_motion else 1.0
	ease_value(c, "fade", 1.0, func(v: float) -> void: c.modulate.a = v, time)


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
	# The chosen segment's fill is the thumb that slides between segments
	# (SegmentThumb), so the segment itself draws none.
	t.set_stylebox("pressed", "Segment", clear)
	t.set_stylebox("hover_pressed", "Segment", clear)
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


## Changes a round icon button's icon and what it says it does.
static func set_icon_button(b: Button, kind: int, tip: String) -> void:
	(b.get_meta("icon") as XoriaIcon).kind = kind
	b.tooltip_text = tip
	b.accessibility_name = tip


## A title in the display font (never below 24 px).
static func title(text: String, size: int = 44, bold: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", PAL.DISPLAY_FONT_BOLD if bold else PAL.DISPLAY_FONT)
	l.add_theme_font_size_override("font_size", maxi(size, PAL.DISPLAY_MIN_SIZE))
	l.add_theme_color_override("font_color", PAL.CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Keeps a wrapping label at least as wide as its longest word, so a crowded
## row never breaks a word in two. Call it again when the words change.
static func keep_words(l: Label) -> void:
	var font := l.get_theme_font("font")
	var widest := 0.0
	for word in l.text.split(" ", false):
		widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1,
			l.get_theme_font_size("font_size")).x)
	l.custom_minimum_size.x = ceilf(widest) + 1.0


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


## Keeps a panel (or card) no wider than its screen leaves room for: the
## preferred width, or the screen's width less 12 px each side on a narrower
## base (a 360 wide phone, or larger text, which shrinks the base). It follows
## the screen as it resizes.
static func keep_within(screen: Control, panel: Control, preferred: float) -> void:
	panel.set_meta("pref_w", preferred)
	if not screen.has_meta("keep_within"):
		screen.set_meta("keep_within", [] as Array[Control])
		screen.resized.connect(func() -> void:
			for p: Control in screen.get_meta("keep_within"):
				_apply_within(screen, p))
	var list: Array = screen.get_meta("keep_within")
	if not list.has(panel):
		list.append(panel)
	_apply_within(screen, panel)


static func _apply_within(screen: Control, panel: Control) -> void:
	if not is_instance_valid(panel):
		return
	var room := screen.size.x - 24.0 if screen.size.x > 0.0 else 9999.0
	panel.custom_minimum_size.x = minf(float(panel.get_meta("pref_w")), maxf(room, 160.0))


## A row of buttons that becomes a column where they do not fit side by side
## (larger text on a narrow screen).
static func stack_when_tight(row: BoxContainer) -> void:
	var refit := func() -> void: _fit_row.call_deferred(row)
	row.resized.connect(refit)
	row.item_rect_changed.connect(refit)
	row.tree_entered.connect(refit)
	for child: Control in row.get_children():
		child.minimum_size_changed.connect(refit)


static func _fit_row(node: Variant) -> void:
	# Untyped: the control may be gone by the time the deferred call runs.
	if not is_instance_valid(node) or not (node as Control).is_inside_tree():
		return
	var row: BoxContainer = node
	var need := -float(row.get_theme_constant("separation"))
	for child: Control in row.get_children():
		if child.visible:
			need += child.get_combined_minimum_size().x + row.get_theme_constant("separation")
	row.vertical = need > _room_for(row)


## The width the screen leaves for `c`, keeping its left margin on both sides
## and some room for a scroll bar.
static func _room_for(c: Control) -> float:
	var top := c
	while top.get_parent() is Control:
		top = top.get_parent() as Control
	return top.size.x - 2.0 * (c.global_position.x - top.global_position.x) - 10.0


## Lays a segmented control out in the room the screen leaves it: side by
## side, else with slim segments, else stacked. A segment holding a mark icon
## keeps room for it.
static func _fit_segments(node: Variant) -> void:
	# Untyped: the control may be gone by the time the deferred call runs.
	if not is_instance_valid(node) or not (node as Control).is_inside_tree():
		return
	var track: PanelContainer = node
	var row: BoxContainer = track.get_meta("row")
	var segs: Array = track.get_meta("segments")
	# The room is the whole screen (the topmost Control), with the same margin
	# at each side as the track has at its left.
	var top: Control = track
	while top.get_parent() is Control:
		top = top.get_parent()
	# A little less: a screen that scrolls keeps 8 px for its scroll bar.
	var room := top.size.x - 2.0 * (track.get_global_rect().position.x - top.get_global_rect().position.x) - 10.0
	row.vertical = false
	for pad in [-1, 6]:
		for b in segs:
			_set_segment_pad(b, pad)
		if track.get_combined_minimum_size().x <= room:
			return
	# Still too wide: stacked, with the slim pads (they keep the words in).
	row.vertical = true


## Pads a segment's words with `pad` on each side, or the theme's own for -1.
## A segment with a mark icon keeps more at both ends.
static func _set_segment_pad(b: Button, pad: int) -> void:
	var icon := false
	for c in b.get_children():
		icon = icon or c is XoriaIcon
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		if pad < 0:
			b.remove_theme_stylebox_override(state)
			continue
		var box := theme().get_stylebox(state, "Segment").duplicate() as StyleBoxFlat
		box.content_margin_left = maxi(pad, ICON_EDGE) if icon else pad
		box.content_margin_right = maxi(pad, ICON_EDGE) if icon else pad
		b.add_theme_stylebox_override(state, box)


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
	# Round the ends of one 44 px row; stacked segments then make a rounded
	# panel rather than an oval.
	box.set_corner_radius_all(27)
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
	# However long the words or large the text, the segments never run off
	# the screen: they slim down, then stack.
	var refit := func() -> void: _fit_segments.call_deferred(track)
	track.resized.connect(refit)
	track.item_rect_changed.connect(refit)
	for b in segments:
		b.minimum_size_changed.connect(refit)
	track.tree_entered.connect(refit)
	var thumb := SegmentThumb.new(row, segments)
	track.add_child(thumb)
	track.set_meta("thumb", thumb)
	return track


## How far a mark icon stays in from a segment's rounded end.
const ICON_EDGE := 14
## Extra space between a mark icon and its words.
const ICON_GAP := 4.0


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
		# The icon takes the place of the spaces before the words.
		icon.position = Vector2(maxf((b.size.x - w) * 0.5, float(ICON_EDGE)) - ICON_GAP, (b.size.y - 18) * 0.5))


## A dark overlay over the world, behind a screen's panel.
## The group every screen's dimming wash (overlay) is in.
const BACKDROP_GROUP := "xoria_backdrop"


static func overlay(parent: Control, alpha: float = 0.55) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(PAL.BACKDROP, alpha)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Screens stretch it back out past the notch and the home bar, so the
	# dimmed world doesn't stop in a hard line at the safe area.
	bg.add_to_group(BACKDROP_GROUP)
	parent.add_child(bg)
	return bg


## A scroll cuts off whatever reaches past it, a panel's soft shadow too, in
## a hard line that shows as a pale bar beside the panel. This one cuts only
## when there is something to scroll.
static func clip_only_to_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	var fit := func() -> void: scroll.clip_contents = bar.max_value > bar.page + 0.5
	bar.changed.connect(fit)
	fit.call()
	_let_drags_through(scroll)


## A finger's drag only reaches the scroll through controls that pass it on,
## so the panels, rows and buttons inside do, those added later too. A tap
## still presses; a drag cancels it. Sliders and text fields keep their drags.
static func _let_drags_through(node: Node) -> void:
	if node is Control and not (node is ScrollContainer or node is Range or node is LineEdit):
		if node.mouse_filter == Control.MOUSE_FILTER_STOP:
			node.mouse_filter = Control.MOUSE_FILTER_PASS
	if not node.child_entered_tree.is_connected(_let_drags_through):
		node.child_entered_tree.connect(_let_drags_through)
	for child in node.get_children():
		_let_drags_through(child)


## Lets what a full-screen container centres scroll where the screen is too
## short for it (larger text, a short window), so nothing is cut off at the
## bottom. Returns the scroll, which takes the container's place.
static func scroll_when_tall(holder: Control) -> ScrollContainer:
	var parent := holder.get_parent()
	var scroll := ScrollContainer.new()
	clip_only_to_scroll(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	scroll.follow_focus = true
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(scroll)
	parent.move_child(scroll, holder.get_index())
	parent.remove_child(holder)
	scroll.add_child(holder)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return scroll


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
	scroll_when_tall(centre)
	return col


## The title wordmark (see XoriaLogo). `size` is the height of the letters.
static func logo(size: int = 140, _sub_em: float = 0.38) -> Control:
	return XoriaLogo.new(size)


## A dark wash at the top and bottom of the screen, so the UI reads over the
## world: about 30% at the top and 50% at the bottom. The Dark theme only: in
## the Light theme the backdrop is cream, which would wash the world out, and
## the light glass reads without it.
class Vignette:
	extends Control

	static func shows() -> bool:
		return XoriaPalette.dark

	func _init() -> void:
		name = "Vignette"
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y
		var w := size.x
		if not shows():
			return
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


## The chosen segment's dark pill, drawn under the segments' words, that
## slides from one segment to the next when the choice changes (and jumps
## with reduced motion). The words ease from soft to ink as it passes.
class SegmentThumb:
	extends Node

	const P = preload("res://game/ui/palette.gd")

	var row: BoxContainer
	var segments: Array[Button] = []
	## Where the pill is, in the row's coordinates.
	var rect := Rect2()

	func _init(p_row: BoxContainer, p_segments: Array[Button]) -> void:
		name = "Thumb"
		row = p_row
		segments = p_segments
		row.draw.connect(_draw_thumb)
		for b in segments:
			b.toggled.connect(func(on: bool) -> void:
				if on:
					move_to(b))
			# Any segment, not only the chosen one: a neighbour laid out later
			# would keep the colour of a moment when the pill still covered it.
			b.item_rect_changed.connect(snap)

	func _ready() -> void:
		snap.call_deferred()

	## The chosen segment, or null.
	func chosen() -> Button:
		for b in segments:
			if b.button_pressed:
				return b
		return null

	## Straight to the chosen segment (a layout change, or no animation).
	func snap() -> void:
		var b := chosen()
		if b == null:
			return
		if has_meta("slide_tween"):
			var old: Tween = get_meta("slide_tween")
			if old and old.is_valid():
				if old.is_running():
					return # it slides to the new place itself
		rect = b.get_rect()
		_colour_words()
		row.queue_redraw()

	## Slides to b.
	func move_to(b: Button) -> void:
		var from := rect
		var to := b.get_rect()
		if from.size == Vector2.ZERO:
			from = to
		set_meta("slide", 0.0)
		XoriaUI.ease_value(self, "slide", 1.0, func(t: float) -> void:
			var target := b.get_rect()
			rect = target if t >= 1.0 else Rect2(from.position.lerp(target.position, t),
				from.size.lerp(target.size, t))
			_colour_words()
			row.queue_redraw())

	## Each segment's words: ink where the pill covers it, soft elsewhere.
	func _colour_words() -> void:
		var area := rect.get_area()
		for b in segments:
			if b.disabled:
				_plain(b)
				continue
			var cover := 0.0
			var r := b.get_rect()
			if area > 0.0 and r.get_area() > 0.0:
				cover = clampf(rect.intersection(r).get_area() / r.get_area(), 0.0, 1.0)
			# At rest the theme's own colours apply.
			if (b.button_pressed and cover > 0.999) or (not b.button_pressed and cover < 0.001):
				_plain(b)
				continue
			var c := XoriaUI.mix(P.SOFT, P.INK, cover)
			for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
					"font_hover_pressed_color"]:
				b.add_theme_color_override(key, c)

	## Back to the theme's own colours (so High contrast and theme changes
	## reach the words).
	func _plain(b: Button) -> void:
		for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
				"font_hover_pressed_color"]:
			b.remove_theme_color_override(key)

	func _draw_thumb() -> void:
		if chosen() == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		row.draw_style_box(XoriaUI.pill(P.PRIMARY, P.PRIMARY), rect)
