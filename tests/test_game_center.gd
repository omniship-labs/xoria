extends GutTest
## Game Center (issues #332 and #334), through a stand-in for the GameCenterKit
## add-on's singleton.

class FakeKit:
	extends RefCounted
	signal authenticated(ok: bool, error: String)
	signal score_submitted(ok: bool, leaderboard_id: String, error: String)
	signal achievement_reported(ok: bool, achievement_id: String, error: String)
	signal panel_failed(panel: String, error: String)
	var signed_in := false
	var display_name := ""
	var asked := 0
	var scores := []
	var achievements := []
	var panels := []

	func authenticate() -> void:
		asked += 1

	func is_authenticated() -> bool:
		return signed_in

	func player_display_name() -> String:
		return display_name

	func submit_score(id: String, score: int) -> void:
		scores.append([id, score])

	func report_achievement(id: String, percent: float) -> void:
		achievements.append([id, percent])

	func show_leaderboard(id: String) -> void:
		panels.append("leaderboard:" + id)

	func show_achievements() -> void:
		panels.append("achievements")

	func set_access_point_visible(on: bool) -> void:
		panels.append("badge:" + str(on))


func _signed_in_kit() -> FakeKit:
	var k := FakeKit.new()
	k.signed_in = true
	k.display_name = "Alex"
	return k


func test_without_the_add_on_nothing_happens() -> void:
	var g := XoriaGameCenter.create()
	if XoriaGameCenter.is_supported():
		pending("this build has the add-on")
		return
	assert_false(g.available())
	g.start()
	g.submit_score("x", 1)
	assert_false(g.is_signed_in())
	assert_eq(g.player_name(), "")


func test_a_signed_in_player_is_picked_up_quietly() -> void:
	var k := _signed_in_kit()
	var g := XoriaGameCenter.create(k)
	watch_signals(g)
	assert_true(g.available())
	g.start()
	assert_eq(k.asked, 1)
	k.authenticated.emit(true, "")
	assert_true(g.is_signed_in())
	assert_eq(g.player_name(), "Alex")
	assert_signal_emitted_with_parameters(g, "signed_in", ["Alex"])


func test_it_asks_game_center_once_a_run() -> void:
	var k := FakeKit.new()
	var g := XoriaGameCenter.create(k)
	g.start()
	g.start()
	assert_eq(k.asked, 1)


func test_a_player_who_says_no_stays_signed_out_and_is_not_asked_again() -> void:
	var k := FakeKit.new()
	var g := XoriaGameCenter.create(k)
	watch_signals(g)
	g.start()
	k.authenticated.emit(false, "cancelled")
	assert_false(g.is_signed_in())
	assert_signal_emitted_with_parameters(g, "sign_in_failed", ["cancelled"])
	g.start()
	assert_eq(k.asked, 1, "no second sheet")


func test_an_ok_result_without_a_signed_in_player_is_a_failure() -> void:
	var k := FakeKit.new()
	var g := XoriaGameCenter.create(k)
	watch_signals(g)
	g.start()
	k.authenticated.emit(true, "")
	assert_signal_emitted(g, "sign_in_failed")
	assert_false(g.is_signed_in())


func test_scores_and_achievements_go_through_only_when_signed_in() -> void:
	var k := _signed_in_kit()
	var g := XoriaGameCenter.create(k)
	g.submit_score("wins", 3)
	g.report_achievement("first_win", 100.0)
	assert_eq(k.scores.size(), 0, "not signed in yet")
	g.start()
	k.authenticated.emit(true, "")
	g.submit_score("wins", 3)
	g.report_achievement("first_win", 100.0)
	g.show_leaderboard("wins")
	g.show_achievements()
	assert_eq(k.scores, [["wins", 3]])
	assert_eq(k.achievements, [["first_win", 100.0]])
	assert_eq(k.panels, ["leaderboard:wins", "achievements"])


func test_reports_and_panel_failures_are_passed_on() -> void:
	var k := _signed_in_kit()
	var g := XoriaGameCenter.create(k)
	watch_signals(g)
	k.score_submitted.emit(false, "wins", "offline")
	assert_signal_emitted_with_parameters(g, "reported", [false, "wins", "offline"])
	k.panel_failed.emit("achievements", "no metadata")
	assert_signal_emitted_with_parameters(g, "panel_failed", ["achievements", "no metadata"])


func test_the_corner_badge_follows_sign_in() -> void:
	var k := _signed_in_kit()
	var g := XoriaGameCenter.create(k)
	g.set_access_point(true)
	assert_eq(k.panels, [], "not signed in yet")
	g.start()
	k.authenticated.emit(true, "")
	g.set_access_point(true)
	g.set_access_point(false)
	assert_eq(k.panels, ["badge:true", "badge:false"])


func test_a_name_with_accents_or_emoji_arrives_whole() -> void:
	var k := _signed_in_kit()
	# The add-on reads the name's UTF-8 bytes as one character each.
	k.display_name = _as_latin1("Zoë🌲")
	var g := XoriaGameCenter.create(k)
	g.start()
	k.authenticated.emit(true, "")
	assert_eq(g.player_name(), "Zoë🌲")


func test_a_name_that_arrived_whole_is_left_alone() -> void:
	for n: String in ["Alex", "Zoë", "é", "Ana 雪", ""]:
		assert_eq(XoriaGameCenter.readable(n), n)


func test_me_is_not_a_name() -> void:
	var k := _signed_in_kit()
	k.display_name = "Me"
	var g := XoriaGameCenter.create(k)
	g.start()
	k.authenticated.emit(true, "")
	assert_true(g.is_signed_in())
	assert_eq(g.player_name(), "")


func _as_latin1(text: String) -> String:
	var out := ""
	for b in text.to_utf8_buffer():
		out += String.chr(b)
	return out
