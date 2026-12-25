class_name XoriaRelayTransport
extends XoriaTransport
## Online play (Technical design, Online play): friends far apart reach each
## other through the relay, one WebSocket per game code. The game makes a
## code at random and opens it first (new=1); the friend opens the same code
## from the invite link or by typing it. The relay passes the nearby play
## messages between the two and holds them while one side is away, so the
## lobby and the games work as they do nearby.
##
## Each code is one room with at most one friend in it. A friend counts as
## found once their hello arrives, and as lost when the relay says they left
## or this side's link drops. Rooms with a friend are saved so the games they
## carry can be picked up after a restart.

const M = preload("res://net/messages.gd")
const URL := "wss://xoria-relay.omniship.dev"
const CODE_LENGTH := 6
const MAX_PACKET := 16384
const RETRY_MS := 2000
const MAX_RETRY_MS := 60000
## Keeping the link honest: a game sends PING this often and the relay answers
## PONG. Once it has answered, silence for DEAD_MS means the link is dead
## (the connection dropped without saying so, as after a closed laptop or a
## network change) and the game reconnects. Games before this ping never get a
## PONG from an older relay, so they are never cut off.
const PING := "_ping"
const PONG := "_pong"
const PING_MS := 25000
const DEAD_MS := 70000
## Close codes the relay uses (server/relay/src/worker.ts).
const CLOSE_REPLACED := 4000
const CLOSE_UNKNOWN := 4004
const CLOSE_TAKEN := 4009
const CLOSE_BUSY := 4029

## A typed code reached no game (mistyped, gone, or already two players).
signal code_failed(code: String)
## Too many new codes from this address for now: try again in a little while.
signal busy
## The relay's answer to Remind (server/relay/src/remind.ts): reason is
## "sent", "online", "no_push", "too_soon", "no_friend", "off" or "failed".
signal reminded(friend_id: String, reason: String)


## One game code and the friend in it.
class Room:
	extends RefCounted
	var code := ""
	## True for a code this device made: it opens with new=1.
	var made_here := false
	var friend_id := ""
	var friend_name := ""
	## The friend's hello arrived and they are connected.
	var found := false
	var socket: Variant = null
	var retry_at := 0
	var retry_ms := RETRY_MS
	## Given up on (no such code, full, or replaced by a newer link).
	var dead := false
	## When the last packet came and the last PING went (clock milliseconds).
	var last_rx := -1
	var last_ping := -1
	## The relay has answered a PING on this link.
	var pong_seen := false


## Where the relay is. Tests point it elsewhere.
var base_url := URL
## Makes a socket: WebSocketPeer, or a fake in tests.
var make_socket: Callable = func() -> Variant: return WebSocketPeer.new()
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec
## Where rooms with a friend are kept between runs; "" keeps nothing.
var save_path := "user://online_rooms.json"

var player_id := ""
var info := {}
var advertising := false
## code -> Room
var rooms := {}

var _invite_code := ""
var _rng := RandomNumberGenerator.new()
## This device's push address from Apple (Technical design, Online play,
## Reminders): every code gets it, so a friend's Remind or move can reach
## this player while they are away. "" while notifications are off.
var push_token := ""
## The address came from a development build (Apple's sandbox).
var push_sandbox := false


func _init(p_save_path: String = "user://online_rooms.json") -> void:
	save_path = p_save_path
	_rng.randomize()
	_load()


## A fresh random code in the nearby codes' alphabet.
func random_code() -> String:
	var out := ""
	for i in CODE_LENGTH:
		out += XoriaCodes.ALPHABET[_rng.randi_range(0, XoriaCodes.ALPHABET.length() - 1)]
	return out


## A typed or linked code made tidy, or "" when it can't be one.
static func clean_code(code: String) -> String:
	var c := code.strip_edges().to_upper().replace(" ", "").replace("-", "") \
		.replace("O", "0").replace("I", "1").replace("L", "1")
	if c.length() != CODE_LENGTH:
		return ""
	for ch in c:
		if XoriaCodes.ALPHABET.find(ch) < 0:
			return ""
	return c


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	player_id = p_player_id
	info = p_info.duplicate()
	advertising = true
	for room: Room in rooms.values():
		if room.socket != null and _is_open(room):
			_hello(room)


func stop_advertising() -> void:
	advertising = false


## The code to send a friend far away. The same code until a friend arrives
## in it; then the next call makes a new one.
func my_code() -> String:
	if player_id.is_empty():
		return ""
	var room: Room = rooms.get(_invite_code)
	if room == null or room.dead or not room.friend_id.is_empty():
		_invite_code = random_code()
		room = Room.new()
		room.code = _invite_code
		room.made_here = true
		rooms[_invite_code] = room
		_connect(room)
	return _invite_code


func join_code(code: String) -> bool:
	var c := clean_code(code)
	if c.is_empty() or player_id.is_empty():
		return false
	var room: Room = rooms.get(c)
	if room == null:
		room = Room.new()
		room.code = c
		rooms[c] = room
	room.dead = false
	if room.socket == null:
		_connect(room)
	return true


## The link a friend opens to join this device's current code.
func far_code() -> String:
	return my_code()


func join_far(code: String) -> bool:
	return join_code(code)


func invite_link() -> String:
	return XoriaTransport.link_for_code(my_code())


func send(peer_id: String, msg: Dictionary) -> bool:
	var room := room_of(peer_id)
	if room == null or not _is_open(room):
		XoriaNetLog.add("could not send %s: %s" % [XoriaNetLog.brief(msg),
			"no code with them" if room == null else "link down"])
		return false
	XoriaNetLog.add("sent %s" % XoriaNetLog.brief(msg))
	return room.socket.send_text(JSON.stringify(msg)) == OK


## One code's state in a few words, for the connection log.
func describe(code: String) -> String:
	var room: Room = rooms[code]
	var link := "given up" if room.dead else "open" if _is_open(room) else "closed"
	return "%s: link %s, friend %s" % [XoriaNetLog.short(code), link,
		"nobody yet" if room.friend_id.is_empty()
		else "%s %s" % [XoriaNetLog.short(room.friend_id), "here" if room.found else "away"]]


func friend_in(code: String) -> String:
	var room: Room = rooms.get(clean_code(code))
	return room.friend_id if room else ""


func wake_far(p_player_id: String, p_info: Dictionary) -> void:
	if not rooms.is_empty() and player_id.is_empty():
		advertise(p_player_id, p_info)


func peers() -> PackedStringArray:
	var out := PackedStringArray()
	for room: Room in rooms.values():
		if room.found:
			out.append(room.friend_id)
	return out


## Friends in a game code, online or not: their messages wait for them.
func known_peers() -> Dictionary:
	var out := {}
	for room: Room in rooms.values():
		if not room.friend_id.is_empty() and not room.dead:
			out[room.friend_id] = room.friend_name
	return out


## The room a friend is in, or null.
func room_of(friend_id: String) -> Room:
	for room: Room in rooms.values():
		if room.friend_id == friend_id and not room.dead:
			return room
	return null


## Gives every code this device's push address, or takes it away ("").
func set_push(token: String, sandbox: bool) -> void:
	if token == push_token and sandbox == push_sandbox:
		return
	push_token = token
	push_sandbox = sandbox
	for room: Room in rooms.values():
		if _is_open(room):
			_send_push(room)


## Asks the relay to remind a friend who is away (a notification on their
## phone). The answer comes as reminded. False when there's no open link to
## the friend's code.
func remind(friend_id: String) -> bool:
	return _control(friend_id, {"t": "_remind"})


## Asks the relay to tell a friend who is away that it's their turn. game and
## state (XoriaLiveFeed.state_of) say where the game stands, so the friend's
## widgets can show it without the game being opened.
func ping_turn(friend_id: String, game := "", state: Dictionary = {}) -> bool:
	var msg := {"t": "_turn"}
	if not game.is_empty():
		msg["game"] = game
		msg["state"] = state
	return _control(friend_id, msg)


## Tells the friend's code where this player's Live Activity for the game is
## reached ("" when it ended). False when there's no open link to the code.
func set_live(friend_id: String, token: String, sandbox: bool) -> bool:
	return _control(friend_id, {"t": "_live", "token": token, "sandbox": sandbox})


## Asks the relay to show the game on the friend's Live Activity (the state
## as game/live_feed.gd makes it). False when there's no open link.
func send_state(friend_id: String, state: Dictionary) -> bool:
	return _control(friend_id, {"t": "_state", "state": state})


func _control(friend_id: String, msg: Dictionary) -> bool:
	var room := room_of(friend_id)
	if room == null or not _is_open(room):
		return false
	return room.socket.send_text(JSON.stringify(msg)) == OK


func _send_push(room: Room) -> void:
	room.socket.send_text(JSON.stringify({"t": "_push", "token": push_token, "sandbox": push_sandbox}))


## Leaves a code for good (its game is over or deleted).
func forget(code: String) -> void:
	var room: Room = rooms.get(code)
	if room == null:
		return
	if room.socket != null:
		room.socket.close()
	rooms.erase(code)
	if room.found:
		peer_lost.emit(room.friend_id)
	_save()


func poll() -> void:
	for room: Room in rooms.values():
		_poll_room(room)


func close() -> void:
	advertising = false
	for room: Room in rooms.values():
		if room.socket != null:
			room.socket.close()
			room.socket = null
		room.found = false


func _poll_room(room: Room) -> void:
	if room.dead:
		return
	if room.socket == null:
		if not player_id.is_empty() and clock.call() >= room.retry_at:
			_connect(room)
		return
	room.socket.poll()
	match room.socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			var now: int = clock.call()
			if room.last_rx < 0:
				room.last_rx = now
				room.last_ping = now
			while room.socket != null and room.socket.get_available_packet_count() > 0:
				room.last_rx = now
				_on_packet(room, room.socket.get_packet())
			if room.socket != null:
				_keep_alive(room, now)
		WebSocketPeer.STATE_CLOSED:
			_on_closed(room, room.socket.get_close_code())


## Sends the PING when it is time, and drops a link that has gone silent after
## the relay had been answering.
func _keep_alive(room: Room, now: int) -> void:
	if room.pong_seen and now - room.last_rx >= DEAD_MS:
		var was_found := room.found
		room.socket.close()
		room.socket = null
		room.found = false
		room.pong_seen = false
		room.retry_at = now
		if was_found:
			peer_lost.emit(room.friend_id)
		return
	if now - room.last_ping >= PING_MS:
		room.last_ping = now
		room.socket.send_text(PING)


func _connect(room: Room) -> void:
	if player_id.is_empty():
		return
	var url := "%s/room/%s?id=%s&name=%s" % [base_url, room.code, player_id.uri_encode(),
		str(info.get("name", "")).uri_encode()]
	if room.made_here and room.friend_id.is_empty():
		url += "&new=1"
	room.socket = make_socket.call()
	room.last_rx = -1
	room.last_ping = -1
	room.pong_seen = false
	if room.socket.connect_to_url(url) != OK:
		room.socket = null
		_back_off(room)


func _on_closed(room: Room, code: int) -> void:
	XoriaNetLog.add("link %s closed (%d)" % [XoriaNetLog.short(room.code), code])
	room.socket = null
	var was_found := room.found
	room.found = false
	match code:
		CLOSE_UNKNOWN, CLOSE_TAKEN, CLOSE_REPLACED:
			room.dead = true
			if room.code == _invite_code and room.friend_id.is_empty():
				_invite_code = ""
			elif not room.made_here and room.friend_id.is_empty():
				code_failed.emit(room.code)
		CLOSE_BUSY:
			room.dead = true
			if room.code == _invite_code:
				_invite_code = ""
			busy.emit()
		_:
			_back_off(room)
	if was_found:
		peer_lost.emit(room.friend_id)


func _back_off(room: Room) -> void:
	room.retry_at = clock.call() + room.retry_ms
	room.retry_ms = mini(room.retry_ms * 2, MAX_RETRY_MS)


func _is_open(room: Room) -> bool:
	return room.socket != null and room.socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func _hello(room: Room) -> void:
	room.socket.send_text(JSON.stringify(M.hello(player_id, str(info.get("name", "")),
		int(info.get("starts", -1)))))


func _on_packet(room: Room, bytes: PackedByteArray) -> void:
	if bytes.size() > MAX_PACKET:
		return
	var text := bytes.get_string_from_utf8()
	if text == PONG:
		room.pong_seen = true
		return
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = json.data
	match msg.get("t"):
		"_room":
			room.retry_ms = RETRY_MS
			var list: Variant = msg.get("peers")
			if typeof(list) == TYPE_ARRAY:
				for p: Variant in list:
					if typeof(p) == TYPE_DICTIONARY and M._is_id(p.get("id")):
						_set_friend(room, p["id"], str(p.get("name", "")))
			_hello(room)
			if not push_token.is_empty():
				_send_push(room)
			var there := false
			if typeof(list) == TYPE_ARRAY:
				for p: Variant in list:
					there = there or (typeof(p) == TYPE_DICTIONARY and p.get("online") == true)
			XoriaNetLog.add("link %s open, friend %s" % [XoriaNetLog.short(room.code),
				"nobody yet" if room.friend_id.is_empty() else "here" if there else "away"])
			if not room.friend_id.is_empty():
				linked.emit(room.friend_id, there)
			return
		"_reminded":
			if not room.friend_id.is_empty():
				reminded.emit(room.friend_id, str(msg.get("reason", "failed")))
			return
		"_peer":
			if not M._is_id(msg.get("id")):
				return
			_set_friend(room, msg["id"], str(msg.get("name", "")))
			if msg.get("online") == true:
				_hello(room)
			elif room.found:
				room.found = false
				peer_lost.emit(room.friend_id)
			return
	if not M.validate(msg):
		return
	if msg["t"] == M.HELLO:
		if msg["id"] == player_id:
			return
		_set_friend(room, msg["id"], msg["name"])
		room.found = true
		var found := {"name": msg["name"], "code": true,
			"protocol": int(msg["protocol"]), "online": true}
		if M._is_int(msg.get("starts")) and int(msg["starts"]) in [0, 1]:
			found["starts"] = int(msg["starts"])
		peer_found.emit(room.friend_id, found)
		return
	if not room.friend_id.is_empty():
		XoriaNetLog.add("got %s" % XoriaNetLog.brief(msg))
		message_received.emit(room.friend_id, msg)


func _set_friend(room: Room, id: String, p_name: String) -> void:
	if id == player_id:
		return
	var changed := room.friend_id != id or (not p_name.is_empty() and room.friend_name != p_name)
	room.friend_id = id
	if not p_name.is_empty():
		room.friend_name = p_name
	if changed:
		_save()


func _save() -> void:
	if save_path.is_empty():
		return
	var out := {}
	for room: Room in rooms.values():
		if not room.friend_id.is_empty() and not room.dead:
			out[room.code] = {"friend": room.friend_id, "name": room.friend_name,
				"mine": room.made_here}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out))


func _load() -> void:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK \
			or typeof(json.data) != TYPE_DICTIONARY:
		return
	for code: Variant in json.data:
		var d: Variant = json.data[code]
		if typeof(code) != TYPE_STRING or clean_code(code) != code or typeof(d) != TYPE_DICTIONARY \
				or not M._is_id(d.get("friend")):
			continue
		var room := Room.new()
		room.code = code
		room.friend_id = d["friend"]
		room.friend_name = str(d.get("name", ""))
		room.made_here = d.get("mine") == true
		rooms[code] = room
