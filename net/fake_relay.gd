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
## code -> {player id: push token} the games gave (_push).
var push := {}
## Notifications the real relay would send through Apple, oldest first:
## {"code", "to", "kind": "remind" or "turn", "token"}.
var pings: Array = []
## code -> {player id: Live Activity token} the games gave (_live).
var live := {}
## Live Activity updates the real relay would push, oldest first:
## {"code", "to", "token", "state"}.
var live_updates: Array = []
## Remind answers "off" like a relay with no Apple push key.
var push_off := false


func socket() -> Socket:
	var s := Socket.new(self)
	sockets.append(s)
	return s


## The sockets connected for a player id.
## Whether the relay answers a game's PING (an older relay does not).
var answers_pings := true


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
	if text == "_ping":
		# The real relay answers for free; a muted link answers nothing.
		if answers_pings and not s.muted:
			s.inbox.append("_pong")
		return
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var t: Variant = json.data.get("t")
	if t in ["_push", "_remind", "_turn", "_live", "_state"]:
		_control(s, t, json.data)
		return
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


## The messages for the relay itself, as server/relay/src/remind.ts handles
## them (without the waits between reminders).
func _control(s: Socket, t: String, msg: Dictionary) -> void:
	var room: Dictionary = codes[s.code]
	if t == "_live":
		if not live.has(s.code):
			live[s.code] = {}
		var live_token := str(msg.get("token", ""))
		if live_token.is_empty():
			live[s.code].erase(s.id)
		else:
			live[s.code][s.id] = live_token
		return
	if t == "_state":
		for p: Array in room["players"]:
			var friend: String = p[0]
			if friend == s.id or not live.get(s.code, {}).has(friend):
				continue
			live_updates.append({"code": s.code, "to": friend, "token": live[s.code][friend],
				"state": msg.get("state", {})})
			if str(msg.get("state", {}).get("winner", "")) != "":
				live[s.code].erase(friend)
		return
	if t == "_push":
		if not push.has(s.code):
			push[s.code] = {}
		var token := str(msg.get("token", ""))
		if token.is_empty():
			push[s.code].erase(s.id)
		else:
			push[s.code][s.id] = token
		return
	var reason := "sent"
	var to := ""
	for p: Array in room["players"]:
		if p[0] != s.id:
			to = p[0]
	var token: String = push.get(s.code, {}).get(to, "")
	if to.is_empty():
		reason = "no_friend"
	elif not online(to, s.code).is_empty():
		reason = "online"
	elif token.is_empty():
		reason = "no_push"
	elif push_off:
		reason = "off"
	else:
		pings.append({"code": s.code, "to": to, "kind": "turn" if t == "_turn" else "remind",
			"token": token, "game": str(msg.get("game", "")), "state": msg.get("state", {})})
	if t == "_remind":
		s.inbox.append(JSON.stringify({"t": "_reminded", "ok": reason == "sent", "reason": reason}))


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
	## A link that went quiet without closing (tests): nothing gets through
	## and the game only finds out by the missing PONGs.
	var muted := false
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
		if muted:
			inbox.clear()
		if _connecting:
			_connecting = false
			relay._open(self)

	func get_ready_state() -> int:
		return state

	func send_text(text: String) -> int:
		if state != WebSocketPeer.STATE_OPEN:
			return ERR_UNCONFIGURED
		if muted:
			return OK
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
