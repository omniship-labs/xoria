class_name XoriaCantFindScreen
extends Control
## Can't find them? (UX spec; canvas board "Phone: can't find them?"). This
## device's QR code and code, and a box for the friend's code with Play. The
## QR code opens the game in a friend's browser (shown only when this app
## carries the web build). Scan comes with the phone builds.

signal back_pressed
signal play_pressed(code: String)

const PAL = preload("res://game/ui/palette.gd")

var back_button: Button
var code_label: Label
var qr: XoriaQrView
var code_note: Label
var their_code: LineEdit
var play_button: Button
## A line under their code: a mistyped code, or waiting for the friend.
var note_label: Label
var _cards: Array[PanelContainer] = []
var _col: VBoxContainer
var _title: Label
## The keyboard is up: only the code and the box stay, so nothing scrolls.
var keyboard_open := false
var _link := ""


func _init() -> void:
	name = "CantFind"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.position = Vector2(28, 24)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	centre.add_child(_col)
	_title = XoriaUI.title("Can't find them?", 36)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_col.add_child(_title)

	var mine := _card()
	mine.alignment = BoxContainer.ALIGNMENT_CENTER
	qr = XoriaQrView.new()
	qr.custom_minimum_size = Vector2(196, 196)
	qr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	qr.visible = false
	mine.add_child(qr)
	code_label = XoriaUI.label("", 30, PAL.CREAM, 700)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	mine.add_child(code_label)
	code_note = XoriaUI.label("Your code", 14, PAL.MUTED)
	code_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mine.add_child(code_note)

	var theirs := _card()
	theirs.add_child(XoriaUI.label("Their code", 16, PAL.CREAM, 600))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	theirs.add_child(row)
	their_code = LineEdit.new()
	their_code.max_length = XoriaCodes.LENGTH
	their_code.placeholder_text = "K7RM"
	their_code.accessibility_name = "Their code"
	their_code.custom_minimum_size = Vector2(0, 52)
	their_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	their_code.add_theme_font_size_override("font_size", 20)
	their_code.text_changed.connect(func(_t: String) -> void:
		show_note("")
		_refresh())
	their_code.text_submitted.connect(func(_t: String) -> void: _play())
	row.add_child(their_code)
	play_button = XoriaUI.button("Play", false, true, 52)
	play_button.custom_minimum_size.x = 84
	play_button.pressed.connect(_play)
	row.add_child(play_button)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.visible = false
	theirs.add_child(note_label)
	set_portrait(false)


func _card() -> VBoxContainer:
	var panel := XoriaUI.glass_panel(24, 18, 18)
	_cards.append(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	_col.add_child(panel)
	return col


## Shows this device's code (or a dash and a line saying there is none), and
## the QR code for its link when there is one.
func show_code(code: String, link: String = "") -> void:
	qr.text = link
	_link = link
	qr.visible = not link.is_empty() and not keyboard_open
	code_label.text = " ".join(code.split("")) if not code.is_empty() else "–"
	code_note.text = "Your code" if not code.is_empty() else "No code right now. Use theirs."


func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


func _refresh() -> void:
	play_button.disabled = XoriaCodes.clean(their_code.text).length() != XoriaCodes.LENGTH


func _play() -> void:
	if play_button.disabled:
		return
	play_pressed.emit(XoriaCodes.clean(their_code.text))


## Keyboard up: hide the QR code, the title and the small note; the code and
## the friend's box with Play remain, above the keyboard.
func set_keyboard_open(on: bool) -> void:
	keyboard_open = on
	qr.visible = not _link.is_empty() and not on
	_title.visible = not on
	code_note.visible = not on
	_col.add_theme_constant_override("separation", 8 if on else 14)


func set_portrait(on: bool) -> void:
	for c in _cards:
		c.custom_minimum_size = Vector2(366 if on else 460, 0)


func on_shown() -> void:
	their_code.text = ""
	show_note("")
	_refresh()
	their_code.grab_focus()
