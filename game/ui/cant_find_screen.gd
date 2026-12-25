class_name XoriaCantFindScreen
extends Control
## Have a code? (UX spec; canvas board "Phone: one code screen"). One code
## screen for every game with a friend: their code, typed into the boxes, with
## Join; and this player's code with its QR code, to read out or scan. A
## 6-letter code is a game code that works anywhere; a 4-letter one reaches a
## device on the same network when there is no internet. Which kind is in use
## is never shown (Decision, 18 Dec). Their code sits at the top, so the
## phone's keyboard never covers it.

signal back_pressed
## Join with their code (4 or 6 characters, tidied).
signal play_pressed(code: String)

const PAL = preload("res://game/ui/palette.gd")
## The two code lengths Join takes: a device's code and a game code.
const LENGTHS := [XoriaCodes.LENGTH, XoriaRelayTransport.CODE_LENGTH]
## Room kept above the column for the Back button.
const TOP_ROOM := 84.0

var back_button: Button
var code_boxes: XoriaCodeBoxes
## The typing box over the code boxes.
var their_code: LineEdit
var play_button: Button
## A line under their code: a mistyped code, or joining.
var note_label: Label
var code_label: Label
var qr: XoriaQrView
var code_note: Label
var _mine: PanelContainer
var _cards: Array[PanelContainer] = []
var _col: VBoxContainer
var _title: Label
## The keyboard is up: their code and Join stay, and the rest only while it
## fits, so nothing scrolls.
var keyboard_open := false
var _link := ""


func _init() -> void:
	name = "CantFind"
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
	top.add_theme_constant_override("margin_top", int(TOP_ROOM))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_col)
	# A short screen scrolls the cards; Back stays above them.
	move_child(back_button, XoriaUI.scroll_when_tall(top).get_index())
	_title = XoriaUI.title("Have a code?", 32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_col.add_child(_title)

	var theirs := _card(12)
	theirs.add_child(XoriaUI.label("Their code", 16, PAL.CREAM, 600))
	code_boxes = XoriaCodeBoxes.new(true)
	their_code = code_boxes.edit
	their_code.accessibility_name = "Their code"
	code_boxes.changed.connect(func(_c: String) -> void:
		show_note("")
		_refresh())
	code_boxes.submitted.connect(func(_c: String) -> void: _play())
	theirs.add_child(code_boxes)
	play_button = XoriaUI.button("Join", false, true, 52)
	play_button.accessibility_name = "Join"
	play_button.pressed.connect(_play)
	theirs.add_child(play_button)
	note_label = XoriaUI.label("", 14, PAL.MUTED)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.visible = false
	theirs.add_child(note_label)

	var mine_row := HBoxContainer.new()
	mine_row.add_theme_constant_override("separation", 16)
	var mine := _card(0)
	_mine = mine.get_parent() as PanelContainer
	mine.add_child(mine_row)
	qr = XoriaQrView.new()
	qr.custom_minimum_size = Vector2(120, 120)
	qr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qr.visible = false
	mine_row.add_child(qr)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	mine_row.add_child(words)
	words.add_child(XoriaUI.label("Your code", 16, PAL.CREAM, 600))
	code_label = XoriaUI.label("", 28, PAL.CREAM, 700)
	code_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(code_label)
	code_note = XoriaUI.label("", 13, PAL.MUTED)
	code_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(code_note)
	set_portrait(false)


func _card(gap: int) -> VBoxContainer:
	var panel := XoriaUI.glass_panel(24, 18, 16)
	_cards.append(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	panel.add_child(col)
	_col.add_child(panel)
	return col


## Shows this player's code (or a dash and a line saying there is none), and
## the QR code for its link when there is one.
func show_code(code: String, link: String = "") -> void:
	qr.text = link
	_link = link
	qr.visible = not link.is_empty()
	if keyboard_open:
		set_keyboard_open(true)
	code_label.text = " ".join(code.split("")) if not code.is_empty() else "–"
	if code.is_empty():
		code_note.text = "No code right now. Use theirs."
	elif link.is_empty():
		code_note.text = "Read it out to your friend."
	else:
		code_note.text = "Read it out, or let them scan it. No app needed."


func show_note(text: String) -> void:
	note_label.text = text
	note_label.visible = not text.is_empty()


## Their code as typed, tidied.
func typed() -> String:
	return code_boxes.text


func _refresh() -> void:
	play_button.disabled = not LENGTHS.has(typed().length())


func _play() -> void:
	if play_button.disabled:
		return
	play_pressed.emit(typed())


## Keyboard up: their code and Join always stay above the keyboard. The title,
## then the QR code, then this player's code give way only when there is no
## room left for them, so a tall phone keeps the QR code to scan.
func set_keyboard_open(on: bool) -> void:
	keyboard_open = on
	qr.visible = not _link.is_empty()
	_title.visible = true
	_mine.visible = true
	_col.add_theme_constant_override("separation", 14)
	if not on:
		return
	var room := get_parent_area_size().y - TOP_ROOM
	for part: Control in [_title, qr, _mine]:
		if _column_height() <= room:
			break
		part.visible = false
		_col.add_theme_constant_override("separation", 8)


## How tall the column is with what shows now.
func _column_height() -> float:
	var shown := 0
	var h := 0.0
	for c in _col.get_children():
		var part := c as Control
		if part == null or not part.visible:
			continue
		h += part.get_combined_minimum_size().y
		shown += 1
	return h + maxf(shown - 1, 0) * _col.get_theme_constant("separation")


func set_portrait(on: bool) -> void:
	for c in _cards:
		XoriaUI.keep_within(self, c, 366.0 if on else 440.0)


func on_shown() -> void:
	code_boxes.text = ""
	show_note("")
	_refresh()
	their_code.grab_focus()
