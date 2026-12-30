class_name XoriaLanFinder
extends RefCounted
## Finds the iPhones and iPads that have Xoria open on the same network, for
## XoriaEnetTransport (Technical design, Nearby play). They can't hear a
## broadcast: iOS keeps that for apps with a permission Apple grants one by
## one. So the iPhone app registers a Bonjour service instead, which needs no
## such permission, and this asks the network who has one.
##
## It is Bonjour's own question (mDNS) in its simplest form, a "one-shot" query
## (RFC 6762, 5.1): one small packet to the mDNS group from a port of our own.
## iOS itself answers it straight back to that port, so nothing here has to
## listen to the group. What counts is where the answer came from: that is an
## iPhone with Xoria open.
##
## On iPhone and iPad the native side looks instead (XoriaNativeLanFinder). Not
## for the web build, which has no UDP.

## The service the iPhone app registers (XoriaLan in XoriaNative.swift).
const SERVICE := "_xoria._udp.local"
const GROUP := "224.0.0.251"
const PORT := 5353
const TYPE_PTR := 12
const CLASS_IN := 1
## Asks often at first, so a friend shows up at once, then now and then.
const ASK_AFTER_MS: Array[int] = [0, 1000, 2000, 5000]
## Kept this long after its last answer.
const KEEP_MS := 16000
## At most this many of this device's networks are asked.
const MAX_NETWORKS := 4

## Where questions go (tests point it at a stand-in).
var target: Array = [GROUP, PORT]
## This device's own addresses, one for each network it is on.
var addresses: Callable = func() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if XoriaCodes.is_private(ip) and not out.has(ip) and out.size() < MAX_NETWORKS:
			out.append(ip)
	return out

var _sockets: Array[PacketPeerUDP] = []
## The addresses the sockets are for.
var _mine := PackedStringArray()
var _asked := 0
var _next_ask := 0
## Address -> when it last answered.
var _seen := {}


## Starts looking. name is this device's own short name on the network.
func start(_name: String) -> void:
	_close()
	_asked = 0
	_next_ask = 0


func stop() -> void:
	_close()
	_seen.clear()


## The addresses of the devices that have Xoria open now.
func poll(now: int) -> PackedStringArray:
	if now >= _next_ask:
		_next_ask = now + ASK_AFTER_MS[mini(_asked + 1, ASK_AFTER_MS.size() - 1)]
		_asked += 1
		_ask()
	for udp in _sockets:
		while udp.get_available_packet_count() > 0:
			var bytes := udp.get_packet()
			var ip := udp.get_packet_ip()
			if answers(bytes) and not ip.is_empty():
				_seen[ip] = now
	for ip in _seen.keys():
		if now - int(_seen[ip]) > KEEP_MS:
			_seen.erase(ip)
	return PackedStringArray(_seen.keys())


## Asks on every network this device is on. The sockets are made afresh once
## the networks change (the phone joined another Wi-Fi).
func _ask() -> void:
	var mine: PackedStringArray = addresses.call()
	if mine != _mine or _sockets.is_empty():
		_close()
		_mine = mine
		for ip in mine:
			var udp := PacketPeerUDP.new()
			if udp.bind(0, ip) == OK:
				udp.set_dest_address(target[0], target[1])
				_sockets.append(udp)
	for udp in _sockets:
		udp.put_packet(question())


func _close() -> void:
	for udp in _sockets:
		udp.close()
	_sockets.clear()


## The question "who has a Xoria service?" as a DNS message.
static func question() -> PackedByteArray:
	var out := PackedByteArray([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	for label in SERVICE.split("."):
		out.append(label.length())
		out.append_array(label.to_ascii_buffer())
	out.append_array([0, 0, TYPE_PTR, 0, CLASS_IN])
	return out


## True when a DNS message is an answer that names a Xoria service.
static func answers(bytes: PackedByteArray) -> bool:
	if bytes.size() < 12 or bytes[2] & 0x80 == 0:
		return false
	var at := 12
	for i in _u16(bytes, 4):
		at = _name(bytes, at)[1] + 4
		if at > bytes.size():
			return false
	for i in _u16(bytes, 6):
		var got := _name(bytes, at)
		at = got[1]
		if at + 10 > bytes.size():
			return false
		var length := _u16(bytes, at + 8)
		# A service that goes away says so with no time left to live.
		var lives := _u16(bytes, at + 4) > 0 or _u16(bytes, at + 6) > 0
		if _u16(bytes, at) == TYPE_PTR and lives and (got[0] as String).to_lower() == SERVICE:
			return true
		at += 10 + length
	return false


static func _u16(bytes: PackedByteArray, at: int) -> int:
	return bytes[at] << 8 | bytes[at + 1] if at + 1 < bytes.size() else 0


## The name at a place in a DNS message, and where the message goes on after
## it: [name, next]. A name may end in a pointer to an earlier one; a broken
## message gives a place past its end.
static func _name(bytes: PackedByteArray, at: int) -> Array:
	var labels := PackedStringArray()
	var next := -1
	for hop in 64:
		if at >= bytes.size():
			break
		var n := bytes[at]
		if n == 0:
			return [".".join(labels), next if next >= 0 else at + 1]
		if n & 0xC0 == 0xC0:
			if next < 0:
				next = at + 2
			at = _u16(bytes, at) & 0x3FFF
			continue
		labels.append(bytes.slice(at + 1, at + 1 + n).get_string_from_utf8())
		at += 1 + n
	return ["", bytes.size() + 1]
