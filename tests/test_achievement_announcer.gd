extends GutTest
## One announcement per unlock (issue #412): Apple's banner for a player signed
## in to Game Center, the game's toast for everyone else.

const PATH := "user://test_achievement_announcer.json"
const FakeKit = preload("res://tests/test_game_center.gd").FakeKit
const STORE_ID := "dev.omniship.xoria.ach.first_steps"

var kit: FakeKit
var gc: XoriaGameCenter
var toast: XoriaAchievementToast
var achievements: XoriaAchievements
var reports: XoriaGameCenterReports
var announcer: XoriaAchievementAnnouncer


func before_each() -> void:
	_forget()
	kit = FakeKit.new()
	gc = XoriaGameCenter.create(kit)
	gc.start()
	toast = XoriaAchievementToast.new()
	add_child_autofree(toast)
	achievements = XoriaAchievements.load_from(PATH)
	reports = XoriaGameCenterReports.new(gc, achievements)
	announcer = XoriaAchievementAnnouncer.new(toast, gc)
	achievements.unlocked.connect(announcer.announce)
	watch_signals(toast)


func after_all() -> void:
	_forget()


func _forget() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _sign_in() -> void:
	kit.signed_in = true
	kit.authenticated.emit(true, "")


func test_signed_out_shows_the_toast() -> void:
	achievements.earn("first_steps")
	assert_true(toast.visible)
	assert_eq(toast.showing, "first_steps")
	assert_eq(kit.achievements, [])


func test_signed_in_leaves_it_to_apple_and_plays_the_sound_once() -> void:
	_sign_in()
	achievements.earn("first_steps")
	assert_eq(kit.achievements, [[STORE_ID, 100.0]])
	assert_false(toast.visible)
	kit.achievement_reported.emit(true, STORE_ID, "")
	assert_false(toast.visible)
	assert_signal_emit_count(toast, "shown", 1)
	toast._process(toast.HOLD + 0.1)
	assert_eq(toast.showing, "")
	toast.push("first_win")
	assert_true(toast.visible, "the next toast is drawn as usual")


func test_a_report_that_fails_shows_the_toast() -> void:
	_sign_in()
	achievements.earn("first_steps")
	kit.achievement_reported.emit(false, STORE_ID, "offline")
	assert_true(toast.visible)
	assert_signal_emit_count(toast, "shown", 1)
	kit.achievement_reported.emit(false, STORE_ID, "offline")
	assert_eq(toast.queue.size(), 0, "only once")


func test_failed_progress_and_scores_show_nothing() -> void:
	_sign_in()
	kit.achievement_reported.emit(false, "dev.omniship.xoria.ach.wanderer", "offline")
	kit.score_submitted.emit(false, "dev.omniship.xoria.lb.online_wins", "offline")
	assert_signal_not_emitted(toast, "shown")


func test_a_late_failure_does_not_cover_the_next_game() -> void:
	_sign_in()
	achievements.earn("first_steps")
	announcer.clear()
	kit.achievement_reported.emit(false, STORE_ID, "offline")
	assert_false(toast.visible)
