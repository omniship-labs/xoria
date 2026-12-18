extends GutTest
## Game Center sign-in (issue #332), through a stand-in for the plugin's
## GameCenterManager.

class FakePlayer:
	extends RefCounted
	var is_authenticated := false
	var display_name := ""
	var game_player_id := ""


class FakeManager:
	extends RefCounted
	signal authentication_result(status: bool)
	signal authentication_error(error: String)
	var local_player := FakePlayer.new()
	var asked := 0

	func authenticate() -> void:
		asked += 1


func test_without_the_plugin_nothing_happens() -> void:
	var g := XoriaGameCenter.create()
	if XoriaGameCenter.is_supported():
		pending("this build has the plugin")
		return
	assert_false(g.available())
	g.start()
	assert_false(g.is_signed_in())
	assert_eq(g.player_name(), "")


func test_a_signed_in_player_is_picked_up_quietly() -> void:
	var m := FakeManager.new()
	var g := XoriaGameCenter.create(m)
	watch_signals(g)
	assert_true(g.available())
	g.start()
	assert_eq(m.asked, 1)
	m.local_player.is_authenticated = true
	m.local_player.display_name = "Alex"
	m.local_player.game_player_id = "G:123"
	m.authentication_result.emit(true)
	assert_true(g.is_signed_in())
	assert_eq(g.player_name(), "Alex")
	assert_eq(g.player_id(), "G:123")
	assert_signal_emitted_with_parameters(g, "signed_in", ["Alex"])


func test_it_asks_game_center_once_a_run() -> void:
	var m := FakeManager.new()
	var g := XoriaGameCenter.create(m)
	g.start()
	g.start()
	assert_eq(m.asked, 1)


func test_a_player_who_says_no_stays_signed_out() -> void:
	var m := FakeManager.new()
	var g := XoriaGameCenter.create(m)
	watch_signals(g)
	g.start()
	m.authentication_error.emit("cancelled")
	assert_false(g.is_signed_in())
	assert_signal_emitted_with_parameters(g, "sign_in_failed", ["cancelled"])
	g.start()
	assert_eq(m.asked, 1, "no second sheet")


func test_a_false_result_is_a_failure() -> void:
	var m := FakeManager.new()
	var g := XoriaGameCenter.create(m)
	watch_signals(g)
	g.start()
	m.authentication_result.emit(false)
	assert_signal_emitted(g, "sign_in_failed")
	assert_false(g.is_signed_in())
