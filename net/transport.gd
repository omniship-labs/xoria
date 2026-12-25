class_name XoriaTransport
extends RefCounted
## One way for two nearby devices to talk (Technical design, Nearby play). The
## game only ever sees this interface, so it never knows which link carries a
## message. Each link (the same Wi-Fi, a browser, Bluetooth) is one subclass;
## FakeTransport stands in for all of them in tests.
##
## Peers are known by their player id. Nothing happens on its own: call poll()
## every frame, and the signals fire from inside it.

## A player close by showed up, or changed what they advertise (info holds at
## least "name").
signal peer_found(peer_id: String, info: Dictionary)
## A player close by can no longer be reached.
signal peer_lost(peer_id: String)
## A message arrived. Only messages that pass XoriaNetMessages.validate() are
## passed on.
signal message_received(peer_id: String, msg: Dictionary)
## The way to a friend changed or opened again, whether or not they are there
## (online): what was sent just before may be lost, so the game checks.
signal linked(peer_id: String, online: bool)


## Starts telling players close by who we are (player id and name). This base
## reaches nobody: it is what the game holds until a real link is plugged in.
func advertise(_player_id: String, _info: Dictionary) -> void:
	pass


func stop_advertising() -> void:
	pass


## Sends msg to a peer, reaching it on whatever link works. Returns false when
## the peer can't be reached right now.
func send(_peer_id: String, _msg: Dictionary) -> bool:
	return false


## The ids of the players this transport can reach now.
func peers() -> PackedStringArray:
	return PackedStringArray()


## Friends this transport can still reach later even when they are not online
## right now (their messages wait for them): player id -> name. Links that only
## reach friends who are close by have none.
func known_peers() -> Dictionary:
	return {}


## Delivers what has arrived since the last call, as signals.
func poll() -> void:
	pass


## This device's code for "Can't find them?", or "" when it has none.
func my_code() -> String:
	return ""


## A code for a friend far away to meet this device at, or "" when this
## transport has no far link.
func far_code() -> String:
	return ""


## The invite link for a far code: opens the game (or the app) and joins it.
static func link_for_code(code: String) -> String:
	return XoriaInviteLink.make(code)


## Connects to the codes this device already shares with friends, without
## telling anyone close by. Links with no codes do nothing.
func wake_far(_player_id: String, _info: Dictionary) -> void:
	pass


## The friend met through this far code before, or "".
func friend_in(_code: String) -> String:
	return ""


## Joins a far link's code a friend made. Returns false when it can't be used.
func join_far(_code: String) -> bool:
	return false


## Reaches the device a friend's code stands for. Once its hello comes back,
## the friend shows up through peer_found with info["code"] true. Returns
## false when the code can't be used (mistyped, or no network).
func join_code(_code: String) -> bool:
	return false


## The link a QR code holds, so a friend without the app plays in their
## browser; "" when this device can't serve the game.
func browser_link() -> String:
	return ""


## Stops everything and lets peers know we're gone.
func close() -> void:
	stop_advertising()
