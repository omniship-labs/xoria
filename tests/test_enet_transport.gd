extends GutTest
## The same Wi-Fi link (issue #63): two apps find each other by beacon and
## talk over ENet. Both run here on this machine, beacons sent to each other's
## port on 127.0.0.1 instead of the broadcast address.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")
const PATHS := ["user://test_enet_a.json", "user://test_enet_b.json"]

var a: XoriaEnetTransport
var b: XoriaEnetTransport
## A clock both share, so tests can skip ahead.
var now := 0


func _clock() -> int:
	return now


func before_each() -> void:
	now = 1000
	a = _make()
	b = _make()
	a.advertise("aaaa0001", {"name": "Alex"})
	b.advertise("bbbb0002", {"name": "Sam"})
	a.beacon_targets = [["127.0.0.1", b.listening_port()]]
	b.beacon_targets = [["127.0.0.1", a.listening_port()]]


func after_each() -> void:
	a.close()
	b.close()
	for p in PATHS:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _make() -> XoriaEnetTransport:
	var t := XoriaEnetTransport.new()
	t.discovery_port = 0
	t.clock = _clock
	return t


## Polls both sides until done() is true or about two seconds pass.
func pump_until(done: Callable, step_ms: int = 100) -> bool:
	for i in 200:
		a.poll()
		b.poll()
		if done.call():
			return true
		now += step_ms
		OS.delay_msec(10)
	return false


func test_apps_find_each_other_by_name() -> void:
	var found := {}
	a.peer_found.connect(func(id: String, info: Dictionary) -> void: found[id] = info["name"])
	assert_true(pump_until(func() -> bool: return found.has("bbbb0002")))
	assert_eq(found["bbbb0002"], "Sam")
	assert_eq(a.peers(), PackedStringArray(["bbbb0002"]))


func test_messages_go_both_ways() -> void:
	var got_a := []
	var got_b := []
	a.message_received.connect(func(id: String, m: Dictionary) -> void: got_a.append([id, m]))
	b.message_received.connect(func(id: String, m: Dictionary) -> void: got_b.append([id, m]))
	assert_true(pump_until(func() -> bool: return a.peers().size() == 1 and b.peers().size() == 1))
	assert_true(a.send("bbbb0002", M.ping("g1")))
	assert_true(pump_until(func() -> bool: return got_b.size() == 1))
	assert_eq(got_b[0][0], "aaaa0001", "the link says who sent it")
	assert_eq(got_b[0][1]["t"], M.PING)
	assert_true(b.send("aaaa0001", M.decline("g1")))
	assert_true(pump_until(func() -> bool: return got_a.size() == 1))
	assert_eq(got_a[0][1]["t"], M.DECLINE)


func test_sending_to_nobody_fails() -> void:
	assert_false(a.send("cccc0003", M.ping()))


func test_strange_beacons_are_ignored() -> void:
	var found := []
	a.peer_found.connect(func(id: String, _i: Dictionary) -> void: found.append(id))
	var udp := PacketPeerUDP.new()
	udp.set_dest_address("127.0.0.1", a.listening_port())
	udp.put_packet("not json".to_utf8_buffer())
	udp.put_packet(JSON.stringify({"t": "hello", "id": "eeee", "name": "Eve"}).to_utf8_buffer())
	var fake := M.hello("eeee0005", "Eve")
	fake["x"] = "other-game"
	fake["port"] = 1234
	udp.put_packet(JSON.stringify(fake).to_utf8_buffer())
	b.stop_advertising()
	for i in 20:
		a.poll()
		OS.delay_msec(5)
	assert_eq(found, [], "nothing but real Xoria beacons")
	udp.close()


func test_a_friend_is_lost_when_their_beacon_stops() -> void:
	var lost := []
	a.peer_lost.connect(func(id: String) -> void: lost.append(id))
	assert_true(pump_until(func() -> bool: return a.peers().size() == 1))
	b.stop_advertising()
	now += XoriaEnetTransport.LOST_MS + 100
	for i in 5:
		a.poll()
		b.poll()
	assert_eq(lost, ["bbbb0002"])
	assert_eq(a.peers().size(), 0)


func test_a_whole_game_starts_over_the_link() -> void:
	var alex := XoriaNearbyLobby.new(a, XoriaNearbyGames.load_from(PATHS[0]), "aaaa0001", "Alex")
	var sam := XoriaNearbyLobby.new(b, XoriaNearbyGames.load_from(PATHS[1]), "bbbb0002", "Sam")
	assert_true(pump_until(func() -> bool: return alex.is_near("bbbb0002") and sam.is_near("aaaa0001")))
	assert_true(alex.play_with("bbbb0002"))
	assert_true(pump_until(func() -> bool: return sam.pending.size() == 1))
	assert_true(sam.accept(sam.pending.keys()[0]))
	assert_true(pump_until(func() -> bool: return alex.current != null))
	for i in 4:
		var side: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
		assert_true(side.current.play(side.current.board().legal_moves()[0]))
		var n := i + 1
		assert_true(pump_until(func() -> bool:
			return alex.current.record.move_count() == n and sam.current.record.move_count() == n))
	assert_eq(alex.current.record.moves(), sam.current.record.moves())
