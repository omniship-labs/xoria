class_name XoriaFarCodeScreen
extends Control
## Have a code? (canvas board "Phone: have a code?"). Six letter boxes for the
## code a friend far away read out, and Join. Sits in the top part of the
## screen so the phone's keyboard never covers it.

signal back_pressed
signal join_pressed(code: String)

const PAL = preload("res://game/ui/palette.gd")

var back_button: Button
var code_boxes: XoriaCodeBoxes
var join_button: Button
## A mistyped code, or joining.
var note_label: Label
var _panel: PanelContainer


func _init() -> void:
	name = "FarCode"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.accessibility_name = "Back"
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	var top := MarginContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("margin_top", 84)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(col)
	var t := XoriaUI.title("Have a code?", 32)
	col.add_child(t)
	_panel = XoriaUI.glass_panel(24, 20, 18)
	col.add_child(_panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	_panel.add_child(inner)
	var line := XoriaUI.label("Type the 6 letters your friend read out.", 15, PAL.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(line)
	code_boxes = XoriaCodeBoxes.new(true)
	code_boxes.changed.connect(func(_c: String) -> void:
		show_note("")
		_refresh())
	code_boxes.submitted.connect(func(_c: String) -> void: _join())
	inner.add_child(code_boxes)
	join_button = XoriaUI.button("Join", false, true, 52)
	join_button.pressed.connect(_join)
	inner.add_child(join_button)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.visible = false
	inner.add_child(note_label)
	set_portrait(false)


func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


func _refresh() -> void:
	join_button.disabled = code_boxes.text.length() != XoriaRelayTransport.CODE_LENGTH


func _join() -> void:
	if join_button.disabled:
		return
	join_pressed.emit(code_boxes.text)


func set_portrait(on: bool) -> void:
	_panel.custom_minimum_size.x = 366 if on else 420


func on_shown() -> void:
	code_boxes.text = ""
	show_note("")
	_refresh()
	code_boxes.edit.grab_focus()
