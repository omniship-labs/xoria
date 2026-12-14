class_name XoriaFakeTransport
extends XoriaTransport
## An in-memory transport for tests: every FakeTransport sharing one Air can
## see the others while it advertises. Messages go round JSON on the way, as
## they would on a real link, and arrive on the receiver's next poll().
##
##     var air := XoriaFakeTransport.Air.new()
##     var a := XoriaFakeTransport.new(air)
##     var b := XoriaFakeTransport.new(air)

const M = preload("res://net/messages.gd")


## The space the fake devices share.
class Air:
	extends RefCounted
	var devices: Array = []


var air: Air
var player_id := ""
var info := {}
var advertising := false
## False while this device is out of reach (walked away, app closed).
var reachable := true

var _inbox: Array = []
var _seen := {}


func _init(p_air: Air) -> void:
	air = p_air
	air.devices.append(self)


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	player_id = p_player_id
	info = p_info.duplicate()
	advertising = true


func stop_advertising() -> void:
	advertising = false


func close() -> void:
	advertising = false
	reachable = false


## Takes this device out of reach, or brings it back.
func set_reachable(on: bool) -> void:
	reachable = on


func peers() -> PackedStringArray:
	var out := PackedStringArray()
	for d in _visible():
		out.append(d.player_id)
	return out


func send(peer_id: String, msg: Dictionary) -> bool:
	if not reachable:
		return false
	for d in air.devices:
		if d != self and d.player_id == peer_id and d.reachable:
			d._inbox.append([player_id, JSON.stringify(msg)])
			return true
	return false


## Drops a raw string in this device's inbox, as if a peer had sent it.
func inject(from_id: String, raw: String) -> void:
	_inbox.append([from_id, raw])


func poll() -> void:
	if not reachable:
		return
	var now := {}
	for d in _visible():
		now[d.player_id] = d.info
		if not _seen.has(d.player_id) or _seen[d.player_id] != d.info:
			peer_found.emit(d.player_id, d.info.duplicate())
	for id in _seen:
		if not now.has(id):
			peer_lost.emit(id)
	_seen = now
	var batch := _inbox
	_inbox = []
	for item in batch:
		var json := JSON.new()
		if json.parse(item[1]) != OK or not M.validate(json.data):
			continue
		message_received.emit(item[0], json.data)


func _visible() -> Array:
	var out := []
	for d in air.devices:
		if d != self and d.advertising and d.reachable and not d.player_id.is_empty():
			out.append(d)
	return out
