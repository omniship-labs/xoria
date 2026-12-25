extends GutTest
## Online play over the relay (issue #323): codes, friends finding each other
## through a code, held messages for a friend who is away, refusals, and a
## whole game through the nearby lobby on the relay transport.

const M = preload("res://net/messages.gd")
const SAVES := ["user://test_relay_a.json", "user://test_relay_b.json", "user://test_relay_c.json",
	"user://test_relay_games_a.json", "user://test_relay_games_b.json"]

var relay: XoriaFakeRelay
var now := 0


func _clean() -> void:
	for p in SAVES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()
	now = 0


func after_each() -> void:
	_clean()


func make(id: String, n: String, save := "") -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new(save)
	t.make_socket = relay.socket
	t.clock = func() -> int: return now
	t.advertise(id, {"name": n, "protocol": M.PROTOCOL})
	return t


func pump(ts: Array, rounds := 4) -> void:
	for i in rounds:
		for t: XoriaRelayTransport in ts:
			t.poll()


func test_codes_are_six_characters_from_the_nearby_alphabet() -> void:
	var t := make("aaaa0001", "Alex")
	for i in 50:
		var c := t.random_code()
		assert_eq(c.length(), 6)
		assert_eq(XoriaRelayTransport.clean_code(c), c)


func test_typed_codes_are_tidied() -> void:
	assert_eq(XoriaRelayTransport.clean_code(" k7rm-2q "), "K7RM2Q")
	assert_eq(XoriaRelayTransport.clean_code("oil234"), "011234")
	assert_eq(XoriaRelayTransport.clean_code("K7RM"), "")
	assert_eq(XoriaRelayTransport.clean_code("K7RM2U"), "")


func test_my_code_stays_the_same_until_a_friend_arrives() -> void:
	var a := make("aaaa0001", "Alex")
	var code := a.my_code()
	assert_eq(a.my_code(), code)
	assert_eq(a.invite_link(), "https://xoria.omniship.dev/?join=%s" % code)
	var b := make("bbbb0002", "Sam")
	b.join_code(code)
	pump([a, b])
	assert_ne(a.my_code(), code, "the code now belongs to the game with Sam")


func test_a_friend_with_the_code_finds_you_and_you_find_them() -> void:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	watch_signals(a)
	watch_signals(b)
	var code := a.my_code()
	pump([a])
	assert_true(b.join_code(code.to_lower()))
	pump([a, b])
	assert_signal_emitted(b, "peer_found")
	var found: Array = get_signal_parameters(b, "peer_found")
	assert_eq(found[0], "aaaa0001")
	assert_eq(found[1]["name"], "Alex")
	assert_true(found[1]["code"], "reached by a code")
	assert_signal_emitted(a, "peer_found")
	assert_eq(get_signal_parameters(a, "peer_found")[0], "bbbb0002")
	assert_eq(a.peers(), PackedStringArray(["bbbb0002"]))
	assert_eq(b.peers(), PackedStringArray(["aaaa0001"]))


func test_messages_go_both_ways() -> void:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	b.join_code(a.my_code())
	pump([a, b])
	watch_signals(a)
	watch_signals(b)
	assert_true(a.send("bbbb0002", M.move("g1", 0, 40)))
	assert_true(b.send("aaaa0001", M.ack("g1", 0, true)))
	pump([a, b])
	assert_signal_emitted(b, "message_received")
	var got: Array = get_signal_parameters(b, "message_received")
	assert_eq(got[0], "aaaa0001")
	assert_eq(got[1]["t"], M.MOVE)
	assert_eq(int(got[1]["move"]), 40, "JSON turns numbers into floats")
	assert_eq(get_signal_parameters(a, "message_received")[1]["t"], M.ACK)


func test_a_friend_who_drops_is_lost_and_gets_the_moves_made_meanwhile() -> void:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	b.join_code(a.my_code())
	pump([a, b])
	watch_signals(a)
	var room := b.room_of("aaaa0001")
	(room.socket as XoriaFakeRelay.Socket)._drop()
	pump([a])
	assert_signal_emitted_with_parameters(a, "peer_lost", ["bbbb0002"])
	assert_true(a.send("bbbb0002", M.move("g1", 0, 40)), "the relay holds it")
	watch_signals(b)
	pump([b])
	assert_signal_emitted(b, "peer_lost", "this side noticed the drop too")
	now += 5000
	pump([a, b])
	assert_signal_emitted(b, "message_received")
	assert_eq(get_signal_parameters(b, "message_received")[1]["t"], M.MOVE)
	assert_signal_emitted(a, "peer_found", "found again after the reconnect")


func test_a_code_nobody_made_fails() -> void:
	var b := make("bbbb0002", "Sam")
	watch_signals(b)
	assert_true(b.join_code("ZZZZZZ"))
	pump([b])
	assert_signal_emitted_with_parameters(b, "code_failed", ["ZZZZZZ"])
	assert_false(b.join_code("nope"))


func test_a_third_player_is_turned_away() -> void:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	var c := make("cccc0003", "Kai")
	var code := a.my_code()
	b.join_code(code)
	pump([a, b])
	watch_signals(c)
	c.join_code(code)
	pump([a, b, c])
	assert_signal_emitted_with_parameters(c, "code_failed", [code])


func test_rooms_with_a_friend_are_kept_for_next_time() -> void:
	var a := make("aaaa0001", "Alex", SAVES[0])
	var b := make("bbbb0002", "Sam", SAVES[1])
	var code := a.my_code()
	b.join_code(code)
	pump([a, b])
	a.close()
	var again := make("aaaa0001", "Alex", SAVES[0])
	assert_true(again.rooms.has(code))
	assert_eq(again.room_of("bbbb0002").friend_name, "Sam")
	watch_signals(again)
	pump([again, b])
	assert_signal_emitted(again, "peer_found", "reconnects to the saved code by itself")


func test_a_whole_game_through_the_lobby() -> void:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	var alex := XoriaNearbyLobby.new(a, XoriaNearbyGames.load_from(SAVES[3]), "aaaa0001", "Alex")
	var sam := XoriaNearbyLobby.new(b, XoriaNearbyGames.load_from(SAVES[4]), "bbbb0002", "Sam")
	alex.open()
	sam.open()
	var code := alex.my_code()
	assert_eq(code.length(), 6)
	assert_true(sam.join_code(code))
	var lobbies := [alex, sam]
	for i in 6:
		for l: XoriaNearbyLobby in lobbies:
			l.poll()
	assert_eq(alex.pending.size(), 1, "Sam's invite reached Alex")
	assert_true(alex.accept(alex.pending.keys()[0]))
	for i in 6:
		for l: XoriaNearbyLobby in lobbies:
			l.poll()
	assert_not_null(alex.current)
	assert_not_null(sam.current)
	var guard := 0
	while alex.current and alex.current.state == XoriaNearbyMatch.State.PLAYING and guard < 200:
		var side: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
		side.current.play(side.current.board().legal_moves()[0])
		for i in 3:
			for l: XoriaNearbyLobby in lobbies:
				l.poll()
		guard += 1
	assert_eq(alex.current.record.moves(), sam.current.record.moves(), "both saw the same game")
	assert_ne(alex.current.state, XoriaNearbyMatch.State.PLAYING, "the game reached its end")


func _linked_pair() -> Array:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Blake")
	var code := a.my_code()
	b.join_code(code)
	pump([a, b], 6)
	return [a, b, code]


func test_a_silent_link_is_dropped_and_comes_back() -> void:
	var p := _linked_pair()
	var a: XoriaRelayTransport = p[0]
	var b: XoriaRelayTransport = p[1]
	watch_signals(b)
	now = 30000 # a PING goes out and the relay answers
	pump([a, b])
	var sock: XoriaFakeRelay.Socket = b.rooms[p[2]].socket
	sock.muted = true
	now = 60000
	pump([a, b])
	assert_signal_not_emitted(b, "peer_lost", "not silent for long enough yet")
	now = 30000 + XoriaRelayTransport.DEAD_MS
	pump([a, b])
	assert_signal_emitted(b, "peer_lost", "silence after the relay had answered cuts the link")
	now += 100
	pump([a, b], 8)
	assert_true(b.peers().has("aaaa0001"), "and it reconnects and finds the friend again")


func test_an_older_relay_that_never_answers_is_not_cut_off() -> void:
	relay.answers_pings = false
	var p := _linked_pair()
	var a: XoriaRelayTransport = p[0]
	var b: XoriaRelayTransport = p[1]
	for step in 10:
		now += 20000
		pump([a, b], 2)
	assert_true(b.peers().has("aaaa0001"))
	assert_not_null(b.rooms[p[2]].socket)


func test_a_message_to_a_dead_link_is_held_not_lost() -> void:
	var p := _linked_pair()
	var a: XoriaRelayTransport = p[0]
	var b: XoriaRelayTransport = p[1]
	b.rooms[p[2]].socket.muted = true
	watch_signals(b)
	# What the real relay does once it sees the socket is dead: it closes it
	# and holds the message. Here the link closes and a message waits.
	b.rooms[p[2]].socket._drop(4001)
	a.send("bbbb0002", M.hello("aaaa0001", "Alex", -1))
	pump([a, b], 2)
	now += 3000
	pump([a, b], 8)
	assert_true(b.peers().has("aaaa0001"))
