extends GutTest
## Finding iPhones on the same Wi-Fi without a broadcast (net/lan_finder.gd):
## the Bonjour question, its answers, and how XoriaEnetTransport uses them.
## A UDP socket here stands in for iOS, which answers for the iPhone app.

const M = preload("res://net/messages.gd")

var ios: PacketPeerUDP
var finder: XoriaLanFinder


func before_each() -> void:
	ios = PacketPeerUDP.new()
	assert_eq(ios.bind(0, "127.0.0.1"), OK)
	finder = _finder()


func after_each() -> void:
	finder.stop()
	ios.close()


func _finder() -> XoriaLanFinder:
	var f := XoriaLanFinder.new()
	f.target = ["127.0.0.1", ios.get_local_port()]
	f.addresses = func() -> PackedStringArray: return PackedStringArray(["127.0.0.1"])
	return f


func _name(text: String) -> PackedByteArray:
	var out := PackedByteArray()
	for label in text.split("."):
		out.append(label.length())
		out.append_array(label.to_ascii_buffer())
	out.append(0)
	return out


## An answer as iOS sends it to a one-shot question: the question again, then
## "_xoria._udp.local is Xoria abc", the name shortened to a pointer.
func _answer(service: String = XoriaLanFinder.SERVICE, ttl: int = 10) -> PackedByteArray:
	var out := PackedByteArray([0, 0, 0x84, 0, 0, 1, 0, 1, 0, 0, 0, 0])
	out.append_array(_name(service))
	out.append_array([0, 12, 0, 1])
	out.append_array([0xC0, 12, 0, 12, 0, 1, 0, 0, 0, ttl])
	var target := PackedByteArray([9])
	target.append_array("Xoria abc".to_ascii_buffer())
	target.append_array([0xC0, 12])
	out.append_array([0, target.size()])
	out.append_array(target)
	return out


func _heard() -> PackedByteArray:
	for i in 50:
		if ios.get_available_packet_count() > 0:
			return ios.get_packet()
		OS.delay_msec(2)
	return PackedByteArray()


func _found(now: int) -> PackedStringArray:
	for i in 20:
		var got := finder.poll(now)
		if not got.is_empty():
			return got
		OS.delay_msec(2)
	return PackedStringArray()


func test_the_question_is_a_plain_dns_one() -> void:
	var q := XoriaLanFinder.question()
	var wanted := PackedByteArray([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	wanted.append_array(_name("_xoria._udp.local"))
	wanted.append_array([0, 12, 0, 1])
	assert_eq(q, wanted)
	assert_false(XoriaLanFinder.answers(q), "another device's question is no answer")


func test_an_answer_gives_the_iphones_address() -> void:
	finder.start("Xoria me")
	assert_eq(finder.poll(1000), PackedStringArray())
	assert_eq(_heard(), XoriaLanFinder.question())
	ios.set_dest_address("127.0.0.1", ios.get_packet_port())
	ios.put_packet(_answer())
	assert_eq(_found(1100), PackedStringArray(["127.0.0.1"]))
	assert_eq(finder.poll(1100 + XoriaLanFinder.KEEP_MS + 1), PackedStringArray(), "gone when it stops answering")


func test_it_asks_often_at_first_then_now_and_then() -> void:
	finder.start("Xoria me")
	var asked := []
	for now in range(0, 20000, 500):
		finder.poll(now)
		if not _quick().is_empty():
			asked.append(now)
	assert_eq(asked, [0, 1000, 3000, 8000, 13000, 18000])


func _quick() -> PackedByteArray:
	OS.delay_msec(1)
	return ios.get_packet() if ios.get_available_packet_count() > 0 else PackedByteArray()


func test_only_a_live_xoria_service_counts() -> void:
	assert_true(XoriaLanFinder.answers(_answer()))
	assert_true(XoriaLanFinder.answers(_answer("_XORIA._udp.local")), "names have no case")
	assert_false(XoriaLanFinder.answers(_answer("_airplay._tcp.local")))
	assert_false(XoriaLanFinder.answers(_answer(XoriaLanFinder.SERVICE, 0)), "it said goodbye")


func test_broken_answers_are_ignored() -> void:
	var good := _answer()
	for size in good.size():
		assert_false(XoriaLanFinder.answers(good.slice(0, size)) and size < 40, "cut at %d" % size)
	var loop := PackedByteArray([0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0xC0, 12])
	assert_false(XoriaLanFinder.answers(loop), "a name that points at itself")
	assert_false(XoriaLanFinder.answers(PackedByteArray()))


func test_an_iphone_that_hears_no_broadcast_still_shows_up_and_sees_us() -> void:
	# Neither side's broadcast reaches the other; only the finder's answer does.
	var android := XoriaEnetTransport.new()
	var iphone := XoriaEnetTransport.new()
	var now := [1000]
	for t: XoriaEnetTransport in [android, iphone]:
		t.discovery_port = 0
		t.game_port = 0
		t.beacon_targets = []
		t.clock = func() -> int: return now[0]
	iphone.finder = null
	iphone.advertise("aaaa0001", {"name": "Alex"})
	android.finder = FakeFinder.new()
	android.advertise("bbbb0002", {"name": "Sam"})
	assert_eq((android.finder as FakeFinder).name, "Xoria " + XoriaBleTransport.token_for("bbbb0002"),
		"a short name, never the device's or the player's")
	android._beacon_straight_to("127.0.0.1", iphone.listening_port(), now[0])
	for i in 100:
		android.poll()
		iphone.poll()
		if android.peers().size() == 1 and iphone.peers().size() == 1:
			break
		now[0] += 100
		OS.delay_msec(5)
	assert_eq(android.peers(), PackedStringArray(["aaaa0001"]))
	assert_eq(iphone.peers(), PackedStringArray(["bbbb0002"]))
	# They keep each other in view for as long as both have the screen open.
	for i in 60:
		now[0] += 500
		android.poll()
		iphone.poll()
		OS.delay_msec(2)
	assert_eq(iphone.peers().size(), 1, "30 seconds on")
	assert_eq(android.peers().size(), 1)
	android.stop_advertising()
	assert_true((android.finder as FakeFinder).stopped)
	android.close()
	iphone.close()


func test_devices_the_finder_finds_get_a_beacon() -> void:
	var t := XoriaEnetTransport.new()
	t.discovery_port = 0
	t.game_port = 0
	t.beacon_targets = []
	var fake := FakeFinder.new()
	fake.ips = PackedStringArray(["127.0.0.1"])
	t.finder = fake
	t.advertise("bbbb0002", {"name": "Sam"})
	t.poll()
	assert_eq(t._direct.keys(), ["127.0.0.1 %d" % XoriaEnetTransport.DISCOVERY_PORT])
	t.close()


func test_on_iphone_ios_does_the_looking() -> void:
	var side := NativeSide.new()
	var f := XoriaNativeLanFinder.new(side)
	f.start("Xoria abc")
	assert_eq(side.sent[-1], {"op": "lan_start", "name": "Xoria abc", "port": XoriaEnetTransport.DISCOVERY_PORT})
	side.message.emit("lan_found", {"op": "lan_found", "ip": "192.168.1.7"})
	side.message.emit("lan_found", {"op": "lan_found", "ip": "nonsense"})
	assert_eq(f.poll(0), PackedStringArray(["192.168.1.7"]))
	side.opened.emit(PackedStringArray(["lan"]))
	assert_eq(side.sent.size(), 2, "asked again once the native side is up")
	side.message.emit("lan_found", {"op": "lan_found", "ip": "192.168.1.7"})
	side.message.emit("lan_lost", {"op": "lan_lost", "ip": "192.168.1.7"})
	assert_eq(f.poll(0), PackedStringArray())
	f.stop()
	assert_eq(side.sent[-1], {"op": "lan_stop"})


func test_the_iphone_app_names_the_same_service() -> void:
	var swift := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaNative.swift")
	var kind := XoriaLanFinder.SERVICE.trim_suffix(".local")
	assert_string_contains(swift, "static let type = \"%s.\"" % kind)
	assert_string_contains(FileAccess.get_file_as_string("res://export_presets.cfg"),
		"<key>NSBonjourServices</key><array><string>%s</string></array>" % kind)
	for op in ["lan_start", "lan_stop", "lan_found", "lan_lost"]:
		assert_string_contains(swift, "\"%s\"" % op)


class FakeFinder:
	extends XoriaLanFinder
	var ips := PackedStringArray()
	var name := ""
	var stopped := false

	func start(p_name: String) -> void:
		name = p_name

	func stop() -> void:
		stopped = true

	func poll(_now: int) -> PackedStringArray:
		return ips


class NativeSide:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []

	func send(msg: Dictionary) -> bool:
		sent.append(msg)
		return true
