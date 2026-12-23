extends GutTest
## The achievement toast (issue #331): shown when an achievement is earned at
## Game over, about four seconds each, one after the other, never taking taps.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_achievement_toast.json"
const BOARD := "user://test_achievement_toast_scores.json"
const SETTINGS := "user://test_achievement_toast.cfg"
const T = preload("res://game/ui/achievement_toast.gd")


func before_each() -> void:
	_clean()


func after_all() -> void:
	_clean()


func _clean() -> void:
	for p in [PATH, BOARD, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _toast() -> XoriaAchievementToast:
	var t := XoriaAchievementToast.new()
	add_child_autofree(t)
	t.set_process(false) # the tests step time themselves
	return t


func test_one_toast_shows_then_goes() -> void:
	var t := _toast()
	assert_false(t.visible)
	t.push("beat_casual")
	assert_true(t.visible)
	assert_eq(t.title_label.text, "Through the mist")
	assert_eq(t.badge.id, "beat_casual")
	assert_true(t.badge.earned)
	t._process(T.HOLD * 0.5)
	assert_almost_eq(t.modulate.a, 1.0, 0.001, "fully shown in the middle")
	t._process(T.HOLD * 0.5 + 0.01)
	assert_false(t.visible)
	assert_eq(t.showing, "")


func test_two_at_once_show_one_after_the_other() -> void:
	var t := _toast()
	t.push("first_win")
	t.push("beat_beginner")
	assert_eq(t.showing, "first_win")
	t._process(T.HOLD + 0.01)
	assert_eq(t.showing, "beat_beginner")
	assert_true(t.visible)
	t._process(T.HOLD + 0.01)
	assert_false(t.visible)


func test_it_fades_unless_motion_is_reduced() -> void:
	var t := _toast()
	t.push("first_win")
	t._process(T.FADE * 0.5)
	assert_almost_eq(t.modulate.a, 0.5, 0.05, "fading in")
	var still := _toast()
	still.reduced_motion = true
	still.push("first_win")
	assert_eq(still.modulate.a, 1.0, "no fade with reduced motion")
	still._process(0.01)
	assert_eq(still.modulate.a, 1.0)


func test_it_never_takes_a_tap_and_ignores_unknown_ids() -> void:
	var t := _toast()
	assert_eq(t.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(t._panel.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	t.push("made_up")
	assert_false(t.visible)


func test_screen_readers_hear_it() -> void:
	var t := _toast()
	t.push("humble_pie")
	assert_eq(t._panel.accessibility_name, "Achievement: Humble pie")
	assert_eq(t._panel.accessibility_live, 1)


func test_winning_against_beginner_toasts_at_game_over_and_rematch_clears_it() -> void:
	var main: Node = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.scoreboard_path = BOARD
	main.achievements_path = PATH
	add_child_autofree(main)
	main.rig.flights_enabled = false
	main.session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	var toast: XoriaAchievementToast = main.screens.toast
	for s in 400:
		main.start_game(0)
		assert_false(toast.visible, "no toast while playing")
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		while not main.session.board().is_over():
			var legal: PackedInt32Array = main.session.board().legal_moves()
			main.session.play(legal[rng.randi_range(0, legal.size() - 1)])
		if main.session.board().winner == main.session.seat_marks[0]:
			break
	main.play_view.finish_now()
	assert_eq(main.screens.current, main.screens.game_over)
	assert_true(toast.visible)
	assert_eq(toast.showing, "first_win")
	assert_true("beat_beginner" in toast.queue)
	assert_almost_eq(toast.top_px, main.screens.game_over.header_px() + main.GAME_OVER_GAP_PX, 0.5,
		"under the Game over headline")
	main.rematch()
	assert_false(toast.visible, "play starts with the top clear")
