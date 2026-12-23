extends GutTest
## Widget taps (issue #304): a widget link opens the game it shows, or the
## Achievements screen, once the title has been shown.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_widget_link.cfg"
const SAVES := ["user://test_widget_link_a.json", "user://test_widget_link_b.json",
	"user://test_widget_link_rooms_a.json", "user://test_widget_link_rooms_b.json"]
const ALEX := "aaaa0001aaaa0001"
const SAM := "ffff0002ffff0002"

var main: Node
var relay: XoriaFakeRelay
var now := 0
var sam: XoriaNearbyLobby


func _clean() -> void:
	for p in SAVES + [SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _relay(save: String) -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new(save)
	t.make_socket = relay.socket
	t.clock = func() -> int: return now
	return t


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()
	now = 0
	var s := XoriaSettings.load_from(SETTINGS)
	s.player_id = ALEX
	s.set_value("player_name", "Alex")
	main = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.nearby_games_path = SAVES[0]
	main.ask_name = false
	main.ask_rules = false
	main.transport = XoriaFakeTransport.new(XoriaFakeTransport.Air.new())
	main.far_transport = _relay(SAVES[2])
	add_child_autofree(main)
	sam = XoriaNearbyLobby.new(_relay(SAVES[3]), XoriaNearbyGames.load_from(SAVES[1]), SAM, "Sam")
	sam.open()


func after_each() -> void:
	_clean()


func pump(rounds := 8) -> void:
	for i in rounds:
		main.lobby.poll()
		sam.poll()


func _start_game_with_sam() -> String:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.show_screen(ng)
	ng.who_segments[1].pressed.emit()
	ng.set_online(true)
	ng.start_button.pressed.emit()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	assert_true(main.in_game)
	var game_id: String = main.lobby.games.ids()[0]
	main.show_title()
	sam.leave_current()
	pump()
	return game_id


func test_a_game_link_opens_that_game() -> void:
	var game_id := _start_game_with_sam()
	assert_false(main.in_game)
	main._title_shown = true
	main._on_native_link("xoria://game?id=" + game_id)
	assert_eq(main.screens.current, main.screens.nearby, "Your games, asking the friend")
	pump()
	assert_true(sam.accept(game_id), "the friend is asked to carry on")
	pump()
	assert_true(main.in_game, "the widget's game opens")


func test_an_unknown_game_opens_your_games() -> void:
	main._title_shown = true
	main._on_native_link("xoria://game?id=nosuchgame")
	assert_false(main.in_game)
	assert_eq(main.screens.current, main.screens.nearby)


func test_the_record_widget_opens_achievements() -> void:
	main._title_shown = true
	main._on_native_link("xoria://achievements")
	assert_eq(main.screens.current, main.screens.achievements)


func test_a_link_before_the_title_waits_for_it() -> void:
	main._title_shown = false
	main._on_native_link("xoria://achievements")
	assert_ne(main.screens.current, main.screens.achievements)
	assert_eq(main.widget_link["open"], "achievements")
