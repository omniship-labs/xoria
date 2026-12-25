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
	signal achievementUnlocked(unlocked: bool, id: String)
	var calls := []

	func initialize() -> void:
		calls.append("initialize")

	func isAuthenticated() -> void:
		calls.append("isAuthenticated")

	func unlockAchievement(id: String) -> void:
		calls.append(["unlock", id])

	func setAchievementSteps(id: String, steps: int) -> void:
		calls.append(["steps", id, steps])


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


func test_without_the_plugin_nothing_happens() -> void:
	var g := XoriaPlayGames.create()
	if XoriaPlayGames.is_supported():
		pending("this build has the plugin")
		return
	assert_false(g.available())
	g.start()
	g.unlock("x")
	g.set_steps("x", 1)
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
