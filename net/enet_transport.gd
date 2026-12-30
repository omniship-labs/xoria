class_name XoriaEnetTransport
extends XoriaTransport
## Apps on the same Wi-Fi (Technical design, Nearby play): each app shouts a
## small beacon (its player id and name) by UDP broadcast about once a second
## while it advertises, and friends talk over Godot's ENet. Players never see
## any of this, only names.
##
## An iPhone can neither send nor hear a broadcast (XoriaLanFinder says why),
## so the same beacon also goes straight to each device known to have Xoria
## open: those the finder found, and those whose own beacon was heard. One side
## finding the other is enough for both to show up.
##
## A friend is lost when their beacon stops for LOST_MS. A message to a friend
## opens an ENet link to the address their beacon came from, if none is open,
## and waits in a queue until it connects. Each link starts with a hello, so
## the other side knows who is on it.
##
## Not for the web build: a browser can't reach UDP. Sockets open only once
## advertise() is called.

const M = preload("res://net/messages.gd")

## The beacon's port. Every app listens here.
const DISCOVERY_PORT := 47863
## Marks a beacon as Xoria's.
const BEACON := "xoria"
const BEACON_EVERY_MS := 1000
const LOST_MS := 4500
## A link that hasn't connected after this long is dropped (and its messages
## with it; the game's own resend covers them).
const CONNECT_TIMEOUT_MS := 6000
const MAX_PEERS := 16
const MAX_PACKET := 16384

## A device's beacons go straight to it for this long after it was last heard.
const DIRECT_MS := 15000
## And to this many devices at most.
const MAX_DIRECT := 32

## Where beacons go: the broadcast address and port. Tests point this at
## another transport on the same machine.
var beacon_targets: Array = [["255.255.255.255", DISCOVERY_PORT]]
## The port to hear beacons on (0 to let the system pick, for tests).
var discovery_port := DISCOVERY_PORT
## The ENet port codes lead to. Every app tries it first.
const CODE_PORT := 47864

## The ENet port to listen on. If it is taken (another app on this machine)
## the system picks one: beacons still work, codes don't.
var game_port := CODE_PORT
## The port a friend's code leads to (tests point it elsewhere).
var code_port := CODE_PORT
## This device's local address; "" looks it up.
var local_ip := ""
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec

var player_id := ""
var info := {}
var advertising := false

## Finds devices that can't hear a broadcast. Null finds none.
var finder := XoriaLanFinder.new()
## Serves the web build to a friend without the app, and their browser's
## WebSocket. Tests swap in their own.
var web := XoriaWebHost.new()
## Browsers on a WebSocket: WebSocketPeer -> true once hello was sent.
var _sockets := {}
var _udp: PacketPeerUDP
var _host: ENetConnection
var _next_beacon := 0
## Devices beacons go straight to: "address port" -> until when.
var _direct := {}
## Friends heard: id -> {"name", "ip", "port", "seen"}.
var _friends := {}
## Open links: id -> ENetPacketPeer (connected and hello sent).
var _links := {}
## Links still connecting: ENetPacketPeer -> {"id", "queue", "since"}.
var _pending := {}
## Who is on each connected link: ENetPacketPeer -> player id. Both sides
## may open a link at once; messages count on either.
var _who := {}


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	player_id = p_player_id
	info = p_info.duplicate()
	advertising = true
	_open()
	_next_beacon = 0
	if finder:
		# The name says nothing about the player or the device.
		finder.start("Xoria " + XoriaBleTransport.token_for(player_id))


func stop_advertising() -> void:
	advertising = false
	_direct.clear()
	if finder:
		finder.stop()


## Opens the sockets once. Returns false if they can't be opened.
func _open() -> bool:
	if _host != null:
		return true
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(discovery_port) != OK:
		push_warning("Nearby play: can't listen for friends on port %d" % discovery_port)
	_host = ENetConnection.new()
	if _host.create_host_bound("*", game_port, MAX_PEERS) != OK:
		_host = ENetConnection.new()
		if _host.create_host_bound("*", 0, MAX_PEERS) != OK:
			_host = null
			return false
	if web.start():
		web.socket_opened.connect(func(ws: WebSocketPeer) -> void: _sockets[ws] = false)
	return true


## The link a QR code holds, for a friend without the app; "" when this app
## has no web build to serve or no network.
func browser_link() -> String:
	var code := my_code()
	if code.is_empty() or not web.is_serving():
		return ""
	return web.url(_my_ip(), code)


func _my_ip() -> String:
	return local_ip if not local_ip.is_empty() else XoriaCodes.local_ip()


func my_code() -> String:
	if not _open() or enet_port() != CODE_PORT and code_port == CODE_PORT:
		return ""
	return XoriaCodes.encode(_my_ip())


func join_code(code: String) -> bool:
	var ip := XoriaCodes.decode(code, _my_ip())
	if ip.is_empty() or not _open():
		return false
	if ip == _my_ip() and enet_port() == code_port:
		return false # our own code
	var peer := _host.connect_to_host(ip, code_port, 1)
	if peer == null:
		return false
	_pending[peer] = {"id": "", "queue": [], "since": clock.call()}
	return true


## The port this side's beacon is heard on (after advertise()).
func listening_port() -> int:
	return _udp.get_local_port() if _udp else 0


func enet_port() -> int:
	return _host.get_local_port() if _host else 0


func peers() -> PackedStringArray:
	return PackedStringArray(_friends.keys())


func send(peer_id: String, msg: Dictionary) -> bool:
	if _host == null:
		return false
	var text := JSON.stringify(msg)
	if _links.has(peer_id):
		if _send_on(_links[peer_id], text):
			return true
		_links.erase(peer_id)
	for p in _pending:
		if _pending[p]["id"] == peer_id:
			_pending[p]["queue"].append(text)
			return true
	if not _friends.has(peer_id):
		return false
	var f: Dictionary = _friends[peer_id]
	if not f.has("ip"):
		return false
	var peer := _host.connect_to_host(f["ip"], f["port"], 1)
	if peer == null:
		return false
	_pending[peer] = {"id": peer_id, "queue": [text], "since": clock.call()}
	return true


func poll() -> void:
	if _host == null:
		return
	var now: int = clock.call()
	if advertising and finder:
		for ip in finder.poll(now):
			_beacon_straight_to(ip, DISCOVERY_PORT, now)
	if advertising and now >= _next_beacon:
		_next_beacon = now + BEACON_EVERY_MS
		_beacon()
	_read_beacons(now)
	for id in _friends.keys():
		if not _friends[id].get("linked", false) and now - int(_friends[id]["seen"]) > LOST_MS:
			_friends.erase(id)
			peer_lost.emit(id)
	for p in _pending.keys():
		if now - int(_pending[p]["since"]) > CONNECT_TIMEOUT_MS:
			_pending.erase(p)
			p.reset()
	while true:
		var ev := _host.service()
		if ev[0] == ENetConnection.EVENT_NONE or ev[0] == ENetConnection.EVENT_ERROR:
			break
		_on_event(ev[0], ev[1])
	web.poll()
	for ws in _sockets.keys():
		_poll_socket(ws)


func close() -> void:
	stop_advertising()
	for ws in _sockets:
		(ws as WebSocketPeer).close()
	_sockets.clear()
	web.stop()
	if _host:
		for id in _links:
			if _links[id] is ENetPacketPeer:
				(_links[id] as ENetPacketPeer).peer_disconnect_later()
		_host.flush()
		_host.destroy()
		_host = null
	if _udp:
		_udp.close()
		_udp = null
	_links.clear()
	_pending.clear()
	_who.clear()
	_friends.clear()


func _beacon() -> void:
	var b := M.hello(player_id, str(info.get("name", "")))
	b["x"] = BEACON
	b["port"] = enet_port()
	var bytes := JSON.stringify(b).to_utf8_buffer()
	for t in beacon_targets:
		_udp.set_dest_address(t[0], t[1])
		_udp.put_packet(bytes)
	var now: int = clock.call()
	for key: String in _direct.keys():
		if now > int(_direct[key]):
			_direct.erase(key)
			continue
		_udp.set_dest_address(key.get_slice(" ", 0), int(key.get_slice(" ", 1)))
		_udp.put_packet(bytes)


## Beacons go straight to this device too from now on, the first at once.
func _beacon_straight_to(ip: String, port: int, now: int) -> void:
	if beacon_targets.has([ip, port]):
		return # it gets them already
	var key := "%s %d" % [ip, port]
	if not _direct.has(key):
		if _direct.size() >= MAX_DIRECT:
			return
		_next_beacon = 0
		XoriaNetLog.add("a device close by has the game open")
	_direct[key] = now + DIRECT_MS


func _read_beacons(now: int) -> void:
	if _udp == null:
		return
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var from_port := _udp.get_packet_port()
		if bytes.size() > MAX_PACKET:
			continue
		var json := JSON.new()
		if json.parse(bytes.get_string_from_utf8()) != OK:
			continue
		var b: Variant = json.data
		if not M.validate(b) or b["t"] != M.HELLO or b.get("x") != BEACON \
				or not M._is_int(b.get("port")):
			continue
		var id: String = b["id"]
		if id == player_id:
			continue
		var port := int(b["port"])
		if port <= 0 or port > 65535:
			continue
		# They may not hear our broadcasts, so answer where they are.
		if advertising:
			_beacon_straight_to(ip, from_port, now)
		var was: Variant = _friends.get(id)
		_friends[id] = {"name": b["name"], "ip": ip, "port": port, "seen": now,
			"linked": was != null and was.get("linked", false), "protocol": int(b["protocol"])}
		if was == null or was["name"] != b["name"] or was.get("protocol") != int(b["protocol"]):
			peer_found.emit(id, {"name": b["name"], "protocol": int(b["protocol"])})


func _on_event(kind: int, peer: ENetPacketPeer) -> void:
	match kind:
		ENetConnection.EVENT_CONNECT:
			_say_hello(peer)
			if _pending.has(peer) and not (_pending[peer]["id"] as String).is_empty():
				var p: Dictionary = _pending[peer]
				_pending.erase(peer)
				_links[p["id"]] = peer
				_who[peer] = p["id"]
				for text in p["queue"]:
					_send_on(peer, text)
		ENetConnection.EVENT_DISCONNECT:
			_link_closed(peer)
		ENetConnection.EVENT_RECEIVE:
			while peer.get_available_packet_count() > 0:
				_on_packet(peer, peer.get_packet())


## A link closed: a friend reached only through it is gone.
func _link_closed(peer: Object) -> void:
	_pending.erase(peer)
	var gone: String = _who.get(peer, "")
	_who.erase(peer)
	if not gone.is_empty() and _friends.has(gone) and _friends[gone].get("linked", false) \
			and not _who.values().has(gone):
		_friends.erase(gone)
		peer_lost.emit(gone)
	for id in _links.keys():
		if _links[id] == peer:
			_links.erase(id)
			# Both sides opened a link: carry on over the other one.
			for other in _who:
				if _who[other] == id:
					_links[id] = other
					break


func _poll_socket(ws: WebSocketPeer) -> void:
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _sockets[ws]:
				_sockets[ws] = true
				_say_hello(ws)
			while ws.get_available_packet_count() > 0:
				_on_packet(ws, ws.get_packet())
		WebSocketPeer.STATE_CLOSED:
			_sockets.erase(ws)
			_link_closed(ws)


## Sends on an ENet link or a browser's WebSocket. False when it's closed.
func _send_on(peer: Object, text: String) -> bool:
	if peer is ENetPacketPeer:
		if (peer as ENetPacketPeer).get_state() != ENetPacketPeer.STATE_CONNECTED:
			return false
		(peer as ENetPacketPeer).send(0, text.to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE)
		return true
	if peer is WebSocketPeer:
		if (peer as WebSocketPeer).get_ready_state() != WebSocketPeer.STATE_OPEN:
			return false
		return (peer as WebSocketPeer).send_text(text) == OK
	return false


func _say_hello(peer: Object) -> void:
	_send_on(peer, JSON.stringify(M.hello(player_id, str(info.get("name", "")))))


func _on_packet(peer: Object, bytes: PackedByteArray) -> void:
	if bytes.size() > MAX_PACKET:
		return
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not M.validate(json.data):
		return
	var msg: Dictionary = json.data
	if msg["t"] == M.HELLO:
		var id: String = msg["id"]
		if id == player_id:
			return
		_who[peer] = id
		if not _links.has(id):
			_links[id] = peer
		var by_code := _pending.has(peer)
		_pending.erase(peer)
		if not _friends.has(id) or by_code:
			# Reached by a code (either side): a friend for as long as the link
			# stays up.
			var was: Variant = _friends.get(id)
			_friends[id] = {"name": msg["name"], "seen": clock.call(), "linked": true,
				"protocol": int(msg["protocol"])}
			if was == null or by_code:
				peer_found.emit(id, {"name": msg["name"], "code": by_code,
					"protocol": int(msg["protocol"])})
		return
	var from := _id_of(peer)
	if from.is_empty():
		return # no hello on this link yet: nobody to pass it on from
	message_received.emit(from, msg)


func _id_of(peer: Object) -> String:
	return _who.get(peer, "")
