class_name XoriaTurnPings
extends RefCounted
## Turn pings (Technical design, Online play, Reminders): when a friend far
## away leaves while a saved game with them waits on their move, this side
## asks the relay to tell them it's their turn. It waits DELAY_MS first, so a
## short drop that picks up again by itself sends nothing, and pings once per
## move. The relay only sends it if the friend turned notifications on.
##
## Call poll() every frame.

## How long a friend has to come back before the ping goes, in milliseconds.
const DELAY_MS := 30000

var relay: XoriaRelayTransport
var games: XoriaNearbyGames
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec

## friend id -> when to ping them
var _due := {}
## game id -> the move count it was pinged at
var _pinged := {}


func _init(p_relay: XoriaRelayTransport, p_games: XoriaNearbyGames) -> void:
	relay = p_relay
	games = p_games
	relay.peer_lost.connect(_on_lost)
	relay.peer_found.connect(func(id: String, _info: Dictionary) -> void: _due.erase(id))


func _on_lost(friend_id: String) -> void:
	if not waiting_on(friend_id).is_empty():
		_due[friend_id] = int(clock.call()) + DELAY_MS


## This player moved: a friend who isn't there is told at once.
func moved(friend_id: String) -> void:
	if relay.room_of(friend_id) != null and not relay.peers().has(friend_id):
		_due[friend_id] = int(clock.call())


## True while a ping to the friend is waiting for its time.
func is_due(friend_id: String) -> bool:
	return _due.has(friend_id)


## The most recent saved game with the friend that waits on their move, or "".
func waiting_on(friend_id: String) -> String:
	for game_id in games.ids_with(friend_id):
		if games.record(game_id) != null and not games.is_my_turn(game_id):
			return game_id
	return ""


func poll() -> void:
	if _due.is_empty():
		return
	var now := int(clock.call())
	for friend_id: String in _due.keys():
		if now < int(_due[friend_id]):
			continue
		_due.erase(friend_id)
		var game_id := waiting_on(friend_id)
		if game_id.is_empty():
			continue
		var record := games.record(game_id)
		var moves := record.move_count()
		if int(_pinged.get(game_id, -1)) == moves:
			continue
		if relay.ping_turn(friend_id, game_id, XoriaLiveFeed.state_of(record.board())):
			_pinged[game_id] = moves
