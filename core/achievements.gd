class_name XoriaAchievements
extends RefCounted
## Achievements and stats (issue #330): what this device's player has earned,
## and their win rates by kind of opponent. Plain data with no nodes, fed one
## finished game at a time by the game. Saved in the user folder (browser
## storage on the web) after every game and never sent anywhere; store
## reporters in game/ pass unlocks and scores on to Game Center or Google Play
## Games when the player is signed in there.
##
## Every game is seen from this device's first seat, as on the scoreboard: the
## person against the computer or a friend, or Player 1 when two people share
## the device. Opponents use the scoreboard's keys (XoriaScoreboard.LOCAL,
## computer_key(), friend_key()), so the game hands both the same key. Unlike
## the scoreboard, achievements and stats have no Reset: an achievement once
## earned stays earned.
##
## Decision (17 Dec): one shared module on every platform, fed by game over;
## the list below is the draft in Feature specs 13b and waits for review.

## A new achievement was earned (once per achievement, ever).
signal unlocked(id: String)
signal changed

const DEFAULT_PATH := "user://achievements.json"
const FORMAT := "xoria-achievements"
const VERSION := 1

const R = preload("res://core/rules.gd")
const Outcome = XoriaScoreboard.Outcome

## Kinds of opponent for win rates: two people on this device, friends close
## by, friends far away, then one per computer level (XoriaScoreboard's level
## keys, "beginner" to "mirrow").
const LOCAL := "local"
const NEARBY := "nearby"
const ONLINE := "online"
## Friends close by and far away together, as the Achievements screen shows
## them. Not stored: the sum of NEARBY and ONLINE.
const FRIENDS := "friends"

## Games before a win rate goes on a leaderboard, so one lucky win can't top
## it.
const RATE_MIN_GAMES := 10
## Different friends for "Ten friends".
const FRIENDS_GOAL := 10

## The achievements, in the order the Achievements screen lists them. Each has
## an id (also the store id's suffix), a title, what earns it, whether it stays
## hidden until earned, and a goal when it shows progress (n of goal).
const LIST: Array[Dictionary] = [
	{"id": "first_win", "title": "First win", "text": "Win a game.", "hidden": false, "goal": 0},
	{"id": "win_online", "title": "Far and away", "text": "Win a game against a friend online.",
		"hidden": false, "goal": 0},
	{"id": "every_land", "title": "All nine lands", "text": "Win each of the nine lands at least once.",
		"hidden": false, "goal": 9},
	{"id": "beat_beginner", "title": "Wisp away", "text": "Win against Wisp, the Beginner computer.",
		"hidden": false, "goal": 0},
	{"id": "beat_casual", "title": "Through the mist", "text": "Win against Mist, the Casual computer.",
		"hidden": false, "goal": 0},
	{"id": "beat_strong", "title": "Head in the clouds", "text": "Win against Nimbus, the Strong computer.",
		"hidden": false, "goal": 0},
	{"id": "beat_expert", "title": "Stormbreaker", "text": "Win against Thunderhead, the Impossible computer.",
		"hidden": false, "goal": 0},
	{"id": "beat_mirrow", "title": "Beat Mirrow", "text": "Win against Mirrow.", "hidden": false, "goal": 0},
	{"id": "clean_sweep", "title": "Not a single land", "text": "Win a game without losing a land.",
		"hidden": false, "goal": 0},
	{"id": "all_lands", "title": "The whole world", "text": "Win all nine lands in one game.",
		"hidden": false, "goal": 0},
	{"id": "no_land", "title": "Empty-handed", "text": "Finish a game without winning a land.",
		"hidden": false, "goal": 0},
	{"id": "ten_friends", "title": "Ten friends", "text": "Play 10 different friends.",
		"hidden": false, "goal": FRIENDS_GOAL},
	{"id": "full_tie", "title": "Nobody's land", "text": "End a game in a tie.", "hidden": false, "goal": 0},
	{"id": "tie_expert", "title": "Weathering the storm", "text": "End a game in a tie with Thunderhead, the Impossible computer.",
		"hidden": false, "goal": 0},
	{"id": "humble_pie", "title": "Humble pie", "text": "Lose to Wisp, the Beginner computer.",
		"hidden": true, "goal": 0},
]

## When each achievement was earned: id -> Unix time in seconds.
var earned := {}
## Wins, losses and ties by kind of opponent: kind -> {wins, losses, ties}.
var stats := {}
## Lands won at least once, as a 9-bit pattern.
var lands_won := 0
## Friends played, by player id (only the ids, for "Ten friends").
var friends := {}
## Fewest moves in a game won, by computer level key ("expert": 31).
var fewest_moves := {}
## Wins this week for the weekly boards: {week, online_wins, wins_expert}.
var week_wins := {}
## Tests set this to pretend it is another time (Unix seconds); -1 is now.
var fake_now := -1

## Where save() writes; tests point it elsewhere.
var path := DEFAULT_PATH


## Game Center's weekly boards restart every 7 days from Monday 21 December
## 2026, 00:00 in GMT-8 (08:00 UTC): their start date in App Store Connect.
const WEEK_START := 1797840000
const WEEK_SECONDS := 604800


## Which week a time (Unix seconds) falls in, counted from WEEK_START.
static func week_number(unix: int) -> int:
	return floori(float(unix - WEEK_START) / WEEK_SECONDS)


func _now() -> int:
	return fake_now if fake_now >= 0 else int(Time.get_unix_time_from_system())


## Starts a fresh week count when the week has changed.
func _roll_week() -> void:
	var w := week_number(_now())
	if int(week_wins.get("week", -999999)) != w:
		week_wins = {"week": w}


func _bump_week(board: String) -> void:
	_roll_week()
	week_wins[board] = int(week_wins.get(board, 0)) + 1


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for a in LIST:
		out.append(a.id)
	return out


static func info(id: String) -> Dictionary:
	for a in LIST:
		if a.id == id:
			return a
	return {}


## The kind of opponent for a scoreboard key, or "" for an unknown key.
## online picks between friends close by and far away.
static func kind_of(key: String, online: bool = false) -> String:
	if key == XoriaScoreboard.LOCAL:
		return LOCAL
	if key.begins_with(XoriaScoreboard.COMPUTER_PREFIX):
		var lv := key.trim_prefix(XoriaScoreboard.COMPUTER_PREFIX)
		return lv if lv in XoriaScoreboard.LEVEL_KEYS else ""
	if key.begins_with(XoriaScoreboard.FRIEND_PREFIX) and key.length() > XoriaScoreboard.FRIEND_PREFIX.length():
		return ONLINE if online else NEARBY
	return ""


## Counts one finished game: key is the scoreboard key of the opponent, board
## the final position, my_mark the mark of this device's first seat at the end
## (after any swap), online whether a friend game went through the relay.
## Saves, then returns the achievements earned by this game, in list order
## (each also sent once through unlocked).
func record_game(key: String, board: XoriaBoard, my_mark: int, online: bool = false) -> PackedStringArray:
	var kind := kind_of(key, online)
	if kind.is_empty() or board == null or not board.is_over():
		return PackedStringArray()
	var outcome := Outcome.TIE
	if board.winner != R.TIED:
		outcome = Outcome.WIN if board.winner == my_mark else Outcome.LOSS
	var s := stat(kind)
	match outcome:
		Outcome.WIN:
			s.wins += 1
		Outcome.LOSS:
			s.losses += 1
		_:
			s.ties += 1
	stats[kind] = s
	if outcome == Outcome.WIN and kind == ONLINE:
		_bump_week("online_wins")
	if outcome == Outcome.WIN and kind == "expert":
		_bump_week("wins_expert")
	lands_won |= board.lands_won_by(my_mark)
	if kind == NEARBY or kind == ONLINE:
		friends[key.trim_prefix(XoriaScoreboard.FRIEND_PREFIX)] = true
	var won := outcome == Outcome.WIN
	if won and kind in XoriaScoreboard.LEVEL_KEYS:
		var n := board.moves.size()
		if not fewest_moves.has(kind) or n < int(fewest_moves[kind]):
			fewest_moves[kind] = n
	var other := R.other(my_mark)
	var new := PackedStringArray()
	var checks := {
		"first_win": won,
		# Any online game counts, however the friend was reached (Decision, 18 Dec).
		"win_online": won and (kind == ONLINE or kind == NEARBY),
		"every_land": lands_won == 0x1FF,
		"beat_beginner": won and kind == "beginner",
		"beat_casual": won and kind == "casual",
		"beat_strong": won and kind == "strong",
		"beat_expert": won and kind == "expert",
		"beat_mirrow": won and kind == "mirrow",
		"clean_sweep": won and board.lands_won_by(other) == 0,
		"all_lands": board.lands_won_by(my_mark) == 0x1FF,
		"no_land": board.lands_won_by(my_mark) == 0,
		"ten_friends": friends.size() >= FRIENDS_GOAL,
		"full_tie": outcome == Outcome.TIE,
		"tie_expert": outcome == Outcome.TIE and kind == "expert",
		"humble_pie": outcome == Outcome.LOSS and kind == "beginner",
	}
	var now := int(Time.get_unix_time_from_system())
	for id in ids():
		if checks.get(id, false) and not earned.has(id):
			earned[id] = now
			new.append(id)
	save()
	changed.emit()
	for id in new:
		unlocked.emit(id)
	return new


func is_earned(id: String) -> bool:
	return earned.has(id)


## How far along an achievement with a goal is (0 for one without).
func progress(id: String) -> int:
	match id:
		"every_land":
			var n := 0
			for land in 9:
				if lands_won & (1 << land):
					n += 1
			return n
		"ten_friends":
			return mini(friends.size(), FRIENDS_GOAL)
	return 0


## Wins, losses and ties against a kind of opponent (FRIENDS adds close by and
## far away). A copy, all zero when there are none.
func stat(kind: String) -> Dictionary:
	if kind == FRIENDS:
		var a := stat(NEARBY)
		var b := stat(ONLINE)
		return {"wins": a.wins + b.wins, "losses": a.losses + b.losses, "ties": a.ties + b.ties}
	if stats.has(kind):
		return (stats[kind] as Dictionary).duplicate()
	return {"wins": 0, "losses": 0, "ties": 0}


func games_against(kind: String) -> int:
	var s := stat(kind)
	return s.wins + s.losses + s.ties


## Share of games won against a kind of opponent, 0 to 1 (a tie counts as a
## game not won), or -1 before the first game.
func win_rate(kind: String) -> float:
	var n := games_against(kind)
	if n == 0:
		return -1.0
	return float(stat(kind).wins) / n


## The scores leaderboards take, by board name. Win rates join only after
## RATE_MIN_GAMES games; fewest moves only once that level is beaten. Store
## reporters send these on; weekly boards are the stores' own.
func leaderboard_scores() -> Dictionary:
	var out := {"online_wins": stat(ONLINE).wins}
	if games_against(ONLINE) >= RATE_MIN_GAMES:
		out["online_win_rate"] = win_rate(ONLINE)
	for lv in XoriaScoreboard.LEVEL_KEYS:
		if games_against(lv) >= RATE_MIN_GAMES:
			out["win_rate_" + lv] = win_rate(lv)
	if stat("expert").wins > 0:
		out["wins_expert"] = stat("expert").wins
	if int(week_wins.get("week", -999999)) == week_number(_now()):
		for board in ["online_wins", "wins_expert"]:
			if int(week_wins.get(board, 0)) > 0:
				out[board + ".weekly"] = int(week_wins[board])
	for lv in XoriaScoreboard.LEVEL_KEYS:
		if fewest_moves.has(lv):
			out["fewest_moves_" + lv] = int(fewest_moves[lv])
	return out


func to_dict() -> Dictionary:
	return {
		"format": FORMAT, "version": VERSION, "earned": earned.duplicate(),
		"stats": stats.duplicate(true), "lands_won": lands_won, "friends": friends.keys(),
		"fewest_moves": fewest_moves.duplicate(),
		"week_wins": week_wins.duplicate(),
	}


func save() -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	return OK


## Loads from a file. A missing or broken file gives a fresh start; broken
## entries are left out.
static func load_from(p: String = DEFAULT_PATH) -> XoriaAchievements:
	var a := XoriaAchievements.new()
	a.path = p
	if not FileAccess.file_exists(p):
		return a
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK:
		return a
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY or data.get("format") != FORMAT \
			or int(data.get("version", 0)) != VERSION:
		return a
	var known := ids()
	var e: Variant = data.get("earned", {})
	if typeof(e) == TYPE_DICTIONARY:
		for id in e:
			if typeof(id) == TYPE_STRING and id in known and _is_number(e[id]):
				a.earned[id] = maxi(0, int(e[id]))
	var kinds := [LOCAL, NEARBY, ONLINE] + XoriaScoreboard.LEVEL_KEYS
	var st: Variant = data.get("stats", {})
	if typeof(st) == TYPE_DICTIONARY:
		for k in st:
			if k in kinds and typeof(st[k]) == TYPE_DICTIONARY:
				var s := {}
				for f in ["wins", "losses", "ties"]:
					var v: Variant = st[k].get(f, 0)
					s[f] = maxi(0, int(v)) if _is_number(v) else 0
				a.stats[k] = s
	if _is_number(data.get("lands_won", 0)):
		a.lands_won = int(data.get("lands_won", 0)) & 0x1FF
	var fr: Variant = data.get("friends", [])
	if typeof(fr) == TYPE_ARRAY:
		for id in fr:
			if typeof(id) == TYPE_STRING and not id.is_empty():
				a.friends[id] = true
	var ww: Variant = data.get("week_wins", {})
	if typeof(ww) == TYPE_DICTIONARY and _is_number(ww.get("week")):
		a.week_wins = {"week": int(ww["week"])}
		for k in ["online_wins", "wins_expert"]:
			if _is_number(ww.get(k)) and int(ww[k]) > 0:
				a.week_wins[k] = int(ww[k])
	var fm: Variant = data.get("fewest_moves", {})
	if typeof(fm) == TYPE_DICTIONARY:
		for k in fm:
			if k in XoriaScoreboard.LEVEL_KEYS and _is_number(fm[k]) and int(fm[k]) > 0:
				a.fewest_moves[k] = int(fm[k])
	return a


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
