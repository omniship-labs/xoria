class_name XoriaNameScreen
extends Control
## First open: what should friends call you? (UX spec, First open; canvas
## board "Phone: first open, your name"). A playful name is filled in; shuffle
## gives another, or the player types their own. Play saves it. Someone signed
## in to Game Center or Google Play Games finds that name filled in instead.

## The player chose a name (already cleaned, never empty).
signal chosen(player_name: String)

var name_edit: LineEdit
var shuffle_button: Button
var play_button: Button
var _title: Label
var _panel: PanelContainer
## The player typed or shuffled, so the name showing is theirs to keep.
var _touched := false


func _init() -> void:
	name = "FirstOpen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.6)
	var col := XoriaUI.centred_panel(self, 420)
	_panel = col.get_parent() as PanelContainer
	_title = XoriaUI.title("What should friends call you?", 34)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	name_edit = LineEdit.new()
	name_edit.accessibility_name = "The name friends see"
	name_edit.max_length = XoriaPlayerNames.MAX_LENGTH
	name_edit.custom_minimum_size = Vector2(0, 52)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 20)
	name_edit.text = XoriaPlayerNames.random()
	name_edit.text_changed.connect(func(_t: String) -> void:
		_touched = true
		_refresh())
	name_edit.text_submitted.connect(func(_t: String) -> void: _choose())
	row.add_child(name_edit)
	shuffle_button = XoriaUI.icon_button(XoriaIcon.SHUFFLE, "Another name")
	shuffle_button.custom_minimum_size = Vector2(52, 52)
	shuffle_button.pressed.connect(shuffle)
	row.add_child(shuffle_button)
	play_button = XoriaUI.button("Play", true, true, 52)
	play_button.pressed.connect(_choose)
	col.add_child(play_button)


## Another playful name, never the one showing.
func shuffle() -> void:
	_touched = true
	name_edit.text = XoriaPlayerNames.random(null, name_edit.text)
	_refresh()


## Fills in a name the player already goes by, in place of the playful one.
## Sign-in can finish late, so a name the player typed or shuffled to stays.
func suggest(known_name: String) -> void:
	var n := XoriaPlayerNames.clean(known_name)
	if _touched or n.is_empty():
		return
	name_edit.text = n
	_refresh()


func _refresh() -> void:
	play_button.disabled = XoriaPlayerNames.clean(name_edit.text).is_empty()


func _choose() -> void:
	var n := XoriaPlayerNames.clean(name_edit.text)
	if n.is_empty():
		return
	chosen.emit(n)


func set_portrait(on: bool) -> void:
	XoriaUI.keep_within(self, _panel, 366.0 if on else 420.0)
	_title.add_theme_font_size_override("font_size", 30 if on else 34)


func on_shown() -> void:
	_refresh()
	play_button.grab_focus()
