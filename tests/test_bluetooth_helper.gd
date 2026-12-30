extends GutTest
## Bluetooth on Windows and Linux (net/bluetooth_helper.gd): the game starts a
## small program and the program calls back. Helper stands in for the program
## (native/bluetooth); the real one is tested by tests/bluetooth/run.py.

const M = preload("res://net/messages.gd")
const PROGRAM := "user://test_bluetooth_program"


## The program's end of the line.
class Helper:
	var line := StreamPeerTCP.new()
	var token := ""
	var heard: Array = []
	var _said_hello := false
	var _buf := ""

	func call_game(env: String) -> void:
		token = env.get_slice(" ", 1)
		line.connect_to_host("127.0.0.1", int(env.get_slice(" ", 0)))

	func say(msg: Dictionary) -> void:
		line.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())

	func poll() -> void:
		line.poll()
		if line.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		if not _said_hello:
			_said_hello = true
			say({"op": "hello", "token": token})
		if line.get_available_bytes() > 0:
			_buf += line.get_utf8_string(line.get_available_bytes())
		while _buf.contains("\n"):
			var msg: Dictionary = JSON.parse_string(_buf.get_slice("\n", 0))
			_buf = _buf.substr(_buf.find("\n") + 1)
			heard.append(msg)
			if msg["op"] == "hello":
				say({"op": "ready", "features": ["ble"]})

	func ops() -> Array:
		return heard.map(func(m: Dictionary) -> String: return m["op"])


var bridge: XoriaBluetoothHelper
var ble: XoriaBleTransport
var helpers: Array[Helper] = []
var now := 0
## What the next started program does: "call", "wrong" (calls with another
## token), "silent" (never calls) or "missing" (doesn't start).
var next := "call"
var starts := 0


func before_each() -> void:
	FileAccess.open(PROGRAM, FileAccess.WRITE).store_string("a program")
	helpers = []
	now = 1000
	next = "call"
	starts = 0
	bridge = XoriaBluetoothHelper.new()
	bridge.program = PROGRAM
	bridge.clock = func() -> int: return now
	bridge.start_program = func(path: String) -> int:
		assert_eq(path, PROGRAM)
		starts += 1
		if next == "missing":
			return -1
		if next != "silent":
			var helper := Helper.new()
			helper.call_game(OS.get_environment(XoriaBluetoothHelper.HELPER_ENV))
			if next == "wrong":
				helper.token = "guessed"
			helpers.append(helper)
		return 4711
	ble = XoriaBleTransport.new(bridge)


func after_each() -> void:
	ble.close()
	bridge.close()
	for left in ["", ".starts", ".heard", ".ended"]:
		DirAccess.remove_absolute(PROGRAM + left)


func _run(pred: Callable, tries: int = 200) -> bool:
	for i in tries:
		ble.poll()
		for helper in helpers:
			helper.poll()
		if pred.call():
			return true
		OS.delay_msec(2)
	return false


func _hello(id: String, player: String) -> String:
	return Marshalls.raw_to_base64(JSON.stringify(M.hello(id, player)).to_utf8_buffer())


func test_the_program_starts_only_once_bluetooth_is_wanted() -> void:
	assert_true(bridge.available())
	_run(func() -> bool: return false, 5)
	ble.stop_advertising()
	ble.poll()
	assert_eq(starts, 0, "not before the nearby screen opens")
	ble.advertise("p-computer", {"name": "Desk"})
	assert_true(_run(func() -> bool: return bridge.is_ready() and helpers[0].ops().has("ble_start")))
	assert_eq(starts, 1)
	assert_true(bridge.has("ble"))
	assert_eq(OS.get_environment(XoriaBluetoothHelper.HELPER_ENV), "", "nobody else sees the token")


func test_a_phone_close_by_is_a_friend() -> void:
	watch_signals(ble)
	ble.advertise("p-computer", {"name": "Desk"})
	assert_true(_run(func() -> bool: return bridge.is_ready()))
	var program := helpers[0]
	program.say({"op": "ble_state", "state": "on"})
	program.say({"op": "ble_up", "link": "c1"})
	program.say({"op": "ble_data", "link": "c1", "data": _hello("p-phone", "Ada")})
	assert_true(_run(func() -> bool: return ble.peers().has("p-phone")))
	assert_eq(ble.state, "on")
	assert_true(_run(func() -> bool: return program.ops().has("ble_send")), "says hello back")
	assert_true(ble.send("p-phone", M.hello("p-computer", "Desk")))


func test_a_caller_without_the_token_is_hung_up_on() -> void:
	next = "wrong"
	ble.advertise("p-computer", {"name": "Desk"})
	assert_false(_run(func() -> bool: return bridge.is_ready(), 60))
	# The program itself can still call, on the same port.
	var program := Helper.new()
	program.call_game("%d %s" % [bridge._server.get_local_port(), bridge._key])
	helpers.append(program)
	assert_true(_run(func() -> bool: return bridge.is_ready()))
	assert_eq(starts, 1)


func test_friends_go_when_the_program_dies_and_come_back_with_it() -> void:
	watch_signals(ble)
	ble.advertise("p-computer", {"name": "Desk"})
	assert_true(_run(func() -> bool: return bridge.is_ready()))
	helpers[0].say({"op": "ble_up", "link": "c1"})
	helpers[0].say({"op": "ble_data", "link": "c1", "data": _hello("p-phone", "Ada")})
	assert_true(_run(func() -> bool: return ble.peers().has("p-phone")))
	helpers[0].line.disconnect_from_host()
	helpers.clear()
	assert_true(_run(func() -> bool: return ble.peers().is_empty()))
	assert_signal_emitted_with_parameters(ble, "peer_lost", ["p-phone"])
	now += XoriaNativeBridge.RETRY_MS
	assert_true(_run(func() -> bool:
		return not helpers.is_empty() and helpers[0].ops().has("ble_start")), "asked again")
	assert_eq(starts, 2)


func test_gives_up_on_a_program_that_never_calls() -> void:
	for how: String in ["silent", "missing"]:
		starts = 0
		next = how
		bridge._fails = 0
		ble.advertise("p-computer", {"name": "Desk"})
		for i in 60:
			ble.poll()
			now += 1000
		assert_eq(starts, XoriaBluetoothHelper.MAX_FAILS, how)
		assert_false(bridge.available(), how)


func test_no_program_no_bluetooth() -> void:
	bridge.program = "user://not_there"
	assert_false(bridge.available())
	ble.advertise("p-computer", {"name": "Desk"})
	ble.poll()
	assert_eq(starts, 0)
	assert_eq(XoriaBluetoothHelper.beside("/games/xoria/Xoria.x86_64").get_basename(),
		"/games/xoria/xoria-bluetooth")


## A program on a pipe, as on the Mac: a shell script that answers as the real
## one does and keeps what it hears.
const SCRIPT := """#!/bin/sh
echo started >> "$0.starts"
while IFS= read -r line; do
	printf '%s\\n' "$line" >> "$0.heard"
	case "$line" in
		*'"hello"'*) echo '{"op":"ready","features":["ble"]}' ;;
		*'"ble_start"'*) echo '{"op":"ble_state","state":"on"}'; echo '{"op":"ble_up","link":"c1"}'; echo '{"op":"ble_data","link":"c1","data":"HELLO"}' ;;
		*die*) exit 1 ;;
	esac
done
echo ended >> "$0.ended"
"""


func _on_a_pipe() -> String:
	var path := ProjectSettings.globalize_path(PROGRAM)
	for left in [".starts", ".heard", ".ended"]:
		DirAccess.remove_absolute(path + left)
	var f := FileAccess.open(PROGRAM, FileAccess.WRITE)
	f.store_string(SCRIPT.replace("HELLO", _hello("p-phone", "Ada")))
	f.close()
	FileAccess.set_unix_permissions(PROGRAM, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	bridge.program = path
	bridge.piped = true
	return path


func _lines(path: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(path).split("\n", false) if FileAccess.file_exists(path) else PackedStringArray()


func test_on_the_mac_they_talk_without_a_socket() -> void:
	var path := _on_a_pipe()
	ble.advertise("p-computer", {"name": "Desk"})
	assert_true(_run(func() -> bool: return ble.peers().has("p-phone"), 1000))
	assert_null(bridge._server, "nothing listens")
	assert_eq(starts, 0)
	# Longer than a pipe takes at once: every line arrives whole, in order.
	var long := "x".repeat(8000)
	for i in 40:
		bridge.send({"op": "ble_send", "link": "c1", "data": "%d %s" % [i, long]})
	var sent := func() -> Array:
		return Array(_lines(path + ".heard")).map(func(l: String) -> Variant: return JSON.parse_string(l)) \
			.filter(func(m: Variant) -> bool: return m is Dictionary and str(m.get("data", "")).ends_with(long)) \
			.map(func(m: Dictionary) -> int: return int(str(m["data"]).get_slice(" ", 0)))
	assert_true(_run(func() -> bool: return bridge._out.is_empty(), 2000))
	assert_true(_run(func() -> bool: return sent.call().size() == 40, 200))
	assert_eq(sent.call(), range(40))
	# The program ends when the game lets go of it.
	ble.close()
	bridge.close()
	assert_true(_run(func() -> bool: return FileAccess.file_exists(path + ".ended"), 1000))


func test_on_the_mac_a_program_that_dies_is_started_again() -> void:
	var path := _on_a_pipe()
	watch_signals(ble)
	ble.advertise("p-computer", {"name": "Desk"})
	assert_true(_run(func() -> bool: return ble.peers().has("p-phone"), 1000))
	bridge.send({"op": "die"})
	assert_true(_run(func() -> bool:
		now += 20
		return _lines(path + ".starts").size() == 2 and ble.peers().has("p-phone"), 1000))
	assert_signal_emitted_with_parameters(ble, "peer_lost", ["p-phone"])
	for i in 2:
		bridge.send({"op": "die"})
		_run(func() -> bool:
			now += 20
			return not bridge.is_ready(), 1000)
		_run(func() -> bool:
			now += 20
			return bridge.is_ready(), 300)
	assert_false(bridge.available(), "left alone after three times")
	ble.close()
	bridge.close()
