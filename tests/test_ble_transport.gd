extends GutTest
## Bluetooth for nearby play (issue #67, net/ble_transport.gd). The radio is
## native code, so a fake bridge stands in for it here: two phones' bridges
## are wired so that what one sends on a link arrives on the other's link,
## the way XoriaBle in addons/xoria_native/ios/XoriaNative.swift passes whole
## messages on.

const M = preload("res://net/messages.gd")
const GAMES := "user://test_ble_games.json"


## A bridge with no socket: it keeps what the transport sends, and hands the
## transport what a test (or the other phone) says.
class FakeBridge:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []
	## The other phone, and the link id each side knows the other by.
	var other: FakeBridge
	var my_link := ""
	var their_link := ""

	func available() -> bool:
		return true

	func send(msg: Dictionary) -> bool:
		sent.append(msg)
		if msg["op"] == "ble_send" and other and msg["link"] == their_link:
			other.say({"op": "ble_data", "link": my_link, "data": msg["data"]})
		return true

	func poll() -> void:
		pass

	func say(msg: Dictionary) -> void:
		message.emit(str(msg["op"]), msg)

	func ops() -> Array:
		return sent.map(func(m: Dictionary) -> String: return m["op"])


var a_bridge: FakeBridge
var b_bridge: FakeBridge
var a: XoriaBleTransport
var b: XoriaBleTransport


func before_each() -> void:
	a_bridge = FakeBridge.new()
	b_bridge = FakeBridge.new()
	# Each side knows the other by its own link id, as CoreBluetooth gives a
	# different identifier on each phone.
	a_bridge.other = b_bridge
	a_bridge.their_link = "LINK-TO-B"
	a_bridge.my_link = "LINK-TO-A"
	b_bridge.other = a_bridge
	b_bridge.their_link = "LINK-TO-A"
	b_bridge.my_link = "LINK-TO-B"
	a = XoriaBleTransport.new(a_bridge)
	b = XoriaBleTransport.new(b_bridge)
	a.advertise("aaaa0001", {"name": "Alex"})
	b.advertise("bbbb0002", {"name": "Sam"})


func after_each() -> void:
	if FileAccess.file_exists(GAMES):
		DirAccess.remove_absolute(GAMES)


func _link_up() -> void:
	a_bridge.say({"op": "ble_up", "link": "LINK-TO-B"})
	b_bridge.say({"op": "ble_up", "link": "LINK-TO-A"})
	for i in 3:
		a.poll()
		b.poll()


func test_advertising_starts_the_radio_with_a_short_token() -> void:
	assert_eq(a_bridge.sent[0], {"op": "ble_start", "token": XoriaBleTransport.token_for("aaaa0001")})
	assert_eq(XoriaBleTransport.token_for("aaaa0001").length(), 12)
	assert_ne(XoriaBleTransport.token_for("aaaa0001"), XoriaBleTransport.token_for("bbbb0002"))
	a.stop_advertising()
	assert_eq(a_bridge.ops().back(), "ble_stop")


func test_a_native_side_that_comes_back_is_asked_again() -> void:
	a_bridge.sent.clear()
	a_bridge.opened.emit(PackedStringArray(["ble"]))
	assert_eq(a_bridge.ops(), ["ble_start"])
	a.stop_advertising()
	a_bridge.sent.clear()
	a_bridge.opened.emit(PackedStringArray(["ble"]))
	assert_eq(a_bridge.sent.size(), 0, "not while it isn't advertising")


func test_a_link_says_hello_and_the_friend_shows_up() -> void:
	watch_signals(a)
	watch_signals(b)
	_link_up()
	assert_signal_emitted_with_parameters(a, "peer_found", ["bbbb0002", {"name": "Sam", "protocol": M.PROTOCOL}])
	assert_signal_emitted_with_parameters(b, "peer_found", ["aaaa0001", {"name": "Alex", "protocol": M.PROTOCOL}])
	assert_eq(a.peers(), PackedStringArray(["bbbb0002"]))


func test_messages_reach_the_friend() -> void:
	_link_up()
	watch_signals(b)
	assert_true(a.send("bbbb0002", M.accept("g1")))
	b.poll()
	assert_signal_emitted_with_parameters(b, "message_received", ["aaaa0001", M.accept("g1")])
	assert_false(a.send("cccc0003", M.accept("g1")), "nobody by that id")


func test_nothing_passes_before_a_hello() -> void:
	watch_signals(b)
	b_bridge.say({"op": "ble_up", "link": "L9"})
	var data := Marshalls.raw_to_base64(JSON.stringify(M.accept("g1")).to_utf8_buffer())
	b_bridge.say({"op": "ble_data", "link": "L9", "data": data})
	b.poll()
	assert_signal_not_emitted(b, "message_received")


func test_bad_data_is_ignored() -> void:
	watch_signals(b)
	b_bridge.say({"op": "ble_up", "link": "L9"})
	b_bridge.say({"op": "ble_data", "link": "L9", "data": Marshalls.utf8_to_base64("not json")})
	b_bridge.say({"op": "ble_data", "link": "L9", "data": Marshalls.utf8_to_base64("{\"t\":\"move\"}")})
	b_bridge.say({"op": "ble_data", "link": "nope", "data": 7})
	b.poll()
	assert_signal_not_emitted(b, "peer_found")
	assert_signal_not_emitted(b, "message_received")


func test_a_hello_from_itself_is_ignored() -> void:
	watch_signals(a)
	a_bridge.say({"op": "ble_up", "link": "ECHO"})
	var hello := Marshalls.raw_to_base64(JSON.stringify(M.hello("aaaa0001", "Alex")).to_utf8_buffer())
	a_bridge.say({"op": "ble_data", "link": "ECHO", "data": hello})
	a.poll()
	assert_signal_not_emitted(a, "peer_found")


func test_the_friend_is_lost_when_the_link_closes() -> void:
	_link_up()
	watch_signals(a)
	a_bridge.say({"op": "ble_down", "link": "LINK-TO-B"})
	a.poll()
	assert_signal_emitted_with_parameters(a, "peer_lost", ["bbbb0002"])
	assert_eq(a.peers().size(), 0)
	assert_false(a.send("bbbb0002", M.accept("g1")))


func test_a_second_link_to_the_same_friend_carries_on() -> void:
	_link_up()
	# Sam's phone came back on a new link before the old one was noticed gone.
	a_bridge.say({"op": "ble_up", "link": "LINK-2"})
	var hello := Marshalls.raw_to_base64(JSON.stringify(M.hello("bbbb0002", "Sam")).to_utf8_buffer())
	a_bridge.say({"op": "ble_data", "link": "LINK-2", "data": hello})
	a.poll()
	watch_signals(a)
	a_bridge.say({"op": "ble_down", "link": "LINK-TO-B"})
	a.poll()
	assert_signal_not_emitted(a, "peer_lost")
	assert_eq(a.peers(), PackedStringArray(["bbbb0002"]))
	a_bridge.sent.clear()
	a.send("bbbb0002", M.accept("g1"))
	assert_eq(a_bridge.sent[0]["link"], "LINK-2")


func test_the_state_of_bluetooth_is_kept() -> void:
	a_bridge.say({"op": "ble_state", "state": "unauthorized"})
	a.poll()
	assert_eq(a.state, "unauthorized")


func test_close_drops_every_link() -> void:
	_link_up()
	a.close()
	assert_eq(a_bridge.ops().back(), "ble_close")
	assert_eq(a.peers().size(), 0)
	assert_false(a.advertising)


func test_the_lobby_finds_a_friend_over_bluetooth() -> void:
	# The lobby only sees a transport: a friend over Bluetooth is a friend
	# close by like any other.
	var lobby := XoriaNearbyLobby.new(a, XoriaNearbyGames.load_from(GAMES), "aaaa0001", "Alex")
	lobby.open()
	_link_up()
	lobby.poll()
	assert_true(lobby.friends.has("bbbb0002"), "Sam shows up in the list")
