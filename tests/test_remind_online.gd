extends GutTest
## Remind on Play online (Technical design, Online play, Reminders): a game
## with a friend far away who is away has Remind next to Continue; the
## relay's answer turns it into Reminded or says why not.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_remind_online.cfg"
const SAVES := ["user://test_remind_online_a.json", "user://test_remind_online_b.json",
	"user://test_remind_online_rooms_a.json", "user://test_remind_online_rooms_b.json"]
const ALEX := "aaaa0001aaaa0001"
const SAM := "ffff0002ffff0002"
const TOKEN := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

var main: Node
var relay: XoriaFakeRelay
var now := 0
var sam: XoriaNearbyLobby
var sam_relay: XoriaRelayTransport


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
	sam_relay = _relay(SAVES[3])
	sam = XoriaNearbyLobby.new(sam_relay, XoriaNearbyGames.load_from(SAVES[1]), SAM, "Sam")
	sam.open()


func after_each() -> void:
	_clean()


func pump(rounds := 8, with_sam := true) -> void:
	for i in rounds:
		main.lobby.poll()
		if with_sam:
			sam.poll()


func open_far() -> void:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.show_screen(ng)
	ng.who_segments[1].pressed.emit()
	ng.set_online(true)
	ng.start_button.pressed.emit()


## Alex and Sam start a game through Alex's code; Sam (with notifications on
## or off) then closes Xoria, and Alex opens Play online.
func play_then_sam_leaves(sam_allows: bool) -> HBoxContainer:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	assert_true(main.in_game)
	# Remind is for when it is Sam's turn.
	if not main.session.is_friend_turn():
		main.session.play(main.session.board().legal_moves()[0])
		pump()
	if sam_allows:
		sam_relay.set_push(TOKEN, false)
		pump()
	main.show_title()
	sam_relay.close()
	pump(8, false)
	open_far()
	var scr: XoriaNearbyScreen = main.screens.nearby
	return scr.games_rows.get_child(0).get_meta("row")


func test_remind_reaches_sam_and_says_reminded() -> void:
	var row := play_then_sam_leaves(true)
	assert_true(row.has_meta("continue"), "the game can still be picked up")
	assert_true(row.has_meta("remind"))
	var remind: Button = row.get_meta("remind")
	assert_eq(remind.text, "Remind")
	remind.pressed.emit()
	pump(8, false)
	assert_eq(relay.pings.size(), 1)
	assert_eq(relay.pings[0]["to"], SAM)
	var again: HBoxContainer = main.screens.nearby.games_rows.get_child(0).get_meta("row")
	var done: Button = again.get_meta("remind")
	assert_eq(done.text, "Reminded")
	assert_true(done.disabled)


func test_remind_says_when_sam_has_notifications_off() -> void:
	var row := play_then_sam_leaves(false)
	(row.get_meta("remind") as Button).pressed.emit()
	pump(8, false)
	var scr: XoriaNearbyScreen = main.screens.nearby
	assert_true(scr.note_label.visible)
	assert_eq(scr.note_label.text, "Sam hasn't turned on notifications for Xoria.")
	assert_eq(relay.pings.size(), 0)


func test_no_remind_while_sam_is_here() -> void:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	main.show_title()
	pump()
	open_far()
	var row: HBoxContainer = main.screens.nearby.games_rows.get_child(0).get_meta("row")
	assert_true(row.has_meta("continue"))
	assert_false(row.has_meta("remind"), "Sam is connected: just Continue")


func test_turn_pings_are_made_with_the_relay() -> void:
	assert_not_null(main.turn_pings)
	assert_not_null(main.push_notes)
	assert_false(main.push_notes.available(), "no native side in tests")
