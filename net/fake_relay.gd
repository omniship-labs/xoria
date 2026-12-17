class_name XoriaFakeRelay
extends RefCounted
## An in-memory stand-in for the online play relay (server/relay), for tests.
## It follows the same rules: a code is taken with new=1, two players per
## code, messages to an away player are held until they come back, and a
## socket that can't join opens and closes at once with the relay's codes.
##
##     var relay := XoriaFakeRelay.new()
##     transport.make_socket = relay.socket

## code -> {"players": [[id, name], ...], "pending": {id: [text]}}
var codes := {}
## Every socket made, so tests can drop one.
var sockets: Array = []


func socket() -> Socket:
	var s := Socket.new(self)
	sockets.append(s)
	return s


## The sockets connected for a player id.
func online(id: String, code: String) -> Array:
	var out := []
	for s: Socket in sockets:
		if s.state == WebSocketPeer.STATE_OPEN and s.id == id and s.code == code:
			out.append(s)
	return out


func _open(s: Socket) -> void:
	var room: Variant = codes.get(s.code)
	var ids := []
	if room != null:
		for p: Array in room["players"]:
			ids.append(p[0])
	if s.made:
		if room != null and not ids.has(s.id):
			s._refuse(XoriaRelayTransport.CLOSE_TAKEN)
			return
		if room == null:
			room = {"players": [], "pending": {}}
			codes[s.code] = room
	elif room == null:
		s._refuse(XoriaRelayTransport.CLOSE_UNKNOWN)
		return
	if not ids.has(s.id):
		if ids.size() >= 2:
			s._refuse(XoriaRelayTransport.CLOSE_TAKEN)
			return
		room["players"].append([s.id, s.name])
	for old: Socket in online(s.id, s.code):
		old._drop(XoriaRelayTransport.CLOSE_REPLACED)
	s.state = WebSocketPeer.STATE_OPEN
	var peers := []
	for p: Array in room["players"]:
		if p[0] != s.id:
			peers.append({"id": p[0], "name": p[1], "online": not online(p[0], s.code).is_empty()})
	s.inbox.append(JSON.stringify({"t": "_room", "peers": peers}))
	var held: Array = room["pending"].get(s.id, [])
	s.inbox.append_array(held)
	room["pending"][s.id] = []
	for p: Array in room["players"]:
		for o: Socket in online(p[0], s.code):
			if o != s:
				o.inbox.append(JSON.stringify({"t": "_peer", "id": s.id, "name": s.name, "online": true}))


func _relay(s: Socket, text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var t: Variant = json.data.get("t")
	if typeof(t) != TYPE_STRING or (t as String).begins_with("_"):
		return
	var room: Dictionary = codes[s.code]
	for p: Array in room["players"]:
		if p[0] == s.id:
			continue
		var there := online(p[0], s.code)
		if there.is_empty():
			if not room["pending"].has(p[0]):
				room["pending"][p[0]] = []
			room["pending"][p[0]].append(text)
		for o: Socket in there:
			o.inbox.append(text)


func _closed(s: Socket) -> void:
	if not codes.has(s.code) or not online(s.id, s.code).is_empty():
		return
	for p: Array in codes[s.code]["players"]:
		for o: Socket in online(p[0], s.code):
			o.inbox.append(JSON.stringify({"t": "_peer", "id": s.id, "name": s.name, "online": false}))


## One player's link to the fake relay, shaped like WebSocketPeer.
class Socket:
	extends RefCounted
	var relay: XoriaFakeRelay
	var state := WebSocketPeer.STATE_CLOSED
	var close_code := -1
	var code := ""
	var id := ""
	var name := ""
	var made := false
	var inbox: Array = []
	var _connecting := false

	func _init(p_relay: XoriaFakeRelay) -> void:
		relay = p_relay

	func connect_to_url(url: String) -> int:
		var path := url.split("?")[0]
		code = path.get_slice("/room/", 1)
		for kv in url.get_slice("?", 1).split("&"):
			var k := kv.get_slice("=", 0)
			var v := kv.get_slice("=", 1).uri_decode()
			match k:
				"id": id = v
				"name": name = v
				"new": made = v == "1"
		state = WebSocketPeer.STATE_CONNECTING
		_connecting = true
		return OK

	func poll() -> void:
		if _connecting:
			_connecting = false
			relay._open(self)

	func get_ready_state() -> int:
		return state

	func send_text(text: String) -> int:
		if state != WebSocketPeer.STATE_OPEN:
			return ERR_UNCONFIGURED
		relay._relay(self, text)
		return OK

	func get_available_packet_count() -> int:
		return inbox.size() if state == WebSocketPeer.STATE_OPEN else 0

	func get_packet() -> PackedByteArray:
		return (inbox.pop_front() as String).to_utf8_buffer()

	func get_close_code() -> int:
		return close_code

	func close(p_code: int = 1000, _reason: String = "") -> void:
		_drop(p_code)

	## The link drops (network gone, app closed).
	func _drop(p_code: int = 1006) -> void:
		if state == WebSocketPeer.STATE_CLOSED:
			return
		state = WebSocketPeer.STATE_CLOSED
		close_code = p_code
		inbox.clear()
		relay._closed(self)

	func _refuse(p_code: int) -> void:
		state = WebSocketPeer.STATE_CLOSED
		close_code = p_code
