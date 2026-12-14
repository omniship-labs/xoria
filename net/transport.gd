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


## Delivers what has arrived since the last call, as signals.
func poll() -> void:
	pass


## Stops everything and lets peers know we're gone.
func close() -> void:
	stop_advertising()
