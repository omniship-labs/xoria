extends GutTest
## What goes to Game Center (issue #334): earned achievements and progress, and
## scores, only for a signed-in player and only when they changed.

const PATH := "user://test_gc_reports.json"
const R = preload("res://core/rules.gd")
const Reports = preload("res://net/game_center_reports.gd")
const FakeKit = preload("res://tests/test_game_center.gd").FakeKit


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


func _setup(signed_in: bool) -> Array:
	var k := FakeKit.new()
	k.signed_in = signed_in
	var g := XoriaGameCenter.create(k)
	g.start()
	k.authenticated.emit(signed_in, "")
	var a := XoriaAchievements.load_from(PATH)
	var r := Reports.new(g, a)
	return [k, a, r]


func _ids(list: Array) -> Array:
	return list.map(func(x: Array) -> String: return x[0])


func test_ids_and_win_rates() -> void:
	assert_eq(Reports.achievement_id("first_win"), "dev.omniship.xoria.ach.first_win")
	assert_eq(Reports.leaderboard_id("online_wins"), "dev.omniship.xoria.lb.online_wins")
	assert_eq(Reports.score_value("online_win_rate", 0.5), 500)
	assert_eq(Reports.score_value("win_rate_expert", 0.25), 250)
	assert_eq(Reports.score_value("wins_expert", 3.0), 3)


func test_a_win_sends_the_unlock_and_the_scores() -> void:
	var s := _setup(true)
	var k: FakeKit = s[0]
	var a: XoriaAchievements = s[1]
	a.record_game("computer:expert", _won_board([0, 1, 2]), R.CROSS)
	var ids := _ids(k.achievements)
	assert_true("dev.omniship.xoria.ach.first_win" in ids)
	assert_true("dev.omniship.xoria.ach.beat_expert" in ids)
	assert_true(["dev.omniship.xoria.lb.wins_expert", 1] in k.scores)
	var progress := k.achievements.filter(func(x: Array) -> bool: return x[0].ends_with("every_land"))
	assert_eq(progress.size(), 1)
	assert_almost_eq(float(progress[0][1]), 33.33, 0.1, "progress counts")


func test_unchanged_values_are_not_sent_again() -> void:
	var s := _setup(true)
	var k: FakeKit = s[0]
	var a: XoriaAchievements = s[1]
	a.record_game("computer:expert", _won_board([0, 1, 2]), R.CROSS)
	var n := k.achievements.size() + k.scores.size()
	s[2].send_all()
	assert_eq(k.achievements.size() + k.scores.size(), n)


func test_nothing_is_sent_when_not_signed_in_until_sign_in() -> void:
	var k := FakeKit.new()
	var g := XoriaGameCenter.create(k)
	var a := XoriaAchievements.load_from(PATH)
	var r := Reports.new(g, a)
	a.record_game("computer:casual", _won_board([0, 1, 2]), R.CROSS)
	assert_eq(k.achievements, [])
	assert_eq(k.scores, [])
	k.signed_in = true
	g.start()
	k.authenticated.emit(true, "")
	assert_true("dev.omniship.xoria.ach.beat_casual" in _ids(k.achievements), "caught up at sign-in")
	assert_not_null(r)
