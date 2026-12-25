class_name XoriaConnectionLogPanel
extends Control
## What online play did lately (net/net_log.gd), over any screen, to share
## when a game with a friend goes wrong. For testing, not for players: it
## opens from the frame meter (three fingers, or F3).

signal share_pressed(text: String)

## Where online play stands now, in lines of text (main.gd).
var status := func() -> String: return ""
var share_button: Button
var close_button: Button
var words: Label
var _scroll: ScrollContainer


func _init() -> void:
	name = "ConnectionLog"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	XoriaUI.overlay(self, 0.85)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)
	col.add_child(XoriaUI.label("Connection log", 20, XoriaPalette.CREAM, 600))
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	words = XoriaUI.label("", 12, XoriaPalette.CREAM)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scroll.add_child(words)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	share_button = XoriaUI.button("Share", true, true, 44)
	share_button.pressed.connect(func() -> void: share_pressed.emit(words.text))
	row.add_child(share_button)
	close_button = XoriaUI.button("Close", true, false, 44)
	close_button.pressed.connect(func() -> void: visible = false)
	row.add_child(close_button)


## Newest lines first, under where things stand now.
func open() -> void:
	var lines := XoriaNetLog.lines()
	lines.reverse()
	words.text = "%s\n\n%s" % [status.call(), "\n".join(lines)]
	share_button.text = "Share"
	_scroll.scroll_vertical = 0
	visible = true
