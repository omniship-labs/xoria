class_name XoriaRulesScreen
extends Control
## How to play: the rules in five short illustrated steps (UX spec, Words on
## screen). Each step's picture plays as a short loop, still under Reduced
## motion. No rule is ever explained in a pop-up during play.

signal back_pressed

const STEPS := [
	"Nine lands, each a small board. Three of your marks in a row inside a land wins it.",
	"The field you play picks the land the other player must play in next.",
	"A won land shows your mark big. A full land with no line counts for nobody.",
	"Sent to a land that is won or full? Play in any open land. They all light up.",
	"Win three lands in a row to win the game. If every land closes first, it's a draw.",
]

var step := 0
## Shown on its own before the player's first game: Back on the first step
## reads Skip, and the last step's button reads Play.
var first_time := false:
	set(v):
		first_time = v
		show_step(step)
var _diagram: XoriaRulesDiagram
var _text: Label
var _count: Label
var _prev: Button
var _next: Button


var _panel: PanelContainer


## Phone portrait: the panel fits the width, 12 px from each side.
func set_portrait(on: bool) -> void:
	_panel.custom_minimum_size = Vector2(366 if on else 460, 0)
	_text.custom_minimum_size = Vector2(300 if on else 380, 80)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		box.content_margin_left = 22 if on else 36
		box.content_margin_right = 22 if on else 36


func _init() -> void:
	name = "Rules"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	XoriaUI.overlay(self, 0.55)
	var col := XoriaUI.centred_panel(self, 460)
	_panel = col.get_parent() as PanelContainer
	col.add_child(XoriaUI.title("How to play", 40))
	_diagram = XoriaRulesDiagram.new()
	_diagram.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_diagram)
	_text = XoriaUI.label("", 17)
	_text.custom_minimum_size = Vector2(380, 80)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_text)
	_count = XoriaUI.label("", 13, XoriaPalette.MUTED, 500)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_count)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_prev = XoriaUI.button("Back", true, false, 52)
	_prev.custom_minimum_size = Vector2(130, 52)
	_prev.pressed.connect(func() -> void: show_step(step - 1))
	_next = XoriaUI.button("Next", true, true, 52)
	_next.custom_minimum_size = Vector2(130, 52)
	_next.pressed.connect(func() -> void:
		if step == STEPS.size() - 1:
			back_pressed.emit()
		else:
			show_step(step + 1))
	row.add_child(_prev)
	row.add_child(_next)
	col.add_child(row)
	show_step(0)


## Reduced motion: each step shows its finished picture, with no loop.
func set_still(on: bool) -> void:
	_diagram.still = on


## The diagram for the step shown.
func diagram() -> XoriaRulesDiagram:
	return _diagram


func show_step(i: int) -> void:
	if i < 0:
		back_pressed.emit()
		return
	step = clampi(i, 0, STEPS.size() - 1)
	_diagram.step = step
	_text.text = STEPS[step]
	_count.text = "%d of %d" % [step + 1, STEPS.size()]
	if step == STEPS.size() - 1:
		_next.text = "Play" if first_time else "Done"
	else:
		_next.text = "Next"
	_prev.text = "Skip" if first_time and step == 0 else "Back"


func on_shown() -> void:
	show_step(0)
	_next.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		back_pressed.emit()
		get_viewport().set_input_as_handled()
