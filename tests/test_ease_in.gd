extends GutTest
## Menus ease in and choices slide: a screen fades in when a button opens it,
## a switch's knob slides, a segmented control's dark pill slides to the new
## choice, and a card fills in. Reduced motion keeps every change instant.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_ease_in.cfg"

var main: Node


func after_each() -> void:
	XoriaUI.reduced_motion = false
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


func _main() -> Node:
	main = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	return main


func test_a_screen_fades_in() -> void:
	_main()
	await wait_process_frames(2)
	main.screens.show_screen(main.screens.menu)
	assert_lt(main.screens.menu.modulate.a, 1.0, "starts faint")
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	assert_almost_eq(main.screens.menu.modulate.a, 1.0, 0.001, "then fully there")


func test_reduced_motion_shows_a_screen_at_once() -> void:
	_main()
	await wait_process_frames(2)
	XoriaUI.reduced_motion = true
	main.screens.show_screen(main.screens.menu)
	assert_eq(main.screens.menu.modulate.a, 1.0)


func test_between_dimmed_screens_the_dimming_stays() -> void:
	_main()
	await wait_process_frames(2)
	main.screens.show_screen(main.screens.new_game)
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	main.screens.show_screen(main.screens.settings)
	assert_eq(main.screens.settings.modulate.a, 1.0, "the screen itself stays")
	var dim: Node = main.screens._backdrop_of(main.screens.settings)
	assert_not_null(dim)
	assert_eq((dim as CanvasItem).modulate.a, 1.0, "and so does its dimming")


func test_a_switch_slides() -> void:
	var sw := XoriaSwitch.new()
	add_child_autofree(sw)
	await wait_process_frames(1)
	sw.on = true
	assert_lt(float(sw.get_meta("knob")), 1.0, "on its way")
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	assert_almost_eq(float(sw.get_meta("knob")), 1.0, 0.001, "all the way across")


func test_a_hidden_switch_just_flips() -> void:
	var sw := XoriaSwitch.new()
	sw.on = true
	assert_eq(float(sw.get_meta("knob")), 1.0)


func test_a_neighbour_laid_out_later_drops_a_leftover_colour() -> void:
	var track := XoriaUI.segmented(["One", "Two"])
	var host := Control.new()
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(track)
	track.size = Vector2(360, 54)
	await wait_process_frames(3)
	var thumb: Node = track.get_meta("thumb")
	var other: Button = track.get_meta("segments")[1]
	# As if it had been coloured while the pill still covered part of it.
	other.add_theme_color_override("font_color", Color.WHITE)
	other.item_rect_changed.emit()
	assert_false(other.has_theme_color_override("font_color"), "the theme colours at rest")
	assert_eq(thumb.rect, (track.get_meta("segments")[0] as Button).get_rect(), "the pill stays put")


func test_the_segment_pill_slides_to_the_new_choice() -> void:
	var track := XoriaUI.segmented(["One", "Two", "Three"])
	var host := Control.new()
	host.size = Vector2(400, 100)
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(track)
	track.size = Vector2(360, 54)
	await wait_process_frames(3)
	var thumb: Node = track.get_meta("thumb")
	var segs: Array = track.get_meta("segments")
	assert_eq(thumb.rect, (segs[0] as Button).get_rect(), "under the first choice")
	(segs[2] as Button).button_pressed = true
	await wait_process_frames(1)
	assert_ne(thumb.rect, (segs[2] as Button).get_rect(), "sliding")
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	assert_eq(thumb.rect, (segs[2] as Button).get_rect(), "under the new choice")
	assert_false((segs[2] as Button).has_theme_color_override("font_color"), "the theme colours at rest")


func test_a_level_card_fills_in() -> void:
	var ng := XoriaNewGameScreen.new()
	add_child_autofree(ng)
	ng.set_vs_computer(true)
	await wait_process_frames(2)
	var card: Button = ng.level_cards[0]
	card.button_pressed = true
	assert_lt(float(card.get_meta("chosen")), 1.0, "filling in")
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	assert_eq(float(card.get_meta("chosen")), 1.0)
	var box := card.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.bg_color, XoriaPalette.PRIMARY, "the chosen fill exactly, so theme changes find it")
