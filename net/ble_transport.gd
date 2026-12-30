class_name XoriaBleTransport
extends XoriaTransport
## Bluetooth for nearby play (issue #67): two phones find each other with no
## Wi-Fi and no internet. The radio work is native code (the XoriaBle class in
## addons/xoria_native, ios/XoriaBle.swift and android/XoriaBle.kt) reached through
## XoriaNativeBridge; this side only sees links open and close and whole
## messages arrive, and speaks the same messages as every other transport.
##
## While advertising, each phone advertises and scans at once, named by a
## short token made from its player id. Of two phones, the one with the
## smaller token connects, so a pair has one link. Once a link opens, each side
## says hello on it (player id and name); a friend shows up when their hello
## arrives and is lost when the last link to them closes.
##
## On iPhone, iPad and Android 12 or later (android/XoriaBle.kt), in any
## pairing, and on computers (XoriaBluetoothHelper). A Mac plays with any of
## them. Windows and Linux only connect, so they play with phones, tablets and
## Macs but don't find each other this way. A browser can't be found over
## Bluetooth (it could only look for others).

const M = preload("res://net/messages.gd")
const MAX_PACKET := 16384

var native: XoriaNativeBridge
var player_id := ""
var info := {}
var advertising := false
## Where Bluetooth stands, as the native side said: "on", "off",
## "unauthorized", "unsupported", or "" before it has said.
var state := ""

## Links open now: link id -> player id ("" until their hello arrives).
var _links := {}
## Friends: player id -> {"name", "protocol", "link"}.
var _friends := {}
## What the native side said since the last poll(), handled in order there.
var _events: Array[Dictionary] = []


func _init(p_native: XoriaNativeBridge) -> void:
	native = p_native
	native.message.connect(func(op: String, msg: Dictionary) -> void:
		if op.begins_with("ble_"):
			_events.append(msg))
	# The native side came back (or came up after we asked): ask again.
	native.opened.connect(func(_f: PackedStringArray) -> void:
		if advertising:
			_start())


## The short name this phone advertises, from its player id.
static func token_for(id: String) -> String:
	return id.sha256_text().substr(0, 12)


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	player_id = p_player_id
	info = p_info.duplicate()
	advertising = true
	_start()


func stop_advertising() -> void:
	advertising = false
	native.send({"op": "ble_stop"})


func _start() -> void:
	native.send({"op": "ble_start", "token": token_for(player_id)})


func peers() -> PackedStringArray:
	return PackedStringArray(_friends.keys())


func send(peer_id: String, msg: Dictionary) -> bool:
	if not _friends.has(peer_id):
		return false
	return _send_on(_friends[peer_id]["link"], msg)


func poll() -> void:
	native.poll()
	var events := _events
	_events = []
	for e in events:
		_on_event(e)


func close() -> void:
	advertising = false
	native.send({"op": "ble_close"})
	_links.clear()
	_friends.clear()
	_events.clear()


func _send_on(link: String, msg: Dictionary) -> bool:
	if not _links.has(link):
		return false
	var data := Marshalls.raw_to_base64(JSON.stringify(msg).to_utf8_buffer())
	return native.send({"op": "ble_send", "link": link, "data": data})


func _on_event(e: Dictionary) -> void:
	var link := str(e.get("link", ""))
	match str(e.get("op", "")):
		"ble_state":
			state = str(e.get("state", ""))
		"ble_up":
			if link.is_empty() or _links.has(link):
				return
			_links[link] = ""
			_send_on(link, M.hello(player_id, str(info.get("name", ""))))
		"ble_down":
			_link_closed(link)
		"ble_gone":
			# The native side stopped, and its links with it.
			for each: String in _links.keys():
				_link_closed(each)
		"ble_data":
			if _links.has(link) and typeof(e.get("data")) == TYPE_STRING:
				_on_packet(link, Marshalls.base64_to_raw(e["data"]))


func _link_closed(link: String) -> void:
	if not _links.has(link):
		return
	var id: String = _links[link]
	_links.erase(link)
	if id.is_empty() or not _friends.has(id) or _friends[id]["link"] != link:
		return
	# Another link to the same friend carries on, if there is one.
	for other in _links:
		if _links[other] == id:
			_friends[id]["link"] = other
			return
	_friends.erase(id)
	peer_lost.emit(id)


func _on_packet(link: String, bytes: PackedByteArray) -> void:
	if bytes.is_empty() or bytes.size() > MAX_PACKET:
		return
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not M.validate(json.data):
		return
	var msg: Dictionary = json.data
	if msg["t"] == M.HELLO:
		var id: String = msg["id"]
		if id == player_id:
			return
		_links[link] = id
		var was: Variant = _friends.get(id)
		_friends[id] = {"name": msg["name"], "protocol": int(msg["protocol"]), "link": link}
		if was == null or was["name"] != msg["name"] or was["protocol"] != int(msg["protocol"]):
			peer_found.emit(id, {"name": msg["name"], "protocol": int(msg["protocol"])})
		return
	var from: String = _links.get(link, "")
	if from.is_empty():
		return # no hello on this link yet: nobody to pass it on from
	message_received.emit(from, msg)
