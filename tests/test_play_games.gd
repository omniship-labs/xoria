extends GutTest
## Google Play Games (issues #335 and #336), through a stand-in for the
## Google Play Games Services plugin's singleton: quiet sign-in, and what is
## sent once somebody is signed in.

const PATH := "user://test_play_games.json"
const R = preload("res://core/rules.gd")
const Ids = preload("res://net/play_games_ids.gd")
const Reports = preload("res://net/play_games_reports.gd")


class FakePlugin:
	extends RefCounted
	signal userAuthenticated(ok: bool)
	signal currentPlayerLoaded(json: String)
	signal achievementUnlocked(unlocked: bool, id: String)
	signal scoreSubmitted(ok: bool, id: String)
	var calls := []

	func initialize() -> void:
		calls.append("initialize")

	func isAuthenticated() -> void:
		calls.append("isAuthenticated")

	func loadCurrentPlayer(force_reload: bool) -> void:
		calls.append(["player", force_reload])

	func unlockAchievement(id: String) -> void:
		calls.append(["unlock", id])

	func setAchievementSteps(id: String, steps: int) -> void:
		calls.append(["steps", id, steps])

	func submitScore(id: String, score: int) -> void:
		calls.append(["score", id, score])

	func showAllLeaderboards() -> void:
		calls.append("showAllLeaderboards")


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_all() -> void:
	before_each()


func _won_board(lands: Array) -> XoriaBoard:
	var b := XoriaBoard.new_game()
	b.winner = R.CROSS
	b.moves.resize(40)
	for land in lands:
		b.land_owner[land] = R.CROSS
	return b


func _unlock(id: String) -> Array:
	return ["unlock", Ids.ACHIEVEMENTS[id]]


func _steps(id: String, n: int) -> Array:
	return ["steps", Ids.ACHIEVEMENTS[id], n]


func _score(board: String, n: int) -> Array:
	return ["score", Ids.LEADERBOARDS.get(board, "missing " + board), n]


func test_without_the_plugin_nothing_happens() -> void:
	var g := XoriaPlayGames.create()
	if XoriaPlayGames.is_supported():
		pending("this build has the plugin")
		return
	assert_false(g.available())
	g.start()
	g.unlock("x")
	g.set_steps("x", 1)
	g.submit_score("x", 1)
	g.show_leaderboards()
	assert_false(g.is_signed_in())


func test_it_starts_the_library_first_and_asks_once_a_run() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	g.start()
	g.start()
	assert_eq(p.calls, ["initialize", "isAuthenticated"], "never opens a sign-in sheet")


func test_nobody_signed_in_is_fine() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	watch_signals(g)
	g.start()
	p.userAuthenticated.emit(false)
	assert_signal_emitted(g, "sign_in_failed")
	assert_signal_not_emitted(g, "signed_in")
	p.calls.clear()
	g.unlock("x")
	g.set_steps("x", 2)
	g.submit_score("x", 2)
	g.show_leaderboards()
	assert_eq(p.calls, [])


func test_google_s_answers_come_through() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	watch_signals(g)
	p.achievementUnlocked.emit(true, "abc")
	assert_signal_emitted_with_parameters(g, "reported", ["abc", true])


func test_every_achievement_has_its_own_google_id() -> void:
	var seen := {}
	for id in XoriaAchievements.ids():
		assert_true(Ids.ACHIEVEMENTS.has(id), "%s is in Play Console" % id)
		seen[Ids.ACHIEVEMENTS.get(id, "")] = true
	assert_eq(seen.size(), XoriaAchievements.LIST.size(), "no id is used twice")
	assert_eq(Ids.ACHIEVEMENTS.size(), XoriaAchievements.LIST.size(), "and none is left over")
	assert_true(Ids.GAME_ID.is_valid_int())


func test_what_was_earned_before_signing_in_arrives_at_sign_in() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	var a := XoriaAchievements.load_from(PATH)
	a.record_game("computer:casual", _won_board([0, 1, 2]), R.CROSS)
	a.earn("old_pine")
	a.add_walk("lands", 4)
	var r := Reports.new(g, a)
	g.start()
	assert_eq(p.calls, ["initialize", "isAuthenticated"], "nothing before sign-in")
	p.calls.clear()
	p.userAuthenticated.emit(true)
	for want in [_unlock("first_win"), _unlock("beat_casual"), _unlock("old_pine"),
			_steps("every_land", 3), _steps("wanderer", 1)]:
		assert_has(p.calls, want)
	assert_does_not_have(p.calls, _unlock("beat_expert"), "not earned")
	p.calls.clear()
	r.send_all()
	assert_eq(p.calls, [], "unchanged values are not sent again")


func test_progress_and_unlocks_go_as_they_happen() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	var a := XoriaAchievements.load_from(PATH)
	var r := Reports.new(g, a)
	g.start()
	p.userAuthenticated.emit(true)
	p.calls.clear()
	for land in 9:
		a.add_walk("lands", land)
	assert_eq(p.calls.filter(func(c: Array) -> bool: return c[1] == Ids.ACHIEVEMENTS["wanderer"]).size(), 9)
	assert_has(p.calls, _steps("wanderer", 9), "the last step, which unlocks it")
	assert_does_not_have(p.calls, _unlock("wanderer"), "Google unlocks a counted one by its steps")
	assert_not_null(r)


func test_every_board_has_its_own_google_id() -> void:
	var a := XoriaAchievements.load_from(PATH)
	for i in XoriaAchievements.RATE_MIN_GAMES:
		a.record_game("friend:aaaa0000aaaa0000", _won_board([0, 1, 2]), R.CROSS, true)
		for lv in XoriaScoreboard.LEVEL_KEYS:
			a.record_game("computer:" + lv, _won_board([0, 1, 2]), R.CROSS)
	var boards: Array = a.leaderboard_scores().keys()
	assert_eq(boards.size(), 15, "every board, the same ones as Game Center")
	var seen := {}
	for board in boards:
		assert_true(Ids.LEADERBOARDS.has(board), "%s is in Play Console" % board)
		seen[Ids.LEADERBOARDS.get(board, "")] = true
	assert_eq(seen.size(), boards.size(), "no id is used twice")
	assert_eq(Ids.LEADERBOARDS.size(), boards.size(), "and none is left over")


func test_scores_go_at_sign_in_and_as_they_change() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	var a := XoriaAchievements.load_from(PATH)
	for i in 10:
		a.record_game("computer:expert", _won_board([0, 1, 2]), R.CROSS)
	var r := Reports.new(g, a)
	g.start()
	p.userAuthenticated.emit(true)
	for want in [_score("wins_expert", 10), _score("win_rate_expert", 1000), _score("fewest_moves_expert", 40)]:
		assert_has(p.calls, want)
	assert_does_not_have(p.calls, _score("online_wins", 0), "nobody is listed with nothing won")
	p.calls.clear()
	r.send_all()
	assert_eq(p.calls, [], "unchanged scores are not sent again")
	a.record_game("friend:aaaa0000aaaa0000", _won_board([0, 1, 2]), R.CROSS, true)
	assert_has(p.calls, _score("online_wins", 1))
	assert_has(p.calls, _score("online_wins.weekly", 1))


func test_a_score_that_did_not_arrive_goes_again() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	var a := XoriaAchievements.load_from(PATH)
	a.record_game("computer:expert", _won_board([0, 1, 2]), R.CROSS)
	var r := Reports.new(g, a)
	g.start()
	p.userAuthenticated.emit(true)
	p.scoreSubmitted.emit(false, Ids.LEADERBOARDS.get("wins_expert", ""))
	p.scoreSubmitted.emit(true, Ids.LEADERBOARDS.get("fewest_moves_expert", ""))
	p.calls.clear()
	r.send_all()
	assert_eq(p.calls, [_score("wins_expert", 1)])


func test_weekly_wins_follow_google_s_week() -> void:
	var a := XoriaAchievements.load_from(PATH)
	var r := Reports.new(XoriaPlayGames.create(FakePlugin.new()), a)
	var sunday := int(Time.get_unix_time_from_datetime_string("2026-12-27T07:00:00"))
	a.fake_now = sunday - 1
	a.record_game("computer:expert", _won_board([0, 1, 2]), R.CROSS)
	assert_eq(a.leaderboard_scores()["wins_expert.weekly"], 1)
	a.fake_now = sunday
	assert_false(a.leaderboard_scores().has("wins_expert.weekly"), "Sunday 00:00 in UTC-7 starts a new week")
	assert_not_null(r)
	var apple := XoriaAchievements.new()
	Reports.new(XoriaPlayGames.create(), apple)
	if not XoriaPlayGames.is_supported():
		assert_eq(apple.week_start, XoriaAchievements.WEEK_START, "other devices keep Game Center's week")


func test_the_leaderboards_open_only_when_signed_in() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	g.show_leaderboards()
	assert_eq(p.calls, [])
	g.start()
	p.userAuthenticated.emit(true)
	p.calls.clear()
	g.show_leaderboards()
	assert_eq(p.calls, ["showAllLeaderboards"])


func test_the_name_is_asked_for_only_when_signed_in() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	watch_signals(g)
	g.load_name()
	assert_eq(p.calls, [])
	g.start()
	p.userAuthenticated.emit(true)
	p.calls.clear()
	g.load_name()
	assert_eq(p.calls, [["player", false]])
	p.currentPlayerLoaded.emit('{"displayName":"Zoë🌲","playerId":"a_1"}')
	assert_signal_emitted_with_parameters(g, "name_loaded", ["Zoë🌲"])


func test_an_answer_without_a_name_is_ignored() -> void:
	var p := FakePlugin.new()
	var g := XoriaPlayGames.create(p)
	watch_signals(g)
	for json: String in ["", "not json", "[]", "{}", '{"displayName":""}', '{"displayName":null}']:
		p.currentPlayerLoaded.emit(json)
	assert_signal_not_emitted(g, "name_loaded")
