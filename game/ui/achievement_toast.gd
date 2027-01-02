class_name XoriaAchievementToast
extends Control
## An achievement was just earned (issue #331; canvas board "Phone: achievement
## earned toast"): a glass pill at the top centre with the badge, a small
## "Achievement" label and its title, for about four seconds. It never takes a
## tap, so it can't get in the way. Achievements are earned when a game ends,
## after the last mark has settled, so the toast never covers the board while
## someone is choosing a move. Two earned at once show one after the other.
## Screen readers hear each one. Reduced motion: it appears and goes with no
## fade.

## A toast has just come up, or the turn of one that is only heard.
signal shown(id: String)

## Seconds each toast stays.
const HOLD := 4.0
## Seconds to fade in and out.
const FADE := 0.25

## Achievement ids waiting their turn, oldest first.
var queue: PackedStringArray = []
## Those in the queue that are only heard: Apple's banner shows them.
var _unseen: PackedStringArray = []
## The achievement on show, or "".
var showing := ""
var reduced_motion := false
var badge: XoriaAchievementBadge
var title_label: Label

var _dock: MarginContainer
var _panel: PanelContainer
var _left := 0.0
var _portrait := false
## Room kept above the toast, in UI pixels (more on Game over, under its
## headline).
var top_px := 20.0:
	set(v):
		top_px = v
		_place()


func _init() -> void:
	name = "AchievementToast"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_dock = MarginContainer.new()
	_dock.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock)
	_panel = XoriaUI.glass_panel(999, 8, 18)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	box.content_margin_left = 8
	box.border_color = Color(XoriaPalette.PRIMARY, 0.6)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	badge = XoriaAchievementBadge.new("", true)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var small := XoriaUI.section("Achievement")
	small.add_theme_font_size_override("font_size", 11)
	words.add_child(small)
	title_label = XoriaUI.label("", 16, XoriaPalette.CREAM, 700)
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(title_label)
	# Polite: a screen reader says it after what it is saying now.
	_panel.accessibility_live = 1
	_place()


func set_portrait(on: bool) -> void:
	_portrait = on
	_place()


func _place() -> void:
	if _dock:
		_dock.add_theme_constant_override("margin_top", int(top_px))


## Shows an earned achievement, now or after the ones before it. With seen
## false it takes its turn, so its sound plays, but nothing is drawn.
func push(id: String, seen := true) -> void:
	if XoriaAchievements.info(id).is_empty():
		return
	queue.append(id)
	if not seen:
		_unseen.append(id)
	if showing.is_empty():
		_next()


func _next() -> void:
	if queue.is_empty():
		showing = ""
		visible = false
		return
	showing = queue[0]
	queue.remove_at(0)
	var heard_only := _unseen.find(showing)
	if heard_only >= 0:
		_unseen.remove_at(heard_only)
	var info := XoriaAchievements.info(showing)
	badge.id = showing
	title_label.text = info.title
	_panel.accessibility_name = "Achievement: %s" % info.title
	_left = HOLD
	modulate.a = 1.0 if reduced_motion else 0.0
	visible = heard_only < 0
	shown.emit(showing)


## Takes the toasts away at once (leaving for the title, say).
func clear() -> void:
	queue.clear()
	_unseen.clear()
	_next()


func _process(delta: float) -> void:
	if showing.is_empty():
		return
	_left -= delta
	if _left <= 0.0:
		_next()
		return
	if reduced_motion:
		modulate.a = 1.0
	else:
		modulate.a = clampf(minf(HOLD - _left, _left) / FADE, 0.0, 1.0)
