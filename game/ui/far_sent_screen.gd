class_name XoriaFarSentScreen
extends Control
## Invite sent (canvas board "Phone: invite sent, waiting"). The 6-letter code
## to read out, Send again, Copy link, and Wait here. The game starts by
## itself once the friend opens the link or types the code; leaving is fine,
## since the invite waits in Your games.

signal back_pressed
signal send_again_pressed
signal copy_pressed
signal wait_pressed

const PAL = preload("res://game/ui/palette.gd")

var back_button: Button
var code_boxes: XoriaCodeBoxes
var send_again_button: Button
var copy_button: Button
var wait_button: Button
## Copied, or the relay is busy.
var note_label: Label
var _panel: PanelContainer


func _init() -> void:
	name = "FarSent"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.accessibility_name = "Back"
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	var col := XoriaUI.centred_panel(self, 420)
	col.add_theme_constant_override("separation", 14)
	_panel = col.get_parent() as PanelContainer
	var t := XoriaUI.title("Invite sent", 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var line := XoriaUI.label("Waiting for your friend to open it. Or read them this code.", 15, PAL.MUTED)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(line)
	code_boxes = XoriaCodeBoxes.new(false)
	col.add_child(code_boxes)
	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	send_again_button = XoriaUI.icon_pill(XoriaIcon.SHARE, "Send again", false, 44)
	send_again_button.focus_mode = Control.FOCUS_ALL
	send_again_button.accessibility_name = "Send again"
	send_again_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_again_button.pressed.connect(func() -> void: send_again_pressed.emit())
	row.add_child(send_again_button)
	copy_button = XoriaUI.icon_pill(XoriaIcon.COPY, "Copy link", false, 44)
	copy_button.focus_mode = Control.FOCUS_ALL
	copy_button.accessibility_name = "Copy link"
	copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_button.pressed.connect(func() -> void: copy_pressed.emit())
	row.add_child(copy_button)
	XoriaUI.stack_when_tight(row)
	wait_button = XoriaUI.button("Wait here", true, true, 52)
	wait_button.pressed.connect(func() -> void: wait_pressed.emit())
	col.add_child(wait_button)
	note_label = XoriaUI.label("You can leave. The game waits in Your games.", 13, PAL.MUTED)
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note_label)


## Shows the code to read out (spaced for screen readers too).
func show_code(code: String) -> void:
	code_boxes.text = code
	code_boxes.accessibility_name = "Code " + " ".join(code.split(""))
	show_note("")


## A line under the buttons; empty puts back the usual one.
func show_note(text: String) -> void:
	note_label.text = text if not text.is_empty() else "You can leave. The game waits in Your games."


func set_portrait(on: bool) -> void:
	XoriaUI.keep_within(self, _panel, 366.0 if on else 420.0)


func on_shown() -> void:
	wait_button.grab_focus()
