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
var game_over: XoriaGameOverScreen
## First open: the name friends see.
var first_open: XoriaNameScreen
## A friend nearby: friends close by and saved games.
var nearby: XoriaNearbyScreen
## Can't find them?: codes.
var cant_find: XoriaCantFindScreen
## The friend in the open game walked out of reach.
var friend_away: XoriaFriendAwayScreen
## Explore: free flight with Back and the photo button.
var explore: XoriaExploreScreen
## Photo mode, over Explore: the world paused.
var photo: XoriaPhotoScreen
## A friend wants to play: shown over any screen, and over the game.
var invite: XoriaInviteBanner
## A quiet line at the top while a friend's link drops for a moment.
var reconnecting: Control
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
	add_child(XoriaUI.Vignette.new())
	title = XoriaTitleScreen.new()
	new_game = XoriaNewGameScreen.new()
	menu = XoriaMenuScreen.new()
	rules = XoriaRulesScreen.new()
	settings = XoriaSettingsScreen.new()
	game_over = XoriaGameOverScreen.new()
	first_open = XoriaNameScreen.new()
	nearby = XoriaNearbyScreen.new()
	friend_away = XoriaFriendAwayScreen.new()
	cant_find = XoriaCantFindScreen.new()
	explore = XoriaExploreScreen.new()
	photo = XoriaPhotoScreen.new()
	hud = XoriaHud.new()
	hud.visible = false
	add_child(hud)
	for s in all_screens():
		s.visible = false
		add_child(s)
	invite = XoriaInviteBanner.new()
	add_child(invite)
	reconnecting = _quiet_banner("Reconnecting…")
	add_child(reconnecting)
	rules.back_pressed.connect(func() -> void: show_screen(_rules_return))
	settings.back_pressed.connect(func() -> void: show_screen(_settings_return))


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
	pill.add_child(XoriaUI.label(text, 14, XoriaPalette.MUTED, 500))
	return dock


## Every screen that shows one at a time.
func all_screens() -> Array:
	return [title, new_game, menu, rules, settings, game_over, first_open, nearby, friend_away, cant_find,
		explore, photo]


## The UI's base size follows the window's shape: 1280 by 720 on wide screens,
## 390 wide in phone portrait, so text stays readable on a phone (UX spec,
## Layout). Each screen lays itself out for portrait or not.
var portrait := false


func _ready() -> void:
	get_tree().root.size_changed.connect(_fit_to_window)
	_fit_to_window()


func _fit_to_window() -> void:
	var root := get_tree().root
	var win := Vector2(root.size)
	var tall := win.x < win.y * 0.8
	root.content_scale_size = Vector2i(390, 700) if tall else Vector2i(1280, 720)
	if tall == portrait and is_node_ready():
		return
	portrait = tall
	for s in all_screens() + [hud, invite]:
		s.set_portrait(tall)


## Shows one screen (or none, for the play view).
func show_screen(screen: Control) -> void:
	for s in all_screens():
		s.visible = s == screen
	current = screen
	hud.visible = in_game and (screen == null)
	if screen and screen.has_method("on_shown"):
		screen.on_shown()


func show_rules(return_to: Control) -> void:
	_rules_return = return_to
	show_screen(rules)


func show_settings(return_to: Control) -> void:
	_settings_return = return_to
	show_screen(settings)


func hide_all() -> void:
	show_screen(null)
