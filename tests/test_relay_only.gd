extends GutTest
## The Mac App Store build opens no port, so its sandbox needs no permission for
## incoming connections: it reaches friends through the relay and, close by,
## over Bluetooth.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_relay_only_settings.json"
const GAMES := "user://test_relay_only_games.json"
const ROOMS := "user://test_relay_only_rooms.json"

var relay: XoriaFakeRelay
var main: Node


func _clean() -> void:
	for p in [SETTINGS, GAMES, ROOMS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()


func after_each() -> void:
	_clean()


func _open(only: bool, bluetooth := false) -> void:
	var s := XoriaSettings.load_from(SETTINGS)
	s.player_id = "aaaa0001"
	s.set_value("player_name", "Alex")
	main = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.nearby_games_path = GAMES
	main.ask_name = false
	main.ask_rules = false
	main.relay_only = only
	main.radio = XoriaBluetoothHelper.new()
	# Any file will do for a program that isn't started here.
	main.radio.program = "res://project.godot" if bluetooth else "user://no_such_program"
	var far := XoriaRelayTransport.new(ROOMS)
	far.make_socket = relay.socket
	main.far_transport = far
	add_child_autofree(main)


func test_no_close_by_link_and_so_no_port() -> void:
	_open(true)
	var near: XoriaTransport = (main.transport as XoriaMultiTransport).near
	assert_eq(near.get_script(), XoriaTransport, "the plain link, which opens nothing")
	assert_true((main.transport as XoriaMultiTransport).far is XoriaRelayTransport)


func test_other_apps_keep_the_close_by_link() -> void:
	_open(false)
	assert_true((main.transport as XoriaMultiTransport).near is XoriaEnetTransport)


func test_play_online_offers_an_invite_and_a_game_code() -> void:
	_open(true)
	main.open_nearby()
	assert_eq(main.screens.nearby.empty_label.text, XoriaNearbyScreen.NOBODY_ONLINE)
	assert_false(main.screens.nearby.invite_button.disabled)
	main.open_code_screen()
	assert_eq(main.far_waiting.length(), XoriaRelayTransport.CODE_LENGTH, "a code that works anywhere")


func test_bluetooth_is_its_one_close_by_link() -> void:
	_open(true, true)
	assert_true((main.transport as XoriaMultiTransport).near is XoriaBleTransport, "and no Wi-Fi beside it")
	assert_eq(main.screens.nearby.empty_label.text, XoriaNearbyScreen.NOBODY)


func test_other_computers_have_both() -> void:
	_open(false, true)
	var near := (main.transport as XoriaMultiTransport).near as XoriaMultiTransport
	assert_true(near.near is XoriaEnetTransport)
	assert_true(near.far is XoriaBleTransport)
