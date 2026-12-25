class_name XoriaScoreboard
extends RefCounted
## The scoreboard (issue #150): a running tally of wins, losses and draws
## across games, one tally per opponent. Plain data with no nodes. Saved in the
## user folder (browser storage on the web) after every game, and never sent
## anywhere.
##
## Opponents: each computer level (Mirrow included) has its own tally, two
## people sharing this device have one, and each friend nearby has their own,
## found again by their player id. Every tally is counted from this device's
## first seat: the person against the computer or a friend, or Player 1 when
## two people share the device.

signal changed

const DEFAULT_PATH := "user://scoreboard.json"
const FORMAT := "xoria-scoreboard"
const VERSION := 1

## A game's result, from the first seat's side.
enum Outcome { WIN, LOSS, TIE }

## Two people taking turns on this device.
const LOCAL := "local"
const COMPUTER_PREFIX := "computer:"
const FRIEND_PREFIX := "friend:"

## Keys by computer level (XoriaComputerLevels.Level), in the New game order.
const LEVEL_KEYS := ["beginner", "casual", "strong", "expert", "mirrow"]

## The tallies by key. Each is a Dictionary with name, wins, losses, ties,
## streak (wins in a row now), best (the longest run of wins) and seen (which
## game was the last against this opponent, for the order of friends).
var tallies := {}
## Games counted so far, all opponents together. Also orders friends.
var games := 0

## Where save() writes; tests point it elsewhere.
var path := DEFAULT_PATH


static func computer_key(level: int) -> String:
	if level < 0 or level >= LEVEL_KEYS.size():
		return ""
	return COMPUTER_PREFIX + LEVEL_KEYS[level]


static func friend_key(friend_id: String) -> String:
	return FRIEND_PREFIX + friend_id


## Counts one finished game against an opponent, saves and tells listeners.
## name is how the opponent is shown (a friend's latest name is kept).
func record(key: String, name: String, outcome: Outcome) -> void:
	if key.is_empty():
		return
	var t := tally(key)
	t.name = name
	games += 1
	t.seen = games
	match outcome:
		Outcome.WIN:
			t.wins += 1
			t.streak += 1
			t.best = maxi(t.best, t.streak)
		Outcome.LOSS:
			t.losses += 1
			t.streak = 0
		_:
			t.ties += 1
			t.streak = 0
	tallies[key] = t
	save()
	changed.emit()


## The tally against an opponent (all zero when there is none yet). A copy.
func tally(key: String) -> Dictionary:
	if tallies.has(key):
		return (tallies[key] as Dictionary).duplicate()
	return {"name": "", "wins": 0, "losses": 0, "ties": 0, "streak": 0, "best": 0, "seen": 0}


func has_games() -> bool:
	return not tallies.is_empty()


## Every tally, each with its key, in the order a list shows them: the
## computer levels from Beginner to Mirrow, then two people on this device,
## then friends nearby, the most recent first.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lv in LEVEL_KEYS.size():
		var k := computer_key(lv)
		if tallies.has(k):
			out.append(_entry(k))
	if tallies.has(LOCAL):
		out.append(_entry(LOCAL))
	var friends: Array[Dictionary] = []
	for k in tallies:
		if str(k).begins_with(FRIEND_PREFIX):
			friends.append(_entry(k))
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.seen > b.seen)
	out.append_array(friends)
	return out


func _entry(key: String) -> Dictionary:
	var e := tally(key)
	e.key = key
	return e


## Clears every tally and deletes the saved file.
func reset() -> void:
	tallies.clear()
	games = 0
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	changed.emit()


func to_dict() -> Dictionary:
	return {"format": FORMAT, "version": VERSION, "games": games, "tallies": tallies.duplicate(true)}


func save() -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	return OK


## Loads the scoreboard from a file. A missing or broken file gives an empty
## scoreboard; a broken tally is left out.
static func load_from(p: String = DEFAULT_PATH) -> XoriaScoreboard:
	var s := XoriaScoreboard.new()
	s.path = p
	if not FileAccess.file_exists(p):
		return s
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK:
		return s
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY or data.get("format") != FORMAT \
			or int(data.get("version", 0)) != VERSION:
		return s
	var list: Variant = data.get("tallies", {})
	if typeof(list) != TYPE_DICTIONARY:
		return s
	for k in list:
		var t: Variant = _clean_tally(list[k])
		if typeof(k) == TYPE_STRING and _key_ok(k) and t != null:
			# A level is shown by its name today, whatever it was called when
			# the game was counted.
			if k.begins_with(COMPUTER_PREFIX):
				var level := LEVEL_KEYS.find(k.trim_prefix(COMPUTER_PREFIX))
				t.name = XoriaComputerLevels.character_name(level as XoriaComputerLevels.Level)
			s.tallies[k] = t
	var most := 0
	for k in s.tallies:
		most = maxi(most, s.tallies[k].seen)
	s.games = maxi(int(_number(data.get("games", 0))), most)
	return s


static func _key_ok(key: String) -> bool:
	if key == LOCAL:
		return true
	if key.begins_with(COMPUTER_PREFIX):
		return key.trim_prefix(COMPUTER_PREFIX) in LEVEL_KEYS
	return key.begins_with(FRIEND_PREFIX) and key.length() > FRIEND_PREFIX.length()


static func _clean_tally(v: Variant) -> Variant:
	if typeof(v) != TYPE_DICTIONARY:
		return null
	var t := {"name": XoriaPlayerNames.clean(str(v.get("name", "")))}
	for k in ["wins", "losses", "ties", "streak", "best", "seen"]:
		t[k] = maxi(0, int(_number(v.get(k, 0))))
	t.best = maxi(t.best, t.streak)
	return t


static func _number(v: Variant) -> float:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v)
	return 0.0
