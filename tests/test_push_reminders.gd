extends GutTest
## Reminders by push notification (Technical design, Online play, Reminders):
## the push address goes to every code, Remind and its answers, turn pings
## when a friend leaves on their move, and the native side's permission.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")
const TOKEN := "ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12ab12"
const GAMES := "user://test_push_games.json"

var relay: XoriaFakeRelay
var now := 0


## The native side, as a test sees it: what the game sent, and messages the
## test makes up.
class FakeNative:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []
	var here := true

	func available() -> bool:
		return here

	func send(msg: Dictionary) -> bool:
		if not here:
			return false
		sent.append(msg)
		return true

	func ops() -> Array:
		return sent.map(func(m: Dictionary) -> String: return m["op"])


func before_each() -> void:
	relay = XoriaFakeRelay.new()
	now = 0
	if FileAccess.file_exists(GAMES):
		DirAccess.remove_absolute(GAMES)


func after_each() -> void:
	if FileAccess.file_exists(GAMES):
		DirAccess.remove_absolute(GAMES)


func make(id: String, n: String) -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new("")
	t.make_socket = relay.socket
	t.clock = func() -> int: return now
	t.advertise(id, {"name": n, "protocol": M.PROTOCOL})
	return t


func pump(ts: Array, rounds := 4) -> void:
	for i in rounds:
		for t: XoriaRelayTransport in ts:
			t.poll()


## Alex and Sam in one code, both connected.
func pair() -> Array:
	var a := make("aaaa0001", "Alex")
	var b := make("bbbb0002", "Sam")
	b.join_code(a.my_code())
	pump([a, b])
	return [a, b]


## Sam's link drops, and Sam's game stops polling (the app is closed).
func leave(b: XoriaRelayTransport, a: XoriaRelayTransport) -> void:
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	pump([a])


func test_the_push_address_goes_to_every_code_and_new_ones() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	var code := b.room_of("aaaa0001").code
	b.set_push(TOKEN, false)
	pump([a, b])
	assert_eq(relay.push[code]["bbbb0002"], TOKEN)
	# A code opened later gets it as it connects.
	var c := make("cccc0003", "Kim")
	b.join_code(c.my_code())
	pump([c, b])
	var code2 := b.room_of("cccc0003").code
	assert_eq(relay.push[code2]["bbbb0002"], TOKEN)
	# Notifications off: every code forgets it.
	b.set_push("", false)
	pump([b, c])
	assert_false(relay.push[code].has("bbbb0002"))
	assert_false(relay.push[code2].has("bbbb0002"))


func test_remind_reaches_an_away_friend_who_allowed_notifications() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	b.set_push(TOKEN, false)
	pump([a, b])
	leave(b, a)
	watch_signals(a)
	assert_true(a.remind("bbbb0002"))
	pump([a])
	assert_signal_emitted_with_parameters(a, "reminded", ["bbbb0002", "sent"])
	assert_eq(relay.pings.size(), 1)
	assert_eq(relay.pings[0]["to"], "bbbb0002")
	assert_eq(relay.pings[0]["kind"], "remind")


func test_remind_says_why_not() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	watch_signals(a)
	a.remind("bbbb0002")
	pump([a])
	assert_signal_emitted_with_parameters(a, "reminded", ["bbbb0002", "online"])
	leave(b, a)
	a.remind("bbbb0002")
	pump([a])
	assert_signal_emitted_with_parameters(a, "reminded", ["bbbb0002", "no_push"])
	assert_false(a.remind("nobody00"), "no code with that friend")
	assert_eq(relay.pings.size(), 0)


func test_a_relay_without_the_push_key_says_off() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	b.set_push(TOKEN, true)
	pump([a, b])
	leave(b, a)
	relay.push_off = true
	watch_signals(a)
	a.remind("bbbb0002")
	pump([a])
	assert_signal_emitted_with_parameters(a, "reminded", ["bbbb0002", "off"])


func test_remind_needs_an_open_link() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	a.close()
	assert_false(a.remind("bbbb0002"))
	assert_false(a.ping_turn("bbbb0002"))


func test_the_native_side_puts_a_pinged_board_into_the_widgets() -> void:
	var src := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaNative.swift")
	assert_string_contains(src, "xoria?[\"board\"]")
	assert_string_contains(src, "XoriaWidgetStore.apply(board)")


## A saved game with Sam where it's Sam's move (Alex played one).
func game_waiting_on_sam(games: XoriaNearbyGames) -> String:
	var rec := XoriaRecord.new_game()
	assert_true(rec.play(40))
	games.keep("g1", "bbbb0002", "Sam", R.CROSS, rec)
	return "g1"


func test_a_friend_who_leaves_on_their_move_gets_one_turn_ping() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	b.set_push(TOKEN, false)
	pump([a, b])
	var games := XoriaNearbyGames.load_from(GAMES)
	game_waiting_on_sam(games)
	var pings := XoriaTurnPings.new(a, games)
	pings.clock = func() -> int: return now
	leave(b, a)
	assert_true(pings.is_due("bbbb0002"))
	now += XoriaTurnPings.DELAY_MS - 1
	pings.poll()
	pump([a])
	assert_eq(relay.pings.size(), 0, "waits in case they come straight back")
	now += 1
	pings.poll()
	pump([a])
	assert_eq(relay.pings.size(), 1)
	assert_eq(relay.pings[0]["kind"], "turn")
	# The board goes along, for the widgets on Sam's phone.
	assert_eq(relay.pings[0]["game"], "g1")
	assert_eq(relay.pings[0]["state"]["cells"],
		XoriaWidgetFeed.cells_text(games.record("g1").board()))
	assert_eq(relay.pings[0]["state"]["turn"], "o")
	# Leaving again on the same move sends nothing more.
	pings._on_lost("bbbb0002")
	now += XoriaTurnPings.DELAY_MS
	pings.poll()
	assert_eq(relay.pings.size(), 1)


func test_no_turn_ping_on_this_sides_move_or_a_quick_return() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	var games := XoriaNearbyGames.load_from(GAMES)
	var rec := XoriaRecord.new_game()
	rec.play(40)
	games.keep("g1", "bbbb0002", "Sam", R.RING, rec) # Alex is ring: Alex's move
	var pings := XoriaTurnPings.new(a, games)
	pings.clock = func() -> int: return now
	leave(b, a)
	assert_false(pings.is_due("bbbb0002"))
	# Sam's move now, and Sam comes back before the ping is due.
	games.remove("g1")
	game_waiting_on_sam(games)
	pings._on_lost("bbbb0002")
	assert_true(pings.is_due("bbbb0002"))
	pump([b]) # Sam's side notices the drop and tries again shortly
	now += 5000
	pump([a, b])
	assert_false(pings.is_due("bbbb0002"), "found again")
	now += XoriaTurnPings.DELAY_MS
	pings.poll()
	assert_eq(relay.pings.size(), 0)


func test_permission_and_the_push_address_from_the_native_side() -> void:
	var native := FakeNative.new()
	var a := make("aaaa0001", "Alex")
	var push := XoriaPushNotes.new(native, a)
	watch_signals(push)
	push.check()
	assert_eq(native.ops(), ["push_check"])
	push.ask()
	push.ask()
	assert_eq(native.ops(), ["push_check", "push_ask"], "asked once a run")
	native.message.emit("push_state", {"state": "allowed"})
	assert_signal_emitted_with_parameters(push, "state_changed", ["allowed"])
	native.message.emit("push_token", {"token": TOKEN.to_upper(), "sandbox": true})
	assert_eq(a.push_token, TOKEN)
	assert_true(a.push_sandbox)
	# Turned off later in Settings: the relay forgets the address.
	native.message.emit("push_state", {"state": "denied"})
	assert_eq(a.push_token, "")
	assert_eq(push.state, "denied")


func test_junk_from_the_native_side_is_ignored() -> void:
	var native := FakeNative.new()
	var a := make("aaaa0001", "Alex")
	var push := XoriaPushNotes.new(native, a)
	native.message.emit("push_token", {"token": "not hex"})
	native.message.emit("push_token", {"token": "abcd"})
	native.message.emit("push_state", {"state": "maybe"})
	assert_eq(a.push_token, "")
	assert_eq(push.state, "unknown")


func test_no_native_side_no_questions() -> void:
	var native := FakeNative.new()
	native.here = false
	var push := XoriaPushNotes.new(native, make("aaaa0001", "Alex"))
	push.check()
	push.ask()
	assert_false(push.available())
	assert_eq(native.sent.size(), 0)


func test_a_player_who_already_said_no_is_not_asked() -> void:
	var native := FakeNative.new()
	var push := XoriaPushNotes.new(native, make("aaaa0001", "Alex"))
	native.message.emit("push_state", {"state": "denied"})
	push.ask()
	assert_eq(native.sent.size(), 0)


func test_a_live_activity_address_and_moves_reach_the_relay() -> void:
	var ab := pair()
	var a: XoriaRelayTransport = ab[0]
	var b: XoriaRelayTransport = ab[1]
	var code := b.room_of("aaaa0001").code
	assert_true(b.set_live("aaaa0001", TOKEN, true))
	pump([a, b])
	assert_eq(relay.live[code]["bbbb0002"], TOKEN)
	leave(b, a)
	var state := {"cells": ".".repeat(81), "lands": ".........", "last": -1, "sent": -1,
		"turn": "o", "winner": ""}
	assert_true(a.send_state("bbbb0002", state))
	pump([a])
	assert_eq(relay.live_updates.size(), 1, "the activity updates while the friend is away")
	assert_eq(relay.live_updates[0]["to"], "bbbb0002")
	state["winner"] = "x"
	a.send_state("bbbb0002", state)
	pump([a])
	assert_eq(relay.live_updates.size(), 2)
	assert_false(relay.live[code].has("bbbb0002"), "the game's end ends the activity")
	assert_false(a.send_state("nobody", state), "no link to that friend")
