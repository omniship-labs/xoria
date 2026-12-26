class_name XoriaScreens
extends Control
## Holds every screen and shows one at a time over the world (UX spec, How
## players move between screens). Screens are Control scenes with no layout
## that needs the whole screen, so they can also live on a panel in 3D.

var title: XoriaTitleScreen
var new_game: XoriaNewGameScreen
var menu: XoriaMenuScreen
var rules: XoriaRulesScreen
var settings: XoriaSettingsScreen
## About: version, licence, privacy and credits, from Settings.
var about: XoriaAboutScreen
## Achievements and win rates, from the title (issue #331).
var achievements: XoriaAchievementsScreen
var game_over: XoriaGameOverScreen
## First open: the name friends see.
var first_open: XoriaNameScreen
## Play online: friends ready to play, games with friends, invites.
var nearby: XoriaNearbyScreen
## Can't find them?: codes.
var cant_find: XoriaCantFindScreen
## Invite sent: the code to read out while waiting for the friend.
var far_sent: XoriaFarSentScreen
## The friend in the open game walked out of reach.
var friend_away: XoriaFriendAwayScreen
## Explore: free flight with Back and the photo button.
var explore: XoriaExploreScreen
## Photo mode, over Explore: the world paused.
var photo: XoriaPhotoScreen
## A friend wants to play: shown over any screen, and over the game.
var invite: XoriaInviteBanner
## An achievement just earned (issue #331): a toast at the top.
var toast: XoriaAchievementToast
## A quiet line at the top while a friend's link drops for a moment.
var reconnecting: Control
## A quiet line above the play buttons while a friend far away takes their turn.
var far_turn: Control
## What a character says, or a line of help, over the play view.
var speech: XoriaSpeech
## Frames a second, for measuring on a phone (three-finger tap or F3).
var frame_meter: XoriaFrameMeter
var connection_log: XoriaConnectionLogPanel
## What each part of the picture costs on this device, from the frame meter.
var performance_check: XoriaPerformanceCheck
var pause_log: XoriaPauseLog
## The in-game bar. Shown under Game over too, hidden on every other screen.
var hud: XoriaHud
var current: Control
var in_game := false
## Where Rules goes back to.
var _rules_return: Control
## Where Settings goes back to.
var _settings_return: Control


func _init() -> void:
	name = "Screens"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = XoriaUI.theme()
	# A dark wash at the top and bottom, so the UI reads over the world.
	_vignette = XoriaUI.Vignette.new()
	add_child(_vignette)
	title = XoriaTitleScreen.new()
	new_game = XoriaNewGameScreen.new()
	menu = XoriaMenuScreen.new()
	rules = XoriaRulesScreen.new()
	settings = XoriaSettingsScreen.new()
	about = XoriaAboutScreen.new()
	achievements = XoriaAchievementsScreen.new()
	game_over = XoriaGameOverScreen.new()
	first_open = XoriaNameScreen.new()
	nearby = XoriaNearbyScreen.new()
	friend_away = XoriaFriendAwayScreen.new()
	cant_find = XoriaCantFindScreen.new()
	far_sent = XoriaFarSentScreen.new()
	explore = XoriaExploreScreen.new()
	photo = XoriaPhotoScreen.new()
	performance_check = XoriaPerformanceCheck.new()
	pause_log = XoriaPauseLog.new()
	add_child(pause_log)
	performance_check.play = pause_log
	hud = XoriaHud.new()
	hud.visible = false
	add_child(hud)
	for s in all_screens():
		s.visible = false
		add_child(s)
	speech = XoriaSpeech.new()
	add_child(speech)
	invite = XoriaInviteBanner.new()
	title.bar_resized.connect(_place_invite)
	add_child(invite)
	toast = XoriaAchievementToast.new()
	add_child(toast)
	reconnecting = _quiet_banner("Reconnecting…")
	add_child(reconnecting)
	far_turn = _quiet_banner("")
	far_turn.add_theme_constant_override("margin_top", 0)
	far_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	far_turn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	far_turn.add_theme_constant_override("margin_bottom", 84)
	add_child(far_turn)
	frame_meter = XoriaFrameMeter.new()
	add_child(frame_meter)
	connection_log = XoriaConnectionLogPanel.new()
	add_child(connection_log)
	frame_meter.connection_log_pressed.connect(connection_log.open)
	rules.back_pressed.connect(_close_rules)
	settings.back_pressed.connect(func() -> void: show_screen(_settings_return))
	settings.about_pressed.connect(func() -> void: show_screen(about))
	about.back_pressed.connect(func() -> void: show_screen(settings))


func _quiet_banner(text: String) -> Control:
	var dock := MarginContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	dock.add_theme_constant_override("margin_top", 84)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.visible = false
	var pill := XoriaUI.glass_panel(999, 8, 18)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(pill)
	var words := XoriaUI.label(text, 14, XoriaPalette.MUTED, 500)
	pill.add_child(words)
	dock.set_meta("label", words)
	dock.resized.connect(func() -> void: _fit_banner(dock))
	_fit_banner(dock)
	return dock


## A wrapping label in a pill that hugs its words has no width of its own and
## would break after every letter: it gets its words' width, or what the
## screen leaves where they are longer.
func _fit_banner(dock: Control) -> void:
	var words: Label = dock.get_meta("label")
	var font := words.get_theme_font("font")
	var wide := ceilf(font.get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		words.get_theme_font_size("font_size")).x) + 1.0
	if dock.size.x > 0.0:
		wide = minf(wide, dock.size.x - 60.0)
	words.custom_minimum_size.x = wide


## Shows the quiet far-away turn line with this text, or hides it ("").
func show_far_turn(text: String) -> void:
	(far_turn.get_meta("label") as Label).text = text
	_fit_banner(far_turn)
	far_turn.visible = not text.is_empty()


## Every screen that shows one at a time.
func all_screens() -> Array:
	return [title, new_game, menu, rules, settings, game_over, first_open, nearby, friend_away, cant_find,
		far_sent, explore, photo, achievements, about, performance_check]


## The UI's base size follows the window's shape: 1280 by 720 on wide screens,
## 390 wide in phone portrait, so text stays readable on a phone (UX spec,
## Layout); tablets and opened foldables get a base that grows with the screen
## (XoriaLayoutFit). Each screen lays itself out for portrait or not.
var portrait := false
## A tablet or opened foldable held upright: portrait, but the screens keep
## their wide layouts, which have the room there.
var big := false
## The in-game controls are stacked, as on a phone held upright (XoriaHud).
var stacked_controls := false
## A phone held sideways: the wide layouts on a short base (XoriaLayoutFit),
## and screens that need it pull in to fit its height.
var short := false
var _dp_per_px := 0.0
## Space kept clear of notches, camera holes and the home bar, in UI pixels
## (left, top, right, bottom). The world and the dark wash still fill the
## whole screen; every screen and the in-game bar sit inside.
var safe_insets := Vector4.ZERO
## UI pixels kept free under the world, above a half-open fold (tabletop).
var fold_world_bottom := 0.0
## UI pixels kept free left (x) and right (y) of the world, whose side of a
## book half open, or of two screens, is the one the UI is not on.
var fold_world_sides := Vector2.ZERO
## UI pixels the on-screen keyboard covers at the bottom (0 when it is down).
## Screens end above it, and screens with text boxes get set_keyboard_open().
var keyboard_inset := 0.0
var _ui_scale := 1.0
var _keyboard_px := -1
var _has_virtual_keyboard := (
	DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)
	and OS.has_feature("mobile"))
## What the device says is covered at each edge, when last looked at.
var _covered_px := Vector4.ZERO
## How much bigger the interface draws (Settings, Text size): 1, 1.15 or 1.3.
var text_scale := 1.0:
	set(v):
		if is_equal_approx(v, text_scale):
			return
		text_scale = v
		XoriaUI.text_scale = v
		if is_node_ready():
			_fit_to_window()
		for s in all_screens():
			if s.has_method("fit_text"):
				s.fit_text()
## The fold moved, opened or closed, the clock and home bar take another part
## of the screen, or the in-game controls went from stacked to side by side or
## back: the camera reframes the world.
signal room_changed
## Another screen is about to show; dimmed when a wash covers the world.
signal screen_changing(dimmed: bool)
var _vignette: Control


func _ready() -> void:
	get_tree().root.size_changed.connect(_fit_to_window)
	_fit_to_window()


func _process(_delta: float) -> void:
	# Desktop and web have no on-screen keyboard (asking logs an error).
	if not _has_virtual_keyboard:
		return
	# The clock, home bar or an iPad window's buttons can move with no resize.
	var covered := XoriaLayoutFit.device_safe_insets_px()
	if covered != _covered_px:
		_covered_px = covered
		_fit_to_window()
	var px := DisplayServer.virtual_keyboard_get_height()
	if px != _keyboard_px:
		set_keyboard_height_px(px)


## The keyboard is now px screen pixels tall (0 = hidden). The screens' room
## ends above it and each screen that has a text box compacts itself, so the
## box and its buttons stay in view without scrolling.
func set_keyboard_height_px(px: int) -> void:
	_keyboard_px = px
	keyboard_inset = maxf(px / _ui_scale - safe_insets.w, 0.0) if px > 0 else 0.0
	offset_bottom = -safe_insets.w - keyboard_inset
	_stretch_backdrops()
	for s in all_screens():
		if s.has_method("set_keyboard_open"):
			s.set_keyboard_open(keyboard_inset > 0.0)


func _fit_to_window() -> void:
	var root := get_tree().root
	var win := Vector2(root.size)
	var fold := XoriaLayoutFit.device_fold()
	var folded := XoriaLayoutFit.fold_layout(win, fold.rect, fold.half_open)
	var f: Vector4 = folded.insets
	# Tabletop: the world has the upper half, and the play controls, the pause
	# menu and Game over the lower one; the longer screens need it all.
	if f.y > 0.0 and not (in_game and (current == null or current == menu or current == game_over)):
		folded = {"insets": Vector4.ZERO, "world_bottom": 0.0, "world_sides": Vector2.ZERO}
		f = Vector4.ZERO
	# The layout is picked for the part of the screen the UI gets: one of two
	# screens, or one side of a book half open. Then the base is widened to
	# the whole window at the same scale, and the fold insets keep it clear.
	# On a phone the parts under the clock and the home bar don't count either.
	# The density is read each time: a foldable's two screens can differ.
	_dp_per_px = XoriaLayoutFit.device_dp_per_px()
	var pane := XoriaLayoutFit.free_pane(win, _dp_per_px, f, XoriaLayoutFit.device_safe_insets_px())
	var fit := XoriaLayoutFit.pick(pane, _dp_per_px)
	var base: Vector2i = fit.base
	# Larger text: a smaller base, so the whole interface draws bigger.
	if text_scale > 1.0:
		base = Vector2i(roundi(base.x / text_scale), roundi(base.y / text_scale))
	base = XoriaLayoutFit.widen(base, pane, win)
	var tall: bool = fit.portrait
	var is_short: bool = fit.get("short", false)
	var is_big: bool = fit.get("big", false)
	root.content_scale_size = base
	_fit_to_safe_area(win, base, folded)
	hud.set_tabletop(folded.world_bottom > 0.0)
	menu.set_tabletop(folded.world_bottom > 0.0)
	if tall != portrait or is_short != short or is_big != big or not is_node_ready():
		set_portrait(tall, is_short, is_big)
	var shown := pane / XoriaLayoutFit.ui_scale(win, base)
	var stacked := (portrait and not big) or XoriaHud.stacks(shown)
	if stacked != stacked_controls:
		stacked_controls = stacked
		room_changed.emit()


## Lays every screen out for phone portrait, a phone held sideways (short),
## a tablet held upright (big) or neither.
func set_portrait(tall: bool, is_short := false, is_big := false) -> void:
	portrait = tall
	short = is_short and not tall
	big = is_big and tall
	for s in all_screens() + [hud, speech, invite, toast]:
		s.set_portrait(tall and not big)
		if s.has_method("set_short"):
			s.set_short(short)


## Pulls the screens in from notches, the home bar and a fold. The phone
## reports the new safe area when it turns, so this runs on every resize; a
## fold plugin calls refit() when the hinge moves.
func refit() -> void:
	_fit_to_window()


## Pulls the screens in from notches, the home bar and a fold (screen pixels
## in folded.insets), and tells the camera how much room a tabletop fold
## leaves under the world.
func _fit_to_safe_area(win: Vector2, base: Vector2i, folded: Dictionary) -> void:
	var px := XoriaLayoutFit.device_safe_insets_px()
	var f: Vector4 = folded.insets
	px = Vector4(maxf(px.x, f.x), maxf(px.y, f.y), maxf(px.z, f.z), maxf(px.w, f.w))
	var scale := XoriaLayoutFit.ui_scale(win, base)
	var insets_before := safe_insets
	safe_insets = px / scale
	_ui_scale = scale
	var bottom: float = folded.world_bottom / scale
	var sides: Vector2 = folded.world_sides / scale
	if not is_equal_approx(bottom, fold_world_bottom) or not sides.is_equal_approx(fold_world_sides) \
			or not insets_before.is_equal_approx(safe_insets):
		fold_world_bottom = bottom
		fold_world_sides = sides
		room_changed.emit()
	offset_left = safe_insets.x
	offset_top = safe_insets.y
	offset_right = -safe_insets.z
	offset_bottom = -safe_insets.w - keyboard_inset
	# The wash reaches back out to the screen's edges.
	_vignette.offset_left = -safe_insets.x
	_vignette.offset_top = -safe_insets.y
	_vignette.offset_right = safe_insets.z
	_vignette.offset_bottom = safe_insets.w
	_stretch_backdrops()


## Each screen's wash reaches out to the screen's edges too, under the clock
## and the home bar, instead of stopping in a line at the safe area.
func _stretch_backdrops() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(XoriaUI.BACKDROP_GROUP):
		var bg := node as Control
		if bg == null or not is_ancestor_of(bg):
			continue
		bg.offset_left = -safe_insets.x
		bg.offset_top = -safe_insets.y
		bg.offset_right = safe_insets.z
		bg.offset_bottom = safe_insets.w + keyboard_inset
	# With the keyboard up the list ends above it.
	settings.set_home_bar(0.0 if keyboard_inset > 0.0 else safe_insets.w)


## Shows one screen (or none, for the play view).
func show_screen(screen: Control) -> void:
	screen_changing.emit(screen != null and _backdrop_of(screen) != null)
	var was := current
	for s in all_screens():
		s.visible = s == screen
	current = screen
	_place_invite()
	if screen and screen != was:
		_ease_in(screen, was)
	hud.visible = in_game and (screen == null)
	# A tabletop fold splits only the play view, so going in or out of it
	# re-fits.
	if is_node_ready():
		_fit_to_window()
	if screen and screen.has_method("on_shown"):
		screen.on_shown()


## A friend's invite shows on the title and on Play online only, so it never
## covers a menu or a game; elsewhere it waits. It sits low, above the title's
## buttons, and leaves the headings clear.
func _place_invite() -> void:
	invite.allowed = current == title or current == nearby
	invite.set_above(title.bar_reach() + 8.0 if current == title else 12.0)


## A screen fades in rather than popping up. Going from one dimmed screen
## to another, the dimming stays put and only the panel fades, so the world
## behind doesn't flash. The title, Explore and photo mode bring themselves in.
func _ease_in(screen: Control, was: Control) -> void:
	if screen in [title, explore, photo, performance_check]:
		return
	var dim := _backdrop_of(screen)
	if was != null and _backdrop_of(was) != null and dim != null:
		for c in screen.get_children():
			if c != dim and c is CanvasItem and (c as CanvasItem).visible:
				XoriaUI.fade_in(c)
	else:
		XoriaUI.fade_in(screen)


## A screen's dimming wash, or null.
func _backdrop_of(screen: Control) -> Node:
	for c in screen.get_children():
		if c.is_in_group(XoriaUI.BACKDROP_GROUP):
			return c
	return null


func show_rules(return_to: Control) -> void:
	_rules_return = return_to
	show_screen(rules)


func _close_rules() -> void:
	show_screen(_rules_return)


func show_settings(return_to: Control) -> void:
	_settings_return = return_to
	# A phone opens Settings on its list of sections.
	settings.open_section = ""
	show_screen(settings)


func hide_all() -> void:
	show_screen(null)
