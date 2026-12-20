extends GutTest
## The dimming behind a screen reaches the screen's edges, under the clock and
## the home bar, instead of stopping in a line at the safe area. The relay goes
## round a phone's own close-by links, so Invite a friend has a code to send.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_screen_edges.cfg"

## Kept for the whole test: a relay's sockets come from it.
var fake_relay: XoriaFakeRelay


func after_each() -> void:
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


func _main(transport: XoriaTransport = null, far: XoriaTransport = null) -> Node:
	var st := XoriaSettings.load_from(SETTINGS)
	st.player_id = "aaaa0001aaaa0001"
	st.set_value("player_name", "Alex")
	var main: Node = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.ask_name = false
	main.ask_rules = false
	if transport:
		main.transport = transport
	if far:
		main.far_transport = far
	add_child_autofree(main)
	return main


func test_the_dimming_reaches_past_the_notch_and_home_bar() -> void:
	var main := _main()
	await wait_process_frames(2)
	var s: XoriaScreens = main.screens
	s.safe_insets = Vector4(0, 59, 0, 34)
	s._stretch_backdrops()
	var dim: Control = s._backdrop_of(s.new_game)
	assert_not_null(dim)
	assert_eq(dim.offset_top, -59.0, "up under the clock")
	assert_eq(dim.offset_bottom, 34.0, "down under the home bar")
	s.set_keyboard_height_px(0)
	assert_eq(dim.offset_top, -59.0, "kept as the keyboard comes and goes")


func test_the_relay_goes_round_the_phones_own_links() -> void:
	var air := XoriaFakeTransport.Air.new()
	var pair := XoriaMultiTransport.new(XoriaFakeTransport.new(air), XoriaFakeTransport.new(air))
	var relay := XoriaRelayTransport.new("")
	fake_relay = XoriaFakeRelay.new()
	relay.make_socket = fake_relay.socket
	var main := _main(pair, relay)
	assert_true(main.transport is XoriaMultiTransport)
	assert_eq((main.transport as XoriaMultiTransport).far, relay, "the internet link is there")
	main.open_nearby()
	assert_false(main.lobby.far_code().is_empty(), "so an invite has a code")


func test_a_transport_that_already_has_the_relay_is_left_alone() -> void:
	var relay := XoriaRelayTransport.new("")
	fake_relay = XoriaFakeRelay.new()
	relay.make_socket = fake_relay.socket
	var both := XoriaMultiTransport.new(XoriaFakeTransport.new(XoriaFakeTransport.Air.new()), relay)
	var main := _main(both, relay)
	assert_eq(main.transport, both)
