class_name XoriaCodeBoxes
extends Control
## A far-away code as six letter boxes (canvas boards "Phone: invite sent" and
## "Phone: have a code?"). Read-only, it shows a code to read out. Editable, a
## LineEdit lies over the boxes with its own text hidden, so the phone's
## keyboard, pasting and screen readers all work, and the boxes draw what was
## typed with the next box to fill lit up.

signal changed(code: String)
signal submitted(code: String)

const PAL = preload("res://game/ui/palette.gd")
const BOX := Vector2(44, 56)
const GAP := 7.0
const MIN_BOX := 28.0

var length := XoriaRelayTransport.CODE_LENGTH
## The typing box when editable, else null.
var edit: LineEdit
var _text := ""


func _init(editable: bool = false) -> void:
	# The boxes are 44 wide when there is room, and narrower on a narrow
	# screen (down to MIN_BOX), never wider than the room they have.
	custom_minimum_size = Vector2(MIN_BOX * length + GAP * (length - 1), BOX.y)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not editable:
		return
	mouse_filter = Control.MOUSE_FILTER_PASS
	edit = LineEdit.new()
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.max_length = length + 2
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.caret_blink = false
	edit.context_menu_enabled = true
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	edit.accessibility_name = "Code"
	edit.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	edit.add_theme_color_override("caret_color", Color(0, 0, 0, 0))
	edit.add_theme_color_override("selection_color", Color(0, 0, 0, 0))
	var none := StyleBoxEmpty.new()
	for s in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(s, none)
	edit.text_changed.connect(func(t: String) -> void:
		_text = clean_typing(t)
		queue_redraw()
		changed.emit(_text))
	edit.text_submitted.connect(func(_t: String) -> void: submitted.emit(_text))
	edit.focus_entered.connect(queue_redraw)
	edit.focus_exited.connect(queue_redraw)
	add_child(edit)


## Typed letters made tidy as far as they go: capitals, no spaces or dashes,
## and the look-alike letters read as the code's digits.
static func clean_typing(t: String) -> String:
	var out := ""
	for ch in t.to_upper():
		ch = {"O": "0", "I": "1", "L": "1"}.get(ch, ch)
		if XoriaCodes.ALPHABET.find(ch) >= 0:
			out += ch
	return out.substr(0, XoriaRelayTransport.CODE_LENGTH)


## The code shown, or typed so far.
var text: String:
	get:
		return _text
	set(v):
		_text = v
		if edit:
			edit.text = v
		queue_redraw()


func _draw() -> void:
	var font := PAL.reading(700)
	var w := minf((size.x - GAP * (length - 1)) / length, BOX.x)
	var h := minf(size.y, BOX.y)
	var left := (size.x - (w * length + GAP * (length - 1))) * 0.5
	var lit := edit != null and edit.has_focus()
	for i in length:
		var r := Rect2(Vector2(left + i * (w + GAP), (size.y - h) * 0.5), Vector2(w, h))
		var box := StyleBoxFlat.new()
		box.bg_color = PAL.ROW
		var next := lit and i == mini(_text.length(), length - 1)
		box.border_color = PAL.CREAM if next else PAL.ROW_EDGE
		box.set_border_width_all(2 if next else 1)
		box.set_corner_radius_all(12)
		box.anti_aliasing = true
		draw_style_box(box, r)
		if i < _text.length():
			var ch := _text[i]
			var fs := 24
			var sz := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, r.position + Vector2((w - sz.x) * 0.5, (h + font.get_ascent(fs) - font.get_descent(fs)) * 0.5),
				ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAL.CREAM)
