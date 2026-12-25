class_name XoriaSpeech
extends Control
## What a character says, or a plain line of help, at the bottom of the
## screen (UX spec, Words on screen). A line either waits for the player,
## with a button and a tap anywhere to go on, or stays up while they play,
## when it lets every tap through to the board.

## The player went on from a line that waits.
signal next_pressed
## The player skipped the talking.
signal skip_pressed

const PAL = preload("res://game/ui/palette.gd")

var name_label: Label
var text_label: Label
var next_button: Button
var skip_button: Button
var _dock: MarginContainer
var _panel: PanelContainer
var _buttons: HBoxContainer
var _portrait := false
## Cleared while another screen is up; the line comes back with the game.
var allowed := true:
	set(v):
		allowed = v
		_show()


func _init() -> void:
	name = "Speech"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_dock = MarginContainer.new()
	_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock)
	_panel = XoriaUI.glass_panel(22, 14, 20)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(_panel)
	_panel.minimum_size_changed.connect(func() -> void: _settle.call_deferred())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)
	name_label = XoriaUI.label("", 14, PAL.COMPUTER, 600)
	col.add_child(name_label)
	text_label = XoriaUI.label("", 17, PAL.CREAM, 500)
	text_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	col.add_child(text_label)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_buttons)
	skip_button = XoriaUI.button("Skip", true, false, 44)
	skip_button.flat = true
	skip_button.pressed.connect(func() -> void: skip_pressed.emit())
	_buttons.add_child(skip_button)
	next_button = XoriaUI.button("Next", true, true, 44)
	next_button.custom_minimum_size.x = 96
	next_button.pressed.connect(func() -> void: next_pressed.emit())
	_buttons.add_child(next_button)
	resized.connect(func() -> void:
		_fit_width()
		_place())
	set_portrait(false)


## Shows a line. who: the speaker's name, or "" for plain help. next: the
## button's word when the line waits for the player, or "" when it stays up
## while they play. can_skip: a quiet Skip beside it.
func say(who: String, text: String, next := "", can_skip := false) -> void:
	var same := text_label.text == text and visible
	name_label.text = who
	name_label.visible = not who.is_empty()
	text_label.text = text
	next_button.text = next
	skip_button.visible = can_skip
	_buttons.visible = not next.is_empty()
	# A waiting line takes every tap, so one meant for it never plays a field.
	mouse_filter = Control.MOUSE_FILTER_STOP if waits() else Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = mouse_filter
	_place()
	_show()
	if visible and not same:
		XoriaUI.fade_in(_panel)
	if visible and waits():
		next_button.grab_focus()


## True while a line waits for the player to go on.
func waits() -> bool:
	return not text_label.text.is_empty() and _buttons.visible


func hush() -> void:
	text_label.text = ""
	_buttons.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show()


func _show() -> void:
	visible = allowed and not text_label.text.is_empty()


func _gui_input(event: InputEvent) -> void:
	if waits() and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		next_pressed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and waits() and skip_button.visible and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		skip_pressed.emit()


func set_portrait(on: bool) -> void:
	_portrait = on
	_fit_width()
	_place()


## 366 wide on an upright phone and 480 elsewhere, or the screen's width less
## 12 px each side where that is narrower (larger text).
func _fit_width() -> void:
	var wide := 366.0 if _portrait else 480.0
	if size.x > 0.0:
		wide = minf(wide, size.x - 24.0)
	_panel.custom_minimum_size.x = wide
	# Known before the first layout, so the words wrap at the right width.
	text_label.custom_minimum_size.x = wide - 40.0


## The narrowest screen with room for a line between the in-game buttons (UI
## pixels): 480 for the line and about 260 on each side of it.
const ROOM_BETWEEN := 1000.0


## Clear of the in-game buttons: above them on a phone held upright and on a
## screen too narrow for both side by side (an opened foldable, a phone held
## sideways), between them on wider ones.
func _place() -> void:
	var bottom := 24
	if _portrait:
		bottom = 72
	elif size.x > 0.0 and size.x < ROOM_BETWEEN:
		bottom = 84
	_dock.add_theme_constant_override("margin_bottom", bottom)
	_settle.call_deferred()


## Back to the height of its words: a container grows to fit but never
## shrinks by itself.
func _settle() -> void:
	_dock.offset_top = 0.0
