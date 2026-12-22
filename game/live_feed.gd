class_name XoriaLiveFeed
extends RefCounted
## The Live Activity for a game with a friend online (Technical design,
## Widgets and other native surfaces; issue #305). On iPhone and iPad it
## shows the game on the Lock Screen, in the Dynamic Island and in the Watch
## Smart Stack while the app is closed.
##
## One game at a time: the most recently played game in progress with a
## friend reached through the relay. poll() looks every second and, when the
## game changed:
##   - tells the native side to show it (`live`), which starts the activity
##     or updates it, and ends it at the game's end (`live_end`);
##   - after this player's own move, sends the relay the game as the friend
##     sees it (`_state`), which the relay pushes to the friend's activity.
## The native side hands back where Apple reaches the activity
## (`live_token`), which goes to the relay (`_live`) so the friend's moves
## reach it while this app is closed.
##
## State (as server/relay/src/push.ts checks it): cells and lands as in the
## widget snapshot, last (0-80 or -1), sent (0-8 or -1), turn ("x" or "o",
## whose move is next) and winner ("" going on, "x", "o" or "t").

const R = preload("res://core/rules.gd")
## How often poll() looks for a change, in milliseconds.
const EVERY_MS := 1000

var native: XoriaNativeBridge
var relay: XoriaRelayTransport
var games: XoriaNearbyGames
## The game being played now (the lobby's current match), or null. Its board
## shows the last move and the result, even once the saved game is gone.
var current: Callable = func() -> XoriaNearbyMatch: return null
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec

var _next := 0
## The game shown, or "" once none is (or the one shown ended).
var _game := ""
## The game and state last shown, to tell a change.
var _shown := ""
## The friend's view still to send the relay, while its link is down.
var _to_send := {}
var _to_send_friend := ""
## game id -> [move count, whose move] when last looked at.
var _seen := {}
## game id -> [token, sandbox] the native side gave, until the relay has it.
var _tokens := {}


func _init(p_native: XoriaNativeBridge, p_relay: XoriaRelayTransport, p_games: XoriaNearbyGames) -> void:
	native = p_native
	relay = p_relay
	games = p_games
	native.message.connect(_on_message)


## The saved game to show when none is being played: the most recently
## played game in progress with a friend who has a code with this device, or
## "".
func live_game() -> String:
	var best := ""
	var best_at := -1.0
	for id in games.ids():
		var r := games.record(id)
		if r == null or r.board().is_over() or relay.room_of(games.friend_of(id)) == null:
			continue
		var at := games.last_played(id)
		if at > best_at:
			best = id
			best_at = at
	return best


func poll() -> void:
	var now: int = clock.call()
	if now < _next:
		return
	_next = now + EVERY_MS
	_send_tokens()
	if not _to_send.is_empty() and relay.send_state(_to_send_friend, _to_send):
		_to_send = {}
	var id := ""
	var b: XoriaBoard = null
	var winner := R.NONE
	var mine := R.CROSS
	var friend_id := ""
	var m: XoriaNearbyMatch = current.call()
	if m != null and m.record != null and relay.room_of(m.friend_id) != null:
		id = m.game_id
		b = m.board()
		winner = m.winner
		mine = m.my_mark
		friend_id = m.friend_id
	else:
		id = live_game()
		if id.is_empty():
			if not _game.is_empty() and not games.has(_game):
				# The game shown was deleted.
				native.send({"op": "live_end", "game": _game, "now": true})
				_game = ""
			return
		b = games.record(id).board()
		mine = games.my_mark(id)
		friend_id = games.friend_of(id)
	var state := state_of(b, winner)
	_send_move(id, friend_id, b, mine, state)
	if not native.has("live"):
		return
	var key := id + JSON.stringify(state, "", true)
	if key == _shown:
		return
	var sent: bool
	if state.winner != "":
		sent = native.send({"op": "live_end", "game": id, "state": state, "now": false})
	else:
		sent = native.send({"op": "live", "game": id, "friend": games.friend_name(id),
			"mark": "x" if mine == R.CROSS else "o", "state": state})
	if sent:
		_shown = key
		_game = "" if state.winner != "" else id


## After this player's move, the friend's activity shows it: a move that
## left the friend to move. The game's end goes from both sides (the relay
## passes on the first), since either can end it, by a move or by resigning.
func _send_move(id: String, friend_id: String, b: XoriaBoard, mine: int, state: Dictionary) -> void:
	var moves := b.moves.size()
	var ended: bool = state.winner != ""
	var before: Array = _seen.get(id, [-1, false])
	_seen[id] = [moves, ended]
	# The first look (the app just opened) only notes where the game stands.
	if int(before[0]) < 0 or (moves == int(before[0]) and ended == bool(before[1])):
		return
	if not ended and b.to_move == mine:
		return
	_to_send = state
	_to_send_friend = friend_id
	if relay.send_state(_to_send_friend, _to_send):
		_to_send = {}


## The game as a Live Activity shows it.
## winner is the match's, when it ended without the board saying so (a
## resignation).
static func state_of(b: XoriaBoard, p_winner: int = R.NONE) -> Dictionary:
	var moves := b.moves
	var last := -1
	if moves.size() > 0 and moves[moves.size() - 1] >= 0:
		last = moves[moves.size() - 1]
	var winner := ""
	match p_winner if p_winner != R.NONE else b.winner:
		R.CROSS:
			winner = "x"
		R.RING:
			winner = "o"
		R.TIED:
			winner = "t"
	return {
		"cells": XoriaWidgetFeed.cells_text(b),
		"lands": XoriaWidgetFeed.lands_text(b),
		"last": last,
		"sent": -1 if winner != "" or b.sent_to == R.ANY_LAND else b.sent_to,
		"turn": "x" if b.to_move == R.CROSS else "o",
		"winner": winner,
	}


func _on_message(op: String, msg: Dictionary) -> void:
	if op != "live_token":
		return
	var id := str(msg.get("game", ""))
	var token := str(msg.get("token", "")).to_lower()
	if not games.has(id) or not (token.is_empty() or XoriaPushNotes.is_token(token)):
		return
	_tokens[id] = [token, msg.get("sandbox") == true]
	_send_tokens()


func _send_tokens() -> void:
	for id: String in _tokens.keys():
		var t: Array = _tokens[id]
		if relay.set_live(games.friend_of(id), t[0], t[1]):
			_tokens.erase(id)
