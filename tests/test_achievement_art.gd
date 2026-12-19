extends GutTest
## Achievement drawings in the game (issue #420): every achievement has the
## drawing Game Center shows, the achievements screen and the unlock toast
## show it, in grey until it is earned, and a hidden one stays a question
## mark until it is earned.

const PATH := "user://test_achievement_art.json"
const R = preload("res://core/rules.gd")


func before_each() -> void:
	_clean()


func after_all() -> void:
	_clean()


func _clean() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func test_every_achievement_has_a_drawing() -> void:
	for info in XoriaAchievements.LIST:
		var id: String = info.id
		var tex := XoriaAchievementBadge.art(id)
		assert_not_null(tex, "%s has a drawing at %s" % [id, XoriaAchievementBadge.art_path(id)])
		if tex != null:
			assert_eq(tex.get_size(), Vector2(192, 192), "%s is 192 x 192" % id)


func test_the_drawings_are_imported_with_mipmaps() -> void:
	# Shown from 40 px up: without mipmaps the shrunk drawing shimmers.
	for info in XoriaAchievements.LIST:
		var f := FileAccess.open(XoriaAchievementBadge.art_path(info.id) + ".import", FileAccess.READ)
		assert_not_null(f, "%s has an import file" % info.id)
		if f != null:
			assert_string_contains(f.get_as_text(), "mipmaps/generate=true")


func test_the_store_medal_is_there_for_each_drawing() -> void:
	# The game's copies are cut from the Game Center medals, so both match.
	for info in XoriaAchievements.LIST:
		assert_true(FileAccess.file_exists("res://art/game_center/achievements/%s.png" % info.id),
			"%s has a Game Center medal" % info.id)


func test_an_earned_badge_shows_the_drawing() -> void:
	var b := XoriaAchievementBadge.new("beat_mirrow", true)
	autofree(b)
	assert_eq(b.shown_art(), XoriaAchievementBadge.art("beat_mirrow"))


func test_an_earned_badge_is_in_full_colour() -> void:
	var b := XoriaAchievementBadge.new("beat_mirrow", true)
	autofree(b)
	assert_false(b.is_locked())
	assert_null(b.material)


func test_a_badge_not_yet_earned_shows_the_drawing_in_grey() -> void:
	var b := XoriaAchievementBadge.new("beat_mirrow", false)
	autofree(b)
	assert_eq(b.shown_art(), XoriaAchievementBadge.art("beat_mirrow"))
	assert_true(b.is_locked())
	assert_not_null(b.material)
	assert_eq((b.material as ShaderMaterial).shader, XoriaAchievementBadge.LOCKED_SHADER)


func test_earning_it_brings_the_colour_back() -> void:
	var b := XoriaAchievementBadge.new("beat_mirrow", false)
	autofree(b)
	b.earned = true
	assert_false(b.is_locked())
	assert_null(b.material)


func test_a_secret_badge_never_shows_a_drawing() -> void:
	for got in [false, true]:
		var b := XoriaAchievementBadge.new("secret", got)
		autofree(b)
		assert_null(b.shown_art())
		assert_null(b.material)


func test_an_achievement_with_no_drawing_falls_back_to_the_glyph() -> void:
	assert_null(XoriaAchievementBadge.art("not_an_achievement"))
	for got in [false, true]:
		var b := XoriaAchievementBadge.new("not_an_achievement", got)
		autofree(b)
		assert_null(b.shown_art())
		assert_null(b.material)


func test_the_toast_shows_the_drawing() -> void:
	var t := XoriaAchievementToast.new()
	add_child_autofree(t)
	t.set_process(false)
	t.push("first_win")
	assert_eq(t.badge.shown_art(), XoriaAchievementBadge.art("first_win"))


func test_the_screen_shows_drawings_grey_until_earned_and_keeps_secrets() -> void:
	var host := Control.new()
	host.size = Vector2(1280, 800)
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var s := XoriaAchievementsScreen.new()
	host.add_child(s)
	var a := XoriaAchievements.load_from(PATH)
	var b := XoriaBoard.new_game()
	b.winner = R.CROSS
	b.moves.resize(40)
	a.record_game(XoriaScoreboard.computer_key(XoriaComputerLevels.Level.CASUAL), b, R.CROSS)
	s.show_achievements(a)
	assert_true(a.is_earned("first_win"))
	var earned: XoriaAchievementBadge = s.tiles["first_win"].get_meta("badge")
	assert_eq(earned.shown_art(), XoriaAchievementBadge.art("first_win"))
	assert_false(earned.is_locked())
	var not_yet: XoriaAchievementBadge = s.tiles["beat_mirrow"].get_meta("badge")
	assert_eq(not_yet.shown_art(), XoriaAchievementBadge.art("beat_mirrow"))
	assert_true(not_yet.is_locked())
	var hidden := ""
	for info in XoriaAchievements.LIST:
		if info.hidden and not a.is_earned(info.id):
			hidden = info.id
	assert_ne(hidden, "", "the list has a hidden achievement")
	var secret: XoriaAchievementBadge = s.tiles[hidden].get_meta("badge")
	assert_null(secret.shown_art(), "a hidden one stays a question mark")
	s.tiles["first_win"].button_pressed = true
	assert_eq(s.detail_badge.shown_art(), XoriaAchievementBadge.art("first_win"))


func test_badges_are_larger_where_the_screen_allows() -> void:
	var host := Control.new()
	host.size = Vector2(1280, 800)
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var s := XoriaAchievementsScreen.new()
	host.add_child(s)
	var tile_badge: XoriaAchievementBadge = s.tiles["first_win"].get_meta("badge")
	assert_eq(tile_badge.custom_minimum_size, Vector2.ONE * XoriaAchievementsScreen.TILE_BADGE)
	assert_eq(s.detail_badge.custom_minimum_size, Vector2.ONE * XoriaAchievementsScreen.DETAIL_BADGE)
	s.set_portrait(true)
	assert_eq(tile_badge.custom_minimum_size, Vector2.ONE * XoriaAchievementsScreen.TILE_BADGE_PHONE)
	assert_eq(s.detail_badge.custom_minimum_size, Vector2.ONE * XoriaAchievementsScreen.DETAIL_BADGE_PHONE)
