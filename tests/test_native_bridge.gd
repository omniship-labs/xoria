extends GutTest
## The line to the app's native code (net/native_bridge.gd). On iPhone and iPad
## it finds the native side through XORIA_NATIVE, says hello with the token,
## and swaps one JSON object per line; a TCPServer here stands in for that side
## (addons/xoria_native/ios/XoriaNative.swift). On Android it is an engine
## singleton, which AndroidSide stands in for (android/XoriaNative.kt).

const TOKEN := "0123456789abcdef"

var server: TCPServer
var peer: StreamPeerTCP
var bridge: XoriaNativeBridge
var now := 0
## What the bridge sent, one Dictionary per line.
var got: Array = []
var _buf := ""


func before_each() -> void:
	now = 1000
	got = []
	_buf = ""
	peer = null
	server = TCPServer.new()
	assert_eq(server.listen(0, "127.0.0.1"), OK)
	bridge = XoriaNativeBridge.new()
	bridge.clock = func() -> int: return now
	var port := server.get_local_port()
	bridge.read_env = func() -> String: return "%d %s" % [port, TOKEN]


func after_each() -> void:
	bridge.close()
	if peer:
		peer.disconnect_from_host()
	server.stop()


## Polls both sides until the server has a connection and pred holds.
func _run(pred: Callable, tries: int = 200) -> bool:
	for i in tries:
		bridge.poll()
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer:
			peer.poll()
			_read()
		if pred.call():
			return true
		OS.delay_msec(2)
	return false


func _read() -> void:
	var n := peer.get_available_bytes()
	if n <= 0:
		return
	_buf += peer.get_utf8_string(n)
	while _buf.contains("\n"):
		var at := _buf.find("\n")
		got.append(JSON.parse_string(_buf.substr(0, at)))
		_buf = _buf.substr(at + 1)


func _say(msg: Dictionary) -> void:
	peer.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())


func _ops() -> Array:
	return got.map(func(m: Dictionary) -> String: return m["op"])


func test_the_variable_holds_the_port_and_the_token() -> void:
	assert_eq(XoriaNativeBridge.parse_env("47900 %s" % TOKEN), {"port": 47900, "token": TOKEN})
	assert_eq(XoriaNativeBridge.parse_env(""), {})
	assert_eq(XoriaNativeBridge.parse_env("nope %s" % TOKEN), {})
	assert_eq(XoriaNativeBridge.parse_env("70000 %s" % TOKEN), {}, "no such port")
	assert_eq(XoriaNativeBridge.parse_env("47900 short"), {}, "too short a token")


func test_without_the_variable_nothing_connects() -> void:
	var b := XoriaNativeBridge.new()
	b.read_env = func() -> String: return ""
	assert_false(b.available())
	assert_false(b.send({"op": "share"}), "nothing to send to")
	b.poll()
	assert_false(b.is_ready())
	assert_false(b.has("share"))


func test_it_says_hello_with_the_token_then_hears_the_features() -> void:
	assert_true(bridge.available())
	watch_signals(bridge)
	assert_true(_run(func() -> bool: return got.size() >= 1), "the bridge connects and says hello")
	assert_eq(got[0], {"op": "hello", "token": TOKEN})
	_say({"op": "ready", "features": ["share", "links", "ble"]})
	assert_true(_run(func() -> bool: return bridge.is_ready()))
	assert_signal_emitted_with_parameters(bridge, "opened", [PackedStringArray(["share", "links", "ble"])])
	assert_true(bridge.has("share"))
	assert_false(bridge.has("nfc"))


func test_messages_sent_early_wait_for_ready() -> void:
	assert_true(bridge.send({"op": "share", "text": "hi", "url": "https://x/?join=A"}))
	assert_true(_run(func() -> bool: return got.size() >= 1))
	assert_eq(_ops(), ["hello"], "nothing before the hello")
	_say({"op": "ready", "features": ["share"]})
	assert_true(_run(func() -> bool: return got.size() >= 2))
	assert_eq(_ops(), ["hello", "share"])
	assert_eq(got[1]["url"], "https://x/?join=A")


func test_a_link_and_other_messages_come_through() -> void:
	watch_signals(bridge)
	assert_true(_run(func() -> bool: return got.size() >= 1))
	_say({"op": "ready", "features": ["links"]})
	_say({"op": "link", "url": "https://xoria.omniship.dev/?join=KQ7RMP"})
	_say({"op": "ble_up", "link": "L1"})
	assert_true(_run(func() -> bool: return get_signal_emit_count(bridge, "message") >= 1))
	assert_signal_emitted_with_parameters(bridge, "link_opened", ["https://xoria.omniship.dev/?join=KQ7RMP"])
	assert_signal_emitted_with_parameters(bridge, "message", ["ble_up", {"op": "ble_up", "link": "L1"}])


func test_a_message_split_across_reads_still_arrives_whole() -> void:
	watch_signals(bridge)
	assert_true(_run(func() -> bool: return got.size() >= 1))
	var line := (JSON.stringify({"op": "ready", "features": ["share"]}) + "\n").to_utf8_buffer()
	peer.put_data(line.slice(0, 7))
	_run(func() -> bool: return false, 5)
	assert_false(bridge.is_ready(), "half a line is not a message")
	peer.put_data(line.slice(7))
	assert_true(_run(func() -> bool: return bridge.is_ready()))


func test_it_connects_again_when_the_native_side_drops_it() -> void:
	assert_true(_run(func() -> bool: return got.size() >= 1))
	_say({"op": "ready", "features": ["share"]})
	assert_true(_run(func() -> bool: return bridge.is_ready()))
	peer.disconnect_from_host()
	peer = null
	got = []
	assert_true(_run(func() -> bool: return not bridge.is_ready()), "the dropped line is noticed")
	now += XoriaNativeBridge.RETRY_MS
	assert_true(_run(func() -> bool: return got.size() >= 1), "it comes back and says hello again")
	assert_eq(got[0]["op"], "hello")


## Stands in for the XoriaNative singleton of the Android app.
class AndroidSide:
	extends RefCounted
	var got: Array = []
	var waiting := PackedStringArray()

	func send(line: String) -> void:
		got.append(JSON.parse_string(line))

	func take() -> String:
		var text := "\n".join(waiting)
		waiting.clear()
		return text


func _android_bridge(side: AndroidSide) -> XoriaNativeBridge:
	var b := XoriaNativeBridge.new()
	b.read_env = func() -> String: return ""
	b.find_plugin = func() -> Object: return side
	return b


func test_android_speaks_through_the_engine_singleton() -> void:
	var side := AndroidSide.new()
	var b := _android_bridge(side)
	watch_signals(b)
	assert_true(b.available())
	assert_true(b.send({"op": "share", "text": "hi", "url": "u"}), "kept until it is ready")
	b.poll()
	assert_eq(side.got, [{"op": "hello"}])
	side.waiting.append('{"op":"ready","features":["share","links"]}')
	side.waiting.append('{"op":"link","url":"https://xoria.omniship.dev/?join=KQ7RMP"}')
	b.poll()
	assert_true(b.has("links"))
	assert_false(b.has("ble"))
	assert_eq(side.got.size(), 2)
	assert_eq(side.got[1], {"op": "share", "text": "hi", "url": "u"})
	assert_signal_emitted_with_parameters(b, "link_opened", ["https://xoria.omniship.dev/?join=KQ7RMP"])
	side.waiting.append('{"op":"shared","done":true}')
	b.poll()
	assert_signal_emitted_with_parameters(b, "message", ["shared", {"op": "shared", "done": true}])
	b.poll()
	assert_eq(side.got.size(), 2, "hello only once")


func test_no_native_side_on_other_builds() -> void:
	var b := XoriaNativeBridge.new()
	b.read_env = func() -> String: return ""
	assert_false(b.available())
	assert_false(b.send({"op": "share"}))
	b.poll()
	assert_false(b.is_ready())
