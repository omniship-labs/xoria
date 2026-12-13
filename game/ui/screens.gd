class_name XoriaScreens
extends Control
## Holds every screen and shows one at a time over the world (UX spec, How
## players move between screens). Screens are Control scenes with no layout
## that needs the whole screen, so they can also live on a panel in 3D.

var title: XoriaTitleScreen
var new_game: XoriaNewGameScreen
var menu: XoriaMenuScreen
var rules: XoriaRulesScreen
var game_over: XoriaGameOverScreen
var current: Control
## Where Rules goes back to.
var _rules_return: Control


func _init() -> void:
	name = "Screens"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = XoriaUI.theme()
	title = XoriaTitleScreen.new()
	new_game = XoriaNewGameScreen.new()
	menu = XoriaMenuScreen.new()
	rules = XoriaRulesScreen.new()
	game_over = XoriaGameOverScreen.new()
	for s in [title, new_game, menu, rules, game_over]:
		s.visible = false
		add_child(s)
	rules.back_pressed.connect(func() -> void: show_screen(_rules_return))


## Shows one screen (or none, for the play view).
func show_screen(screen: Control) -> void:
	for s in [title, new_game, menu, rules, game_over]:
		s.visible = s == screen
	current = screen
	if screen and screen.has_method("on_shown"):
		screen.on_shown()


func show_rules(return_to: Control) -> void:
	_rules_return = return_to
	show_screen(rules)


func hide_all() -> void:
	show_screen(null)
