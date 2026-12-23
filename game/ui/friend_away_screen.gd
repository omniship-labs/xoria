class_name XoriaFriendAwayScreen
extends Control
## The friend in the open game walked out of reach (UX spec; canvas board
## "Phone: your friend is away"). The game is saved. Play something else goes
## back to the title; Wait here stays on the board until they're back.

signal play_else_pressed
signal wait_pressed

const PAL = preload("res://game/ui/palette.gd")

var play_else_button: Button
var wait_button: Button
var _panel: PanelContainer


func _init() -> void:
	name = "FriendAway"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.55)
	var col := XoriaUI.centred_panel(self, 420)
	_panel = col.get_parent() as PanelContainer
	var t := XoriaUI.title("Your friend is away", 34)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	var line := XoriaUI.label("Your game is saved. Pick it up when they're back.", 16, PAL.MUTED)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(line)
	play_else_button = XoriaUI.button("Play something else", true, true, 52)
	play_else_button.pressed.connect(func() -> void: play_else_pressed.emit())
	col.add_child(play_else_button)
	wait_button = XoriaUI.button("Wait here", true, false, 52)
	wait_button.pressed.connect(func() -> void: wait_pressed.emit())
	col.add_child(wait_button)


func set_portrait(on: bool) -> void:
	XoriaUI.keep_within(self, _panel, 366.0 if on else 420.0)


func on_shown() -> void:
	play_else_button.grab_focus()
