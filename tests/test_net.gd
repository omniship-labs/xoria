extends GutTest
## Nearby play messages over a fake transport (issue #61): devices find each
## other by player id and name, an invite becomes a game, both sides finish it,
## and bad or out-of-turn messages change nothing.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")

var air: XoriaFakeTransport.Air
var a: XoriaFakeTransport
var b: XoriaFakeTransport


func before_each() -> void:
	air = XoriaFakeTransport.Air.new()
	a = XoriaFakeTransport.new(air)
	b = XoriaFakeTransport.new(air)
	a.advertise("alex", {"name": "Alex"})
	b.advertise("sam", {"name": "Sam"})


func pump(times: int = 3) -> void:
	for i in times:
		a.poll()
		b.poll()


## Wires b to answer the first invite it gets, and returns [host, guest].
func start_game(toggles: Dictionary = {}) -> Array:
	var guest_box := []
	b.message_received.connect(func(peer: String, msg: Dictionary) -> void:
		if msg["t"] == M.INVITE and guest_box.is_empty():
			guest_box.append(XoriaNearbyMatch.from_invite(b, peer, msg)))
	var host := XoriaNearbyMatch.invite(a, "sam", R.CROSS, toggles)
	pump()
	assert_eq(guest_box.size(), 1, "the invite arrived")
	var guest: XoriaNearbyMatch = guest_box[0]
	guest.accept()
	pump()
	return [host, guest]


func test_devices_find_each_other_by_name() -> void:
	watch_signals(a)
	pump()
	assert_signal_emitted_with_parameters(a, "peer_found", ["sam", {"name": "Sam"}])
	assert_eq(a.peers(), PackedStringArray(["sam"]))


func test_walking_away_is_seen_as_lost() -> void:
	pump()
	watch_signals(a)
	b.set_reachable(false)
	pump()
	assert_signal_emitted_with_parameters(a, "peer_lost", ["sam"])
	assert_false(a.send("sam", M.ping()), "can't reach a friend who is away")


func test_validate_accepts_every_message_kind() -> void:
	for msg in [M.hello("alex", "Alex"), M.invite("g1", {}, R.CROSS), M.accept("g1"),
			M.decline("g1"), M.move("g1", 0, 40), M.ack("g1", 0, true), M.resign("g1"),
			M.rematch("g1", "g2"), M.ping(), M.ping("g1")]:
		assert_true(M.validate(msg), "valid: %s" % msg)


func test_validate_rejects_bad_shapes() -> void:
	for msg in [null, "move", {}, {"t": "nope"}, {"t": M.MOVE, "game": "g1", "n": 0, "move": 81},
			{"t": M.MOVE, "game": "g1", "n": -1, "move": 3}, {"t": M.MOVE, "game": "", "n": 0, "move": 3},
			{"t": M.INVITE, "game": "g1", "toggles": {}, "mark": 3, "record": {}},
			{"t": M.HELLO, "protocol": 1, "id": "x", "name": "a very very very long name indeed"}]:
		assert_false(M.validate(msg), "invalid: %s" % [msg])


func test_validate_takes_json_numbers() -> void:
	var round_trip: Variant = JSON.parse_string(JSON.stringify(M.move("g1", 2, 40)))
	assert_true(M.validate(round_trip))


func test_garbage_on_the_wire_is_dropped() -> void:
	watch_signals(b)
	b.inject("alex", "{not json")
	b.inject("alex", JSON.stringify({"t": M.MOVE, "game": "g1"}))
	pump()
	assert_signal_not_emitted(b, "message_received")


func test_invite_and_accept_start_both_sides() -> void:
	var pair := start_game()
	var host: XoriaNearbyMatch = pair[0]
	var guest: XoriaNearbyMatch = pair[1]
	assert_eq(host.state, XoriaNearbyMatch.State.PLAYING)
	assert_eq(guest.state, XoriaNearbyMatch.State.PLAYING)
	assert_eq(guest.game_id, host.game_id)
	assert_eq(guest.my_mark, R.RING, "the friend takes the other mark")
	assert_true(host.is_my_turn())
	assert_false(guest.is_my_turn())


func test_decline_reaches_the_inviter() -> void:
	var box := []
	b.message_received.connect(func(peer: String, msg: Dictionary) -> void:
		box.append(XoriaNearbyMatch.from_invite(b, peer, msg)))
	var host := XoriaNearbyMatch.invite(a, "sam", R.CROSS)
	watch_signals(host)
	pump()
	box[0].decline()
	pump()
	assert_signal_emitted(host, "declined")
	assert_eq(host.state, XoriaNearbyMatch.State.DECLINED)


func test_a_whole_game_stays_in_step() -> void:
	var pair := start_game()
	var host: XoriaNearbyMatch = pair[0]
	var guest: XoriaNearbyMatch = pair[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var turns := 0
	while host.state == XoriaNearbyMatch.State.PLAYING and turns < 81:
		var side: XoriaNearbyMatch = host if host.is_my_turn() else guest
		var legal := side.board().legal_moves()
		assert_true(side.play(legal[rng.randi_range(0, legal.size() - 1)]))
		pump()
		assert_eq(guest.record.moves(), host.record.moves(), "both boards agree after move %d" % turns)
		turns += 1
	assert_eq(host.state, XoriaNearbyMatch.State.ENDED)
	assert_eq(guest.state, XoriaNearbyMatch.State.ENDED)
	assert_eq(guest.winner, host.winner)
	assert_ne(host.winner, R.NONE)


func test_out_of_turn_play_is_refused_locally() -> void:
	var pair := start_game()
	var guest: XoriaNearbyMatch = pair[1]
	assert_false(guest.play(40), "not the friend's turn yet")


func test_host_refuses_a_forged_move_and_resets_the_friend() -> void:
	var pair := start_game()
	var host: XoriaNearbyMatch = pair[0]
	var guest: XoriaNearbyMatch = pair[1]
	host.play(40) # centre land, centre field: the friend is sent to the centre land
	pump()
	watch_signals(guest)
	# A move outside the land the friend was sent to, forced past the guest's own check.
	guest.record.board().to_move = guest.my_mark
	b.send("alex", M.move(host.game_id, 1, 0))
	guest.record = XoriaRecord.new_game() # pretend the guest's board drifted
	pump()
	assert_eq(host.record.move_count(), 1, "the host didn't take the illegal move")
	assert_signal_emitted(guest, "record_reset")
	assert_eq(guest.record.moves(), host.record.moves(), "the friend's board is put right")


func test_moves_for_another_game_are_ignored() -> void:
	var pair := start_game()
	var host: XoriaNearbyMatch = pair[0]
	host.play(40)
	pump()
	b.send("alex", M.move("some-other-game", 1, 36))
	pump()
	assert_eq(host.record.move_count(), 1)


func test_resign_ends_both_sides() -> void:
	var pair := start_game()
	var host: XoriaNearbyMatch = pair[0]
	var guest: XoriaNearbyMatch = pair[1]
	guest.resign()
	pump()
	assert_eq(guest.state, XoriaNearbyMatch.State.ENDED)
	assert_eq(host.state, XoriaNearbyMatch.State.ENDED)
	assert_eq(host.winner, R.CROSS, "the host, playing cross, wins")


func test_a_saved_game_picks_up_where_it_stopped() -> void:
	var saved := XoriaRecord.new_game()
	for mv in [40, 36, 4]:
		saved.play(mv)
	var box := []
	b.message_received.connect(func(peer: String, msg: Dictionary) -> void:
		box.append(XoriaNearbyMatch.from_invite(b, peer, msg)))
	var host := XoriaNearbyMatch.invite(a, "sam", R.CROSS, {}, saved, "game-1")
	pump()
	var guest: XoriaNearbyMatch = box[0]
	assert_eq(guest.game_id, "game-1")
	assert_eq(guest.record.moves(), saved.moves())
	guest.accept()
	pump()
	assert_true(guest.is_my_turn(), "ring moves next")


func test_an_invite_with_a_broken_record_is_refused() -> void:
	var msg := M.invite("g1", {}, R.CROSS, {"format": "xoria-record", "version": 1,
		"toggles": {}, "moves": [40, 40], "swapped": false})
	assert_null(XoriaNearbyMatch.from_invite(b, "alex", msg))
