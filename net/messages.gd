class_name XoriaNetMessages
extends RefCounted
## The nearby play messages (Technical design, Nearby play). A message is a
## plain Dictionary with a type under "t", so every transport can carry it as
## JSON. validate() checks the shape of anything that arrives before the game
## looks at it, so a bad message can't break a game.

## Bumped when the messages change in a way older apps can't read.
const PROTOCOL := 1

const HELLO := "hello"
const INVITE := "invite"
const ACCEPT := "accept"
const DECLINE := "decline"
const MOVE := "move"
const ACK := "ack"
const RESIGN := "resign"
const REMATCH := "rematch"
const PING := "ping"
const ROOM := "room"

## The longest player name a message may carry.
const MAX_NAME := 24


## Who I am: sent when two devices first meet, and advertised while A friend
## nearby is open.
static func hello(player_id: String, player_name: String, starts: int = -1) -> Dictionary:
	var msg := {"t": HELLO, "protocol": PROTOCOL, "id": player_id, "name": player_name}
	# Who starts a game the friend asks for: 0 the sender, 1 the friend. Left
	# out for a coin toss; older games ignore it.
	if starts in [0, 1]:
		msg["starts"] = starts
	return msg


## Asks a friend to play. A new game sends an empty record; picking up a saved
## game sends the record so far, which the friend checks move by move.
## inviter_mark is the inviter's mark (XoriaRules.CROSS or RING).
static func invite(game_id: String, toggles: Dictionary, inviter_mark: int,
		record: Dictionary = {}) -> Dictionary:
	return {"t": INVITE, "game": game_id, "toggles": toggles.duplicate(),
		"mark": inviter_mark, "record": record.duplicate(true)}


## early_draw says this side plays the game's early draw. An app from before
## early draw never says so, and then the host plays without it (see
## XoriaNearbyMatch), so both boards always end together.
static func accept(game_id: String, early_draw: bool = false) -> Dictionary:
	var msg := {"t": ACCEPT, "game": game_id}
	if early_draw:
		msg["early_draw"] = true
	return msg


## Later on the banner, or the game is gone on this device.
static func decline(game_id: String) -> Dictionary:
	return {"t": DECLINE, "game": game_id}


## n is how many moves came before this one, so both sides agree on the order.
static func move(game_id: String, n: int, field_move: int) -> Dictionary:
	return {"t": MOVE, "game": game_id, "n": n, "move": field_move}


## The host's answer to a move. ok false carries the host's record so the
## other side can put its board right.
static func ack(game_id: String, n: int, ok: bool, record: Dictionary = {}) -> Dictionary:
	return {"t": ACK, "game": game_id, "n": n, "ok": ok, "record": record.duplicate(true)}


static func resign(game_id: String) -> Dictionary:
	return {"t": RESIGN, "game": game_id}


static func rematch(game_id: String, new_game_id: String) -> Dictionary:
	return {"t": REMATCH, "game": game_id, "new": new_game_id}


## Where to keep playing this game if the two devices lose each other: a
## code for the relay, so a game that began close by can go on far away.
static func room(game_id: String, code: String) -> Dictionary:
	return {"t": ROOM, "game": game_id, "code": code}


## A friend close by asks to play: game is a saved game to pick up, or empty
## for a new one.
static func ping(game_id: String = "") -> Dictionary:
	return {"t": PING, "game": game_id}


## True when msg has a known type and every field that type needs, with the
## right kind of value.
static func validate(msg: Variant) -> bool:
	if typeof(msg) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = msg
	match d.get("t"):
		HELLO:
			return _is_int(d.get("protocol")) and _is_id(d.get("id")) \
				and typeof(d.get("name")) == TYPE_STRING \
				and (d["name"] as String).length() <= MAX_NAME
		INVITE:
			return _is_id(d.get("game")) and typeof(d.get("toggles")) == TYPE_DICTIONARY \
				and _is_int(d.get("mark")) and int(d["mark"]) in [1, 2] \
				and typeof(d.get("record")) == TYPE_DICTIONARY
		ACCEPT, DECLINE, RESIGN:
			return _is_id(d.get("game"))
		MOVE:
			return _is_id(d.get("game")) and _is_int(d.get("n")) and int(d["n"]) >= 0 \
				and _is_int(d.get("move")) and int(d["move"]) >= 0 and int(d["move"]) <= 80
		ACK:
			return _is_id(d.get("game")) and _is_int(d.get("n")) \
				and typeof(d.get("ok")) == TYPE_BOOL \
				and typeof(d.get("record")) == TYPE_DICTIONARY
		REMATCH:
			return _is_id(d.get("game")) and _is_id(d.get("new"))
		PING:
			return typeof(d.get("game")) == TYPE_STRING
		ROOM:
			return _is_id(d.get("game")) and typeof(d.get("code")) == TYPE_STRING \
				and (d["code"] as String).length() <= 16
	return false


## A fresh random id for a player or a game.
static func new_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x" % [rng.randi(), rng.randi()]


static func _is_id(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING and not (v as String).is_empty() and (v as String).length() <= 64


## JSON turns every number into a float, so whole floats count as ints.
static func _is_int(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and float(v) == floorf(v))
