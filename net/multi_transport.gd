class_name XoriaMultiTransport
extends XoriaTransport
## Two links in one: friends close by (near) and friends far away through the
## relay (far). A friend is reached on whichever link is up, close by first,
## and is only lost when both links lose them, so a game that began on Wi-Fi
## goes on over the relay when a friend walks out of reach.

var near: XoriaTransport
var far: XoriaTransport

## Friend id -> {"near": bool, "far": bool}: which links see them now.
var _links := {}


func _init(p_near: XoriaTransport, p_far: XoriaTransport) -> void:
	near = p_near
	far = p_far
	near.peer_found.connect(func(id: String, info: Dictionary) -> void: _found("near", id, info))
	far.peer_found.connect(func(id: String, info: Dictionary) -> void: _found("far", id, info))
	near.peer_lost.connect(func(id: String) -> void: _lost("near", id))
	far.peer_lost.connect(func(id: String) -> void: _lost("far", id))
	near.linked.connect(func(id: String, online: bool) -> void: linked.emit(id, online))
	far.linked.connect(func(id: String, online: bool) -> void: linked.emit(id, online))
	near.message_received.connect(func(id: String, msg: Dictionary) -> void: message_received.emit(id, msg))
	far.message_received.connect(func(id: String, msg: Dictionary) -> void: message_received.emit(id, msg))


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	near.advertise(p_player_id, p_info)
	far.advertise(p_player_id, p_info)


func stop_advertising() -> void:
	near.stop_advertising()
	far.stop_advertising()


func send(peer_id: String, msg: Dictionary) -> bool:
	if near.peers().has(peer_id) and near.send(peer_id, msg):
		return true
	return far.send(peer_id, msg)


func peers() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _links:
		if _links[id]["near"] or _links[id]["far"]:
			out.append(id)
	return out


func known_peers() -> Dictionary:
	return far.known_peers()


func poll() -> void:
	near.poll()
	far.poll()


func my_code() -> String:
	return near.my_code()


func join_code(code: String) -> bool:
	return near.join_code(code)


func browser_link() -> String:
	return near.browser_link()


func far_code() -> String:
	return far.far_code()


func join_far(code: String) -> bool:
	return far.join_far(code)


func friend_in(code: String) -> String:
	return far.friend_in(code)


func wake_far(p_player_id: String, p_info: Dictionary) -> void:
	near.wake_far(p_player_id, p_info)
	far.wake_far(p_player_id, p_info)


func close() -> void:
	near.close()
	far.close()


## True when the friend is seen on the link named ("near" or "far").
func on_link(link: String, friend_id: String) -> bool:
	return bool(_links.get(friend_id, {}).get(link, false))


func _found(link: String, id: String, info: Dictionary) -> void:
	var was_up: bool = _links.has(id) and (_links[id]["near"] or _links[id]["far"])
	if not _links.has(id):
		_links[id] = {"near": false, "far": false}
	_links[id][link] = true
	XoriaNetLog.add("friend %s reached %s" % [XoriaNetLog.short(id), "close by" if link == "near" else "online"])
	# The relay's hello for a friend already seen close by adds nothing new.
	if was_up and link == "far":
		return
	peer_found.emit(id, info)
	if was_up:
		linked.emit(id, true) # from online to close by, in the middle of a game


func _lost(link: String, id: String) -> void:
	if not _links.has(id):
		return
	_links[id][link] = false
	XoriaNetLog.add("friend %s lost %s" % [XoriaNetLog.short(id), "close by" if link == "near" else "online"])
	if not _links[id]["near"] and not _links[id]["far"]:
		_links.erase(id)
		peer_lost.emit(id)
	else:
		linked.emit(id, true) # the other link carries on
