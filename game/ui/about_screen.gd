class_name XoriaAboutScreen
extends Control
## About (opens from Settings): one glass panel in the middle with a Close
## button at the top right. The app icon, the name, the version and the
## copyright; a line to the nightly builds and who made the game. Then the
## source and its licence, the privacy policy and the asset record, the age
## ratings in the Google Play build (XoriaAgeRatings), thanks to the testers
## (XoriaTesters), and the
## OmniShip Labs footer. The name is the Xoria wordmark. It follows the About window of the studio's other
## apps (decision, 20 Dec). Every link opens in the browser, through
## link_pressed, so the screen never leaves the game by itself.

signal back_pressed
## A link was pressed: open this address in the browser.
signal link_pressed(url: String)

const ICON := preload("res://assets/ui/logo/icon.svg")
## The wordmark with only the name (no ULTIMATE TIC TAC TOE line), for dark
## and light glass (art/brand/make_logo.py).
const WORDMARK_ON_DARK := "res://assets/ui/logo/wordmark-name-on-dark.svg"
const WORDMARK_ON_LIGHT := "res://assets/ui/logo/wordmark-name-on-light.svg"
const STUDIO_MARK := preload("res://assets/ui/studio/omniship-mark.svg")
## The studio's orange, for its tagline in the footer (as on the studio card).
const STUDIO_ORANGE := XoriaStudioCard.ORANGE

const REPO_URL := "https://github.com/omniship-labs/xoria"
const RELEASES_URL := "https://github.com/omniship-labs/xoria/releases"
const PRIVACY_URL := "https://xoria.omniship.dev/about/privacy/"
const CREDITS_URL := "https://github.com/omniship-labs/xoria/blob/main/LICENSING.md"
const MAKER_URL := "https://m.halinge.in"
const STUDIO_URL := "https://omniship.dev"
const YEAR := 2026

var close_button: Button
## The name as the Xoria wordmark, its Light or Dark version.
var wordmark: Wordmark
var version_label: Label
## The testers thanked, on one line or more (XoriaTesters).
var testers_label: Label
## The age ratings, a pill each; null in a build they don't belong to.
var ratings: HFlowContainer
## Each link button by the address it opens, in the order they show.
var links := {}

var _panel: PanelContainer
var _col: VBoxContainer
var _portrait := false
var _short := false


## rated: show the age ratings (only the Google Play build has them).
func _init(rated: bool = XoriaAgeRatings.shown()) -> void:
	name = "About"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	# Where the screen is too short for the panel (a phone held sideways) it
	# scrolls, by a drag of the finger too.
	var scroll := ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	add_child(scroll)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(centre)
	_panel = XoriaUI.glass_panel(28, 18, 30)
	centre.add_child(_panel)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 4)
	_panel.add_child(_col)

	_build_hero()
	_col.add_child(_divider())
	_build_sections(rated)
	_col.add_child(_divider())
	_build_footer()
	_portrait = true
	set_portrait(false)


## The icon, the name, the version, the copyright, the nightly builds and who
## made it, centred.
func _build_hero() -> void:
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	_col.add_child(top)
	close_button = XoriaUI.icon_button(XoriaIcon.CLOSE, "Close")
	close_button.focus_mode = Control.FOCUS_ALL
	close_button.pressed.connect(func() -> void: back_pressed.emit())
	top.add_child(close_button)

	var icon := TextureRect.new()
	icon.name = "AppIcon"
	icon.texture = ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(88, 88)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_meta(XoriaThemeSwitch.FIXED, true)
	# The icon sits a little into the space beside Close, as on the other apps.
	var lift := MarginContainer.new()
	lift.add_theme_constant_override("margin_top", -30)
	lift.add_child(icon)
	_col.add_child(lift)

	wordmark = Wordmark.new(46)
	_col.add_child(wordmark)
	version_label = _centred(version_text(), 14, XoriaPalette.MUTED, 500)
	version_label.name = "Version"
	_col.add_child(version_label)
	_col.add_child(_centred("© %d OmniShip Labs" % YEAR, 14, XoriaPalette.MUTED))
	_col.add_child(_centred_row([
		_words("Also try the nightly builds,", 14, XoriaPalette.MUTED),
		link("get them here", RELEASES_URL, "Nightly builds"),
	]))
	var heart := XoriaIcon.new(XoriaIcon.HEART)
	heart.colour = XoriaPalette.DANGER
	heart.custom_minimum_size = Vector2(18, 18)
	heart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heart.accessibility_name = "love"
	_col.add_child(_centred_row([
		_words("Created with", 15, XoriaPalette.SOFT),
		heart,
		_words("by", 15, XoriaPalette.SOFT),
		link("MJ", MAKER_URL, "MJ's website"),
	]))


## Source and licence, Legal, the age ratings where they belong, then the
## testers: a small spaced heading over a row.
func _build_sections(rated: bool) -> void:
	_col.add_child(_heading("Source and licence"))
	var source := HBoxContainer.new()
	var free := _words("Open source · AGPL-3.0", 15, XoriaPalette.CREAM)
	free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.add_child(free)
	source.add_child(link("GitHub", REPO_URL, "Source code on GitHub"))
	_col.add_child(source)

	# The privacy policy, and the asset record: every asset, font and tool with its
	# source and licence (LICENSING.md), side by side as on the other apps,
	# or one above the other where large text leaves no room.
	_col.add_child(_heading("Legal"))
	var legal := HFlowContainer.new()
	legal.add_child(link("Privacy policy", PRIVACY_URL, "Privacy policy"))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legal.add_child(gap)
	legal.add_child(link("Assets and licences", CREDITS_URL, "Assets and licences: every asset, font and tool and its licence"))
	_col.add_child(legal)

	if rated:
		_col.add_child(_heading("Age ratings"))
		ratings = HFlowContainer.new()
		ratings.name = "AgeRatings"
		ratings.add_theme_constant_override("h_separation", 6)
		ratings.add_theme_constant_override("v_separation", 6)
		for rating in XoriaAgeRatings.RATINGS:
			ratings.add_child(_tag(rating))
		_col.add_child(ratings)

	_col.add_child(_heading("Our first explorers"))
	testers_label = XoriaUI.label(XoriaTesters.thanks(), 15, XoriaPalette.CREAM)
	testers_label.name = "Testers"
	_col.add_child(testers_label)


## The studio: its mark, "An OmniShip Labs project" and the tagline in its
## orange. The whole footer is one button to the studio's site.
func _build_footer() -> void:
	var b := Button.new()
	b.name = "Studio"
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(0, 52)
	b.accessibility_name = "An OmniShip Labs project, omniship.dev"
	b.tooltip_text = "omniship.dev"
	_flat(b)
	# The mark sits beside the words, or above them where both do not fit.
	var row := BoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var mark := TextureRect.new()
	mark.texture = STUDIO_MARK
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(34, 34)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.set_meta(XoriaThemeSwitch.FIXED, true)
	row.add_child(mark)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var by := _words("An OmniShip Labs project", 15, XoriaPalette.SOFT, 500)
	by.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(by)
	var tag := Label.new()
	tag.text = "OPEN MEETS NEW IDEAS"
	tag.add_theme_font_override("font", XoriaPalette.spaced(XoriaPalette.reading(600), 0.18, 11))
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", STUDIO_ORANGE)
	tag.set_meta(XoriaThemeSwitch.FIXED, true)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(tag)
	var fit := func() -> void:
		var beside: float = mark.custom_minimum_size.x + 12 + words.get_combined_minimum_size().x + 24
		# The panel's width less its padding.
		var room := minf(size.x - 24.0, _panel.custom_minimum_size.x) - 60.0
		row.vertical = size.x > 0.0 and beside > room
		var need := row.get_combined_minimum_size()
		b.custom_minimum_size = Vector2(need.x + 24, maxf(52, need.y + 8))
	row.minimum_size_changed.connect(fit)
	resized.connect(fit)
	fit.call()
	b.pressed.connect(func() -> void: link_pressed.emit(STUDIO_URL))
	links[STUDIO_URL] = b
	_col.add_child(b)


## The version this build was stamped with, as the stores show it: "Version
## 0.2.0 (600333)", the plain version and the build number, which CI stamps
## into the project settings of every build, the website's too
## (tools/ci/stamp_version.py). The number counts the merges on main, so the
## same number means the same code. A pull request's build has none and shows
## its whole version; run from source, a plain word.
static func version_text(stamped: Variant = null, build: Variant = null, short: Variant = null) -> String:
	var v := _setting("version", stamped)
	var code := _setting("build", build)
	var plain := _setting("short_version", short)
	if plain.is_empty():
		var m := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+").search(v)
		plain = m.get_string() if m else ""
	if not code.is_empty() and not plain.is_empty():
		return "Version %s (%s)" % [plain, code]
	return "Version " + v if not v.is_empty() else "Built from source"


static func _setting(key: String, given: Variant) -> String:
	if given != null:
		return str(given).strip_edges()
	return str(ProjectSettings.get_setting("application/config/" + key, "")).strip_edges()


## The Xoria wordmark: X and O drawn as the game's cross and ring, RIA in
## Almendra, in its version for the theme showing (dark glass or light
## glass). Both are drawn from the SVG at twice the size they show, so they
## stay sharp, and it redraws when the theme changes.
class Wordmark:
	extends Control

	var on_dark: Texture2D
	var on_light: Texture2D

	func _init(height: int) -> void:
		name = "Wordmark"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		accessibility_name = "Xoria"
		on_dark = _drawn(WORDMARK_ON_DARK, height)
		on_light = _drawn(WORDMARK_ON_LIGHT, height)
		custom_minimum_size = Vector2(on_dark.get_width(), on_dark.get_height()) * 0.5

	static func _drawn(path: String, height: int) -> Texture2D:
		var svg := FileAccess.get_file_as_string(path)
		var img := Image.new()
		# The art is 203 units tall: draw it at twice the height it shows.
		img.load_svg_from_string(svg, height * 2.0 / 203.0)
		return ImageTexture.create_from_image(img)

	## The version drawn now: the dark-glass one in Dark, else the light one.
	func shown() -> Texture2D:
		return on_dark if XoriaPalette.dark else on_light

	func _draw() -> void:
		draw_texture_rect(shown(), Rect2(Vector2.ZERO, size), false)


## A link: its words in the strong text colour and semibold, with a small
## arrow in the cool blue, at least 44 px tall so it is easy to tap. It asks
## for `url` to open in the browser. (The blue alone is too faint for words on
## the Light glass, so only the arrow carries it.)
func link(text: String, url: String, spoken: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(XoriaUI.MIN_TOUCH, XoriaUI.MIN_TOUCH)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.accessibility_name = spoken
	b.accessibility_description = "Opens in your browser"
	b.tooltip_text = url.trim_prefix("https://")
	_flat(b)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var words := XoriaUI.label(text, 15, XoriaPalette.CREAM, 600)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var arrow := XoriaUI.label("↗", 14, XoriaPalette.CROSS, 600)
	arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)
	var fit := func() -> void:
		b.custom_minimum_size.x = maxf(XoriaUI.MIN_TOUCH, row.get_combined_minimum_size().x + 8)
	row.minimum_size_changed.connect(fit)
	fit.call()
	b.pressed.connect(func() -> void: link_pressed.emit(url))
	links[url] = b
	return b


## No pill behind a link or the footer: only a soft wash on hover and the
## focus ring from the keyboard.
static func _flat(b: Button) -> void:
	var clear := StyleBoxFlat.new()
	clear.bg_color = Color(0, 0, 0, 0)
	var hover := clear.duplicate() as StyleBoxFlat
	hover.bg_color = Color(XoriaPalette.CREAM, 0.06)
	hover.set_corner_radius_all(12)
	var focus := XoriaUI.pill(Color(0, 0, 0, 0), XoriaPalette.FOCUS, 0)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(12)
	focus.draw_center = false
	b.add_theme_stylebox_override("normal", clear)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", focus)


func _heading(text: String) -> Control:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_child(XoriaUI.section(text))
	return pad


## Words in a small quiet pill that can't be pressed.
func _tag(text: String) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := XoriaUI.pill(XoriaPalette.TRACK, XoriaPalette.TRACK_EDGE, 10)
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	tag.add_theme_stylebox_override("panel", box)
	var words := _words(text, 13, XoriaPalette.SOFT, 500)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.add_child(words)
	return tag


func _words(text: String, size: int, colour: Color, weight: int = 400) -> Label:
	var l := XoriaUI.label(text, size, colour, weight)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _centred(text: String, size: int, colour: Color, weight: int = 400) -> Label:
	var l := XoriaUI.label(text, size, colour, weight)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A centred row of words, icons and links that keep to one line each.
## Words and links centred on one line, broken onto a second where they do
## not fit.
func _centred_row(parts: Array) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 4)
	for p in parts:
		if p is Label:
			(p as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(p)
	return row


func _divider() -> Control:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 4)
	var line := ColorRect.new()
	line.color = XoriaPalette.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(line)
	return pad


## Phone portrait: the panel fits the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	_lay_out()


## A phone held sideways: the same panel, scrolling where it is too tall.
func set_short(on: bool) -> void:
	_short = on
	_lay_out()


func _lay_out() -> void:
	XoriaUI.keep_within(self, _panel, 366.0 if _portrait else 440.0)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 22 if _portrait else 30
		box.content_margin_right = 22 if _portrait else 30
		box.content_margin_top = 14 if _portrait or _short else 18
		box.content_margin_bottom = 14 if _portrait or _short else 18


func on_shown() -> void:
	close_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		back_pressed.emit()
		get_viewport().set_input_as_handled()
