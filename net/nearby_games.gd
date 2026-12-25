class_name XoriaNearbyGames
extends RefCounted
## The nearby games in progress on this device (Technical design, Nearby play,
## Games). Each is kept under its game id with the friend's player id and name,
## this side's mark and the game record, so several can wait at once and any
## of them picks up from the same move when the friend is back. Saved to the
## user folder after every change.

const DEFAULT_PATH := "user://nearby_games.json"
const FORMAT := "xoria-nearby-games"
const VERSION := 1

var path := DEFAULT_PATH
## game id -> {"friend": id, "name": friend's name, "mark": my mark,
## "record": record dict, "updated": unix time}
var _games := {}


static func load_from(p: String = DEFAULT_PATH) -> XoriaNearbyGames:
	var g := XoriaNearbyGames.new()
	g.path = p
	if not FileAccess.file_exists(p):
		return g
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK:
		return g
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY or data.get("format") != FORMAT:
		return g
	var games: Variant = data.get("games", {})
	if typeof(games) != TYPE_DICTIONARY:
		return g
	for id in games:
		var e: Variant = games[id]
		if _entry_ok(e):
			g._games[str(id)] = e
	return g


static func _entry_ok(e: Variant) -> bool:
	if typeof(e) != TYPE_DICTIONARY:
		return false
	if typeof(e.get("friend")) != TYPE_STRING or typeof(e.get("name")) != TYPE_STRING:
		return false
	if not (typeof(e.get("mark")) in [TYPE_INT, TYPE_FLOAT]) or not int(e["mark"]) in [1, 2]:
		return false
	return XoriaRecord.from_dict(e.get("record")) != null


func save() -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"format": FORMAT, "version": VERSION, "games": _games}))
	f.close()
	return OK


## Keeps a game, or updates it. Finished games are dropped instead.
func keep(game_id: String, friend_id: String, friend_name: String, my_mark: int,
		record: XoriaRecord) -> void:
	if record.board().is_over():
		remove(game_id)
		return
	_games[game_id] = {"friend": friend_id, "name": friend_name, "mark": my_mark,
		"record": record.to_dict(), "updated": Time.get_unix_time_from_system(),
		"heard": mini(_number(game_id, "heard"), record.move_count())}
	save()


func _number(game_id: String, key: String) -> int:
	var v: Variant = _games.get(game_id, {}).get(key, 0)
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0


## The friend is known to have this many of the game's moves.
func heard(game_id: String, moves: int) -> void:
	if has(game_id) and moves > _number(game_id, "heard"):
		_games[game_id]["heard"] = moves
		save()


## True while the friend may have missed this side's last move: it was sent
## but nothing says it arrived.
func may_have_missed(game_id: String) -> bool:
	if not has(game_id) or is_my_turn(game_id):
		return false
	return _number(game_id, "heard") < record(game_id).move_count()


## The friend ended the game while its board was closed here: their last
## message waits, so the player sees the end when they open it.
func keep_ending(game_id: String, msg: Dictionary) -> void:
	if has(game_id):
		_games[game_id]["ending"] = msg.duplicate(true)
		_games[game_id]["updated"] = Time.get_unix_time_from_system()
		save()


## The message that ended the game, or {} while it goes on.
func ending(game_id: String) -> Dictionary:
	var e: Variant = _games.get(game_id, {}).get("ending", {})
	return e if XoriaNetMessages.validate(e) else {}


## Keeps a match as it stands.
func keep_match(m: XoriaNearbyMatch, friend_name: String) -> void:
	keep(m.game_id, m.friend_id, friend_name, m.my_mark, m.record)


func remove(game_id: String) -> void:
	if _games.erase(game_id):
		save()


## When the game was last played or saved (unix time), or 0 if unknown.
func last_played(game_id: String) -> float:
	if not _games.has(game_id):
		return 0.0
	return float(_games[game_id].get("updated", 0.0))


func has(game_id: String) -> bool:
	return _games.has(game_id)


func record(game_id: String) -> XoriaRecord:
	return XoriaRecord.from_dict(_games[game_id]["record"]) if has(game_id) else null


func friend_of(game_id: String) -> String:
	return _games[game_id]["friend"] if has(game_id) else ""


func friend_name(game_id: String) -> String:
	return _games[game_id]["name"] if has(game_id) else ""


func my_mark(game_id: String) -> int:
	return int(_games[game_id]["mark"]) if has(game_id) else 0


## True when the saved game waits on this side's move.
func is_my_turn(game_id: String) -> bool:
	var r := record(game_id)
	return r != null and r.board().to_move == my_mark(game_id)


## The friend's name changed (they renamed themselves); shown from now on.
func rename_friend(friend_id: String, new_name: String) -> void:
	var changed := false
	for id in _games:
		if _games[id]["friend"] == friend_id and _games[id]["name"] != new_name:
			_games[id]["name"] = new_name
			changed = true
	if changed:
		save()


## Game ids, most recently played first.
func ids() -> PackedStringArray:
	var list := _games.keys()
	list.sort_custom(func(a: String, b: String) -> bool:
		return float(_games[a]["updated"]) > float(_games[b]["updated"]))
	return PackedStringArray(list)


## The games with one friend, most recent first.
func ids_with(friend_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id in ids():
		if _games[id]["friend"] == friend_id:
			out.append(id)
	return out


func size() -> int:
	return _games.size()
