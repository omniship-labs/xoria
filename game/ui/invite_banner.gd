class_name XoriaInviteBanner
extends Control
## A friend nearby wants to play (UX spec; canvas board "Phone: a friend wants
## to play"). A banner at the top over any screen, with the friend's name,
## Later inside it as a quiet text button, and Play. The same banner asks to
## pick up a saved game.

signal play_pressed(game_id: String)
signal later_pressed(game_id: String)

const PAL = preload("res://game/ui/palette.gd")

var game_id := ""
var name_label: Label
var line_label: Label
var play_button: Button
var later_button: Button
## Shown for a friend far away.
var globe: XoriaIcon
var _panel: PanelContainer
var _dock: MarginContainer


func _init() -> void:
	name = "InviteBanner"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_dock = MarginContainer.new()
	_dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_dock.add_theme_constant_override("margin_top", 20)
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock)
	_panel = XoriaUI.glass_panel(24, 12, 16)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.custom_minimum_size = Vector2(460, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dock.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	globe = XoriaIcon.new(XoriaIcon.GLOBE)
	globe.custom_minimum_size = Vector2(22, 22)
	globe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	globe.visible = false
	row.add_child(globe)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	name_label = XoriaUI.label("", 16, PAL.CREAM, 600)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(name_label)
	line_label = XoriaUI.label("", 13, PAL.MUTED)
	words.add_child(line_label)
	row.add_child(words)
	later_button = XoriaUI.button("Later", true, false, 44)
	later_button.flat = true
	later_button.pressed.connect(func() -> void:
		var id := game_id
		hide_invite()
		later_pressed.emit(id))
	row.add_child(later_button)
	play_button = XoriaUI.button("Play", true, true, 44)
	play_button.custom_minimum_size.x = 84
	play_button.pressed.connect(func() -> void:
		var id := game_id
		hide_invite()
		play_pressed.emit(id))
	row.add_child(play_button)


## Shows the banner for an invite. resume: it picks up a saved game. far: the
## friend is reached over the internet, which the banner does not show.
func show_invite(p_game_id: String, friend_name: String, resume: bool = false, far: bool = false) -> void:
	game_id = p_game_id
	name_label.text = friend_name
	# How the friend is reached is never shown (Decision, 18 Dec): no globe,
	# one line for every new game.
	line_label.text = "Wants to pick up your game" if resume else "Wants to play"
	globe.visible = false
	visible = true


## Shows the banner for a saved game: the friend played, or it is over.
func show_turn(p_game_id: String, friend_name: String, over: bool) -> void:
	show_invite(p_game_id, friend_name)
	line_label.text = "Finished your game" if over else "Played. Your turn"


func hide_invite() -> void:
	game_id = ""
	visible = false


func set_portrait(on: bool) -> void:
	for side in ["left", "right"]:
		_dock.add_theme_constant_override("margin_" + side, 12 if on else 0)
	_panel.size_flags_horizontal = Control.SIZE_FILL if on else Control.SIZE_SHRINK_CENTER
	_dock.add_theme_constant_override("margin_top", 52 if on else 20)
