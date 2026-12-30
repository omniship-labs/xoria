class_name XoriaNativeBridge
extends RefCounted
## The game's line to the app's own native code (addons/xoria_native): the
## share sheet, invite links that open the app, and Bluetooth for nearby play.
## Both sides send one JSON object per line; the
## messages are listed at the top of ios/XoriaNative.swift and
## android/XoriaNative.kt.
##
## On iPhone and iPad Godot has no way to call that code, so the native side
## listens on a TCP socket on the phone itself (127.0.0.1) and puts the port
## and a one-time token in the XORIA_NATIVE environment variable. This side
## connects and says hello with the token.
##
## On Android the native side is an engine singleton, XoriaNative: send() hands
## it a line, and take() returns the lines it has for the game.
##
## Everywhere else (desktop, the web, tests) there is neither, and nothing
## connects: available() is false and every feature is off.
##
## Call poll() every frame; the signals fire from inside it.

## The native side is there and said which features it has.
signal opened(features: PackedStringArray)
## An invite link opened the app (or arrived while it was open).
signal link_opened(url: String)
## Any other message from the native side (the share sheet closing,
## Bluetooth): op is its "op".
signal message(op: String, msg: Dictionary)

const ENV := "XORIA_NATIVE"
const HOST := "127.0.0.1"
## The native side's name on Android.
const SINGLETON := "XoriaNative"
## How long to wait before trying to connect again.
const RETRY_MS := 1000
## Messages waiting for the connection; older ones are dropped past this.
const MAX_QUEUE := 64
## A line longer than this closes the connection.
const MAX_LINE := 1 << 20

## Reads the environment variable. Tests swap in their own.
var read_env: Callable = func() -> String: return OS.get_environment(ENV)
## Finds the native side on Android, or null. Tests swap in their own.
var find_plugin: Callable = func() -> Object:
	return Engine.get_singleton(SINGLETON) if Engine.has_singleton(SINGLETON) else null
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec

## What the native side offers once ready: "share", "links", "ble".
var features := PackedStringArray()

var _plugin: Object
var _looked_for_plugin := false
var _tcp: StreamPeerTCP
var _token := ""
var _greeted := false
var _ready := false
var _next_try := 0
var _line := PackedByteArray()
var _queue: Array[Dictionary] = []


## True when this build has the native side (a phone or tablet app).
func available() -> bool:
	return _android() != null or not parse_env(read_env.call()).is_empty()


func _android() -> Object:
	if not _looked_for_plugin:
		_looked_for_plugin = true
		_plugin = find_plugin.call()
	return _plugin


## True once the native side said it has feature.
func has(feature: String) -> bool:
	return _ready and features.has(feature)


func is_ready() -> bool:
	return _ready


## {"port", "token"} from the variable's text ("<port> <token>"), or {}.
static func parse_env(text: String) -> Dictionary:
	var parts := text.strip_edges().split(" ", false)
	if parts.size() != 2 or not parts[0].is_valid_int():
		return {}
	var port := int(parts[0])
	if port <= 0 or port > 65535 or parts[1].length() < 8:
		return {}
	return {"port": port, "token": parts[1]}


## Sends msg to the native side, now or once connected. False when there is
## no native side.
func send(msg: Dictionary) -> bool:
	if not available():
		return false
	if _ready:
		return _write(msg)
	_queue.append(msg)
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()
	return true


func poll() -> void:
	if _android() != null:
		_poll_android()
		return
	if _tcp == null:
		var now: int = clock.call()
		if now < _next_try:
			return
		_next_try = now + RETRY_MS
		_connect()
		if _tcp == null:
			return
	_tcp.poll()
	match _tcp.get_status():
		StreamPeerTCP.STATUS_CONNECTING:
			return
		StreamPeerTCP.STATUS_CONNECTED:
			if not _greeted:
				_greeted = true
				_write({"op": "hello", "token": _token})
			_read()
		_:
			_drop()


func _poll_android() -> void:
	if not _greeted:
		_greeted = true
		_write({"op": "hello"})
	var said := str(_plugin.call("take"))
	if said.is_empty():
		return
	for line in said.split("\n", false):
		_on_line(line)


func close() -> void:
	_drop()
	_queue.clear()


func _connect() -> void:
	var env := parse_env(read_env.call())
	if env.is_empty():
		return
	_token = env["token"]
	_tcp = StreamPeerTCP.new()
	if _tcp.connect_to_host(HOST, int(env["port"])) != OK:
		_tcp = null


func _drop() -> void:
	if _tcp:
		_tcp.disconnect_from_host()
	_tcp = null
	_greeted = false
	_ready = false
	features = PackedStringArray()
	_line.clear()


func _write(msg: Dictionary) -> bool:
	if _android() != null:
		_plugin.call("send", JSON.stringify(msg))
		return true
	if _tcp == null or _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var bytes := (JSON.stringify(msg) + "\n").to_utf8_buffer()
	return _tcp.put_data(bytes) == OK


func _read() -> void:
	while _tcp != null and _tcp.get_available_bytes() > 0:
		var got := _tcp.get_partial_data(_tcp.get_available_bytes())
		if got[0] != OK:
			_drop()
			return
		_take(got[1])


## Puts bytes from the native side together into lines.
func _take(bytes: PackedByteArray) -> void:
	for b in bytes:
		if b == 10:
			var text := _line.get_string_from_utf8()
			_line.clear()
			_on_line(text)
			if _hung_up():
				return
		else:
			_line.append(b)
			if _line.size() > MAX_LINE:
				_drop()
				return


## True once the line to the native side is gone.
func _hung_up() -> bool:
	return _tcp == null


func _on_line(text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = json.data
	var op := str(msg.get("op", ""))
	match op:
		"ready":
			features = PackedStringArray()
			var list: Variant = msg.get("features", [])
			if list is Array:
				for f in list:
					features.append(str(f))
			_ready = true
			var waiting := _queue.duplicate()
			_queue.clear()
			for m in waiting:
				_write(m)
			opened.emit(features)
		"link":
			var url := str(msg.get("url", ""))
			if not url.is_empty():
				link_opened.emit(url)
		"":
			pass
		_:
			message.emit(op, msg)
