extends GutTest
## Backfill (issue #330): a device that played before achievements existed
## starts from its scoreboard.

const PATH := "user://test_backfill_achievements.json"
const SB_PATH := "user://test_backfill_scoreboard.json"
const Outcome = XoriaScoreboard.Outcome


func before_each() -> void:
	for p in [PATH, SB_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func after_all() -> void:
	before_each()


func _board() -> XoriaScoreboard:
	var sb := XoriaScoreboard.new()
	sb.path = SB_PATH
	return sb


func test_scoreboard_becomes_stats_and_earned() -> void:
	var sb := _board()
	sb.record("computer:beginner", "Beginner", Outcome.WIN)
	sb.record("computer:beginner", "Beginner", Outcome.LOSS)
	sb.record("computer:strong", "Strong", Outcome.TIE)
	sb.record("computer:expert", "Expert", Outcome.TIE)
	var a := XoriaAchievements.load_from(PATH)
	var n := a.backfill_from(sb)
	assert_eq(a.stat("beginner").wins, 1)
	assert_eq(a.stat("beginner").losses, 1)
	assert_true(a.is_earned("first_win"))
	assert_true(a.is_earned("beat_beginner"))
	assert_true(a.is_earned("humble_pie"))
	assert_true(a.is_earned("full_tie"))
	assert_false(a.is_earned("beat_strong"))
	assert_false(a.is_earned("every_land"))
	assert_true(a.is_earned("tie_expert"))
	assert_eq(n, 5)


func test_friends_count_toward_ten_friends() -> void:
	var sb := _board()
	for i in 10:
		sb.record("friend:id%d" % i, "F%d" % i, Outcome.LOSS)
	var a := XoriaAchievements.load_from(PATH)
	a.backfill_from(sb)
	assert_true(a.is_earned("ten_friends"))
	assert_false(a.is_earned("first_win"))


func test_does_nothing_when_already_recorded() -> void:
	var sb := _board()
	sb.record("computer:casual", "Casual", Outcome.WIN)
	var a := XoriaAchievements.load_from(PATH)
	assert_gt(a.backfill_from(sb), 0)
	assert_eq(a.backfill_from(sb), 0)
	assert_eq(a.stat("casual").wins, 1)


func test_is_saved_and_silent() -> void:
	var sb := _board()
	sb.record("computer:expert", "Expert", Outcome.WIN)
	var a := XoriaAchievements.load_from(PATH)
	watch_signals(a)
	a.backfill_from(sb)
	assert_signal_not_emitted(a, "unlocked")
	assert_true(XoriaAchievements.load_from(PATH).is_earned("beat_expert"))
