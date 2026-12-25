extends GutTest
## Online play in the game (issues #325, #403): New game opens Play online, Send an invite shows the code, the friend types it in Have a code?
## and Join, and the game starts on both sides with no second tap. Your games
## lists games with friends far away, and a mistyped code says so.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_far_play.cfg"
const SAVES := ["user://test_far_play_a.json", "user://test_far_play_b.json",
	"user://test_far_play_rooms_a.json", "user://test_far_play_rooms_b.json",
	"user://test_far_play_c.json", "user://test_far_play_rooms_c.json"]
const ALEX := "aaaa0001aaaa0001"
const SAM := "ffff0002ffff0002"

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


func pump(rounds := 8) -> void:
	for i in rounds:
		main.lobby.poll()
		sam.poll()


func open_far() -> void:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.show_screen(ng)
	ng.who_segments[1].pressed.emit()
	ng.set_online(true)
	ng.start_button.pressed.emit()


func test_new_game_opens_play_online() -> void:
	open_far()
	assert_eq(main.screens.current, main.screens.nearby)
	assert_false(main.screens.nearby.games_rows.visible, "no games with friends yet")
	assert_true(main.screens.new_game.who_segments[1].button_pressed, "A friend stays chosen")
	assert_eq(main.screens.new_game.start_button.text, "Find a friend")
	assert_true(main.screens.new_game._seats.visible, "who starts shows online too")


func test_send_an_invite_shows_a_six_letter_code_and_a_waiting_row() -> void:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.far_sent)
	var code: String = main.screens.far_sent.code_boxes.text
	assert_eq(code.length(), 6)
	assert_eq(XoriaRelayTransport.clean_code(code), code)
	main.screens.far_sent.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.nearby)
	var row: HBoxContainer = main.screens.nearby.games_rows.get_child(0).get_meta("row")
	assert_true(row.has_meta("waiting"), "the invite waits in Your games")
	(row.get_meta("waiting") as Button).pressed.emit()
	assert_eq(main.screens.current, main.screens.far_sent)
	assert_eq(main.screens.far_sent.code_boxes.text, code, "the same code until a friend arrives")


func test_who_starts_goes_with_the_invite() -> void:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.show_screen(ng)
	ng.who_segments[1].pressed.emit()
	ng.set_online(true)
	(ng._seats.get_meta("segments")[1] as Button).pressed.emit() # Your friend starts
	ng.start_button.pressed.emit()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	assert_true(sam.join_far(code))
	pump()
	assert_true(main.in_game)
	assert_not_null(sam.current)
	assert_eq(sam.current.my_mark, XoriaRules.CROSS, "Sam, the friend, starts as Alex chose")


func test_the_friend_types_the_code_and_the_game_starts_on_both_sides() -> void:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	assert_true(sam.join_far(code), "Sam types Alex's code and taps Join")
	pump()
	assert_true(main.in_game, "Alex's game starts without a second tap")
	assert_true(main.session.is_nearby())
	assert_not_null(sam.current, "and Sam's too")
	assert_false(main.screens.invite.visible, "no banner asks Alex again")
	assert_eq(main.far_waiting, "", "the invite was used")


func test_have_a_code_joins_a_friends_game() -> void:
	# Sam sends the invite this time; Alex types it.
	var code := sam.far_code()
	pump()
	open_far()
	main.screens.nearby.have_code_pressed.emit()
	assert_eq(main.screens.current, main.screens.cant_find)
	var scr: XoriaCantFindScreen = main.screens.cant_find
	assert_true(scr.play_button.disabled)
	assert_eq(scr.code_label.text.replace(" ", "").length(), 6, "Alex's own game code to read out")
	assert_true(scr.qr.visible, "and its link as a QR code")
	scr.code_boxes.edit.text = code.to_lower()
	scr.code_boxes.edit.text_changed.emit(scr.code_boxes.edit.text)
	assert_false(scr.play_button.disabled, "six letters, in any case, are enough")
	scr.play_button.pressed.emit()
	pump()
	assert_eq(sam.pending.size(), 1, "Sam is asked to play")
	assert_true(sam.accept(sam.pending.keys()[0]))
	pump()
	assert_true(main.in_game)


func test_a_mistyped_code_says_so() -> void:
	open_far()
	main.screens.nearby.have_code_pressed.emit()
	var scr: XoriaCantFindScreen = main.screens.cant_find
	scr.code_boxes.text = "ZZZZZZ"
	scr.code_boxes.changed.emit("ZZZZZZ")
	scr.play_button.pressed.emit()
	pump()
	assert_true(scr.note_label.visible)
	assert_string_contains(scr.note_label.text, "didn't work")


func test_your_games_lists_games_with_far_friends() -> void:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	assert_true(main.in_game)
	main.show_title()
	pump()
	open_far()
	var scr: XoriaNearbyScreen = main.screens.nearby
	assert_true(scr.games_rows.visible)
	var row: HBoxContainer = scr.games_rows.get_child(0).get_meta("row")
	assert_eq((row.get_meta("name") as Label).text, "Sam")
	assert_true(row.has_meta("continue"))


func test_code_boxes_tidy_what_is_typed() -> void:
	assert_eq(XoriaCodeBoxes.clean_typing("k7 rm-oi"), "K7RM01")
	assert_eq(XoriaCodeBoxes.clean_typing("K7RM2QXYZ"), "K7RM2Q")
	assert_eq(XoriaCodeBoxes.clean_typing("u!"), "", "letters a code never has are left out")


func _play_some_moves(n: int) -> void:
	main.session.set_local()
	main.start_game(0, {})
	for i in n:
		main.session.play(main.session.board().legal_moves()[0])


func test_go_online_sends_a_game_on_this_device_to_a_friend() -> void:
	_play_some_moves(3)
	main.screens.show_screen(main.screens.menu)
	assert_true(main.screens.menu.send_far_button.visible)
	assert_eq(main.screens.menu.send_far_button.accessibility_name, "Go online")
	main.screens.menu.send_far_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.far_sent)
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	assert_true(sam.join_far(code), "Sam types the code")
	pump(12)
	assert_not_null(sam.current, "Sam gets the game")
	assert_eq(sam.current.record.move_count(), 3, "moves and all")
	assert_true(main.in_game)
	assert_true(main.session.is_nearby())
	assert_eq(main.session.record.move_count(), 3)
	assert_true(main.session.is_friend_turn(), "Alex just moved, so it is Sam's turn")


func test_menu_hides_send_far_against_the_computer() -> void:
	main.session.set_computer(0)
	main.start_game(0, {})
	main.screens.show_screen(main.screens.menu)
	main.screens.menu.show_game(main.session)
	assert_false(main.screens.menu.send_far_button.visible)


func test_a_far_friends_turn_shows_one_quiet_line_and_their_invite_a_globe() -> void:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	assert_true(main.in_game)
	main.screens.hide_all()
	if not main.session.is_friend_turn():
		main.session.play(main.session.board().legal_moves()[0])
		pump()
	main._update_far_turn()
	assert_true(main.screens.far_turn.visible)
	assert_string_contains((main.screens.far_turn.get_meta("label") as Label).text, "Sam's turn")
	assert_true(main.is_far(SAM))


func test_the_banner_looks_the_same_however_the_friend_is_reached() -> void:
	var b := XoriaInviteBanner.new()
	add_child_autofree(b)
	b.show_invite("g1", "Sam", false, true)
	assert_false(b.globe.visible)
	assert_eq(b.line_label.text, "Wants to play")
	b.show_invite("g2", "Sam")
	assert_false(b.globe.visible)
	assert_eq(b.line_label.text, "Wants to play")


func test_game_over_offers_play_again_online_after_a_game_on_this_device() -> void:
	_play_some_moves(2)
	main.show_game_over(XoriaRules.TIED, 0)
	assert_true(main.screens.game_over.play_far_button.visible)
	main.screens.game_over.play_far_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.far_sent, "straight to the code to send")


func _start_with_sam() -> String:
	open_far()
	main.screens.nearby.invite_button.pressed.emit()
	var code: String = main.screens.far_sent.code_boxes.text
	pump()
	sam.join_far(code)
	pump()
	assert_true(main.in_game)
	return code


func test_typing_a_running_games_code_opens_its_board() -> void:
	var code := _start_with_sam()
	var game_id: String = main.nearby_match.game_id
	main.show_title()
	open_far()
	main.screens.nearby.have_code_pressed.emit()
	main.join_with_code(code)
	assert_true(main.in_game, "no Joining… to wait on")
	assert_null(main.screens.current)
	assert_eq(main.nearby_match.game_id, game_id)


func test_typing_your_own_code_says_so() -> void:
	open_far()
	main.screens.nearby.have_code_pressed.emit()
	main.join_with_code(main.far_waiting)
	assert_eq(main.screens.cant_find.note_label.text, main.OWN_CODE)


func test_a_move_while_elsewhere_shows_a_banner_that_opens_the_game() -> void:
	_start_with_sam()
	if not main.session.is_friend_turn():
		main.session.play(main.session.board().legal_moves()[0])
		pump()
	var game_id: String = main.nearby_match.game_id
	main.show_title()
	assert_true(sam.current.play(sam.current.board().legal_moves()[0]))
	pump()
	var banner: XoriaInviteBanner = main.screens.invite
	assert_true(banner.visible)
	assert_eq(banner.line_label.text, "Played. Your turn")
	banner.play_button.pressed.emit()
	assert_true(main.in_game)
	assert_eq(main.nearby_match.game_id, game_id)
	assert_false(main.session.is_friend_turn())


func test_the_connection_log_opens_from_the_frame_meter() -> void:
	_start_with_sam()
	main.screens.frame_meter.connection_log_button.pressed.emit()
	var panel: XoriaConnectionLogPanel = main.screens.connection_log
	assert_true(panel.visible)
	assert_string_contains(panel.words.text, "open now: game")
	assert_false(panel.words.text.contains("Sam"), "no names in it")
