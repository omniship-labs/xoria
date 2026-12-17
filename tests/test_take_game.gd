extends GutTest
## Taking a game with you (issue #329): a game that began close by finds its
## way onto the relay when a friend walks away, and a game played on one device
## can be sent to a friend far away.

const M = preload("res://net/messages.gd")
const SAVES := ["user://test_take_a.json", "user://test_take_b.json",
	"user://test_take_games_a.json", "user://test_take_games_b.json"]

var relay: XoriaFakeRelay
var air: XoriaFakeTransport.Air
var now := 0


func _clean() -> void:
	for p in SAVES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()
	air = XoriaFakeTransport.Air.new()
	now = 0


func after_each() -> void:
	_clean()


func _relay(save: String) -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new(save)
	t.make_socket = relay.socket
	t.clock = func() -> int: return now
	return t


func _lobby(t: XoriaTransport, id: String, n: String, games_path: String) -> XoriaNearbyLobby:
	var l := XoriaNearbyLobby.new(t, XoriaNearbyGames.load_from(games_path), id, n)
	l.open()
	return l


func _pump(lobbies: Array, rounds := 8) -> void:
	for i in rounds:
		for l: XoriaNearbyLobby in lobbies:
			l.poll()


func test_a_game_close_by_goes_on_over_the_relay_when_a_friend_walks_away() -> void:
	var near_a := XoriaFakeTransport.new(air)
	var near_b := XoriaFakeTransport.new(air)
	var alex := _lobby(XoriaMultiTransport.new(near_a, _relay(SAVES[0])), "aaaa0001", "Alex", SAVES[2])
	var sam := _lobby(XoriaMultiTransport.new(near_b, _relay(SAVES[1])), "bbbb0002", "Sam", SAVES[3])
	var both := [alex, sam]
	_pump(both)
	assert_true(alex.play_with("bbbb0002"))
	_pump(both)
	assert_true(sam.accept(sam.pending.keys()[0]))
	_pump(both)
	assert_not_null(alex.current)
	assert_not_null(sam.current)
	# Sam walks out of Wi-Fi reach.
	near_b.set_reachable(false)
	_pump(both)
	assert_false(alex.away, "the relay link carries the game, so Alex sees no one leave")
	assert_false(sam.away)
	var side: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
	var other: XoriaNearbyLobby = sam if side == alex else alex
	assert_true(side.current.play(side.current.board().legal_moves()[0]))
	_pump(both)
	assert_eq(other.current.record.moves(), side.current.record.moves(), "the move arrived over the relay")


func test_a_friend_who_never_got_the_code_is_just_away() -> void:
	var near_a := XoriaFakeTransport.new(air)
	var near_b := XoriaFakeTransport.new(air)
	# Sam's device has no far link at all.
	var alex := _lobby(XoriaMultiTransport.new(near_a, _relay(SAVES[0])), "aaaa0001", "Alex", SAVES[2])
	var sam := _lobby(near_b, "bbbb0002", "Sam", SAVES[3])
	var both := [alex, sam]
	_pump(both)
	alex.play_with("bbbb0002")
	_pump(both)
	sam.accept(sam.pending.keys()[0])
	_pump(both)
	near_b.set_reachable(false)
	_pump(both)
	assert_true(alex.away, "no relay link: the game waits as before")


func test_a_game_from_one_device_is_sent_to_a_friend_far_away() -> void:
	var alex := _lobby(_relay(SAVES[0]), "aaaa0001", "Alex", SAVES[2])
	var sam := _lobby(_relay(SAVES[1]), "bbbb0002", "Sam", SAVES[3])
	var rec := XoriaRecord.new_game({})
	for i in 3:
		assert_true(rec.play(rec.board().legal_moves()[0]))
	var code := alex.send_game_far(rec, XoriaRules.CROSS)
	assert_eq(code.length(), 6)
	assert_true(sam.transport.join_far(code), "Sam opens the shared code")
	_pump([alex, sam])
	assert_eq(sam.pending.size(), 1, "the invite carries the game")
	var game_id: String = sam.pending.keys()[0]
	assert_true(sam.accept(game_id))
	_pump([alex, sam])
	assert_not_null(alex.current)
	assert_eq(sam.current.record.moves(), rec.moves(), "Sam's board has the same moves")
	assert_eq(sam.current.my_mark, XoriaRules.RING)


func test_a_finished_game_is_not_sent() -> void:
	var alex := _lobby(_relay(SAVES[0]), "aaaa0001", "Alex", SAVES[2])
	var rec := XoriaRecord.new_game({})
	while not rec.board().is_over():
		rec.play(rec.board().legal_moves()[0])
	assert_eq(alex.send_game_far(rec, XoriaRules.CROSS), "")


func test_a_room_message_from_a_stranger_is_ignored() -> void:
	var alex := _lobby(_relay(SAVES[0]), "aaaa0001", "Alex", SAVES[2])
	alex.transport.message_received.emit("cccc0003", M.room("g1", "ABCDEF"))
	assert_eq(alex.transport.rooms.size(), 0, "no game open with them, so no code joined")
