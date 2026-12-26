class_name XoriaAchievements
extends RefCounted
## Achievements and stats (issue #330): what this device's player has earned,
## and their win rates by kind of opponent. Plain data with no nodes, fed one
## finished game at a time by the game, and by walks in Explore (add_walk). Saved in the user folder (browser
## storage on the web) after every change and never sent anywhere; store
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

## What walking about in Explore is remembered by (add_walk): each is a set of
## numbers, with how many there are. Lands walked in; lands swum in; kinds of
## tree climbed to the top (XoriaWalkDeeds.TREES); stretches of the island's
## edge walked, RIM_PART of them to each part that "Round the rim" counts.
const WALK_SETS := {"lands": 9, "swum": 9, "trees": 7, "rim": 40}
const RIM_PART := 5
## The lands with water deep enough to swim in: all but the pine wood and the
## rust wastes.
const SWIM_LANDS: Array[int] = [1, 2, 4, 5, 6, 7, 8]

## The achievements, in the order the Achievements screen lists them. Each has
## an id (also the store id's suffix), a title, what earns it, whether it stays
## hidden until earned, and a goal when it shows progress (n of goal). Those
## earned on walks in Explore rather than in games are marked walk.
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
	{"id": "first_steps", "title": "First steps", "text": "Go for a walk in Explore.",
		"walk": true, "hidden": false, "goal": 0},
	{"id": "wanderer", "title": "Wanderer", "text": "Walk in all nine lands.", "walk": true, "hidden": false, "goal": 9},
	{"id": "top_of_world", "title": "Top of the world", "text": "Stand on the highest snowy peak.",
		"walk": true, "hidden": false, "goal": 0},
	{"id": "old_pine", "title": "Treetop view", "text": "Climb to the top of the Old Pine.",
		"walk": true, "hidden": false, "goal": 0},
	{"id": "every_tree", "title": "Up a tree in every wood", "text": "Climb to the top of every kind of tree.",
		"walk": true, "hidden": false, "goal": 7},
	{"id": "swim_lands", "title": "In at the deep end", "text": "Swim in every land that has water.",
		"walk": true, "hidden": false, "goal": 7},
	{"id": "round_rim", "title": "Round the rim", "text": "Walk all the way round the island's edge.",
		"walk": true, "hidden": false, "goal": 8},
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
## What has been done on walks in Explore: a bit for each of a set's numbers,
## by the set's name (WALK_SETS).
var walks := {}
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
## Google Play Games' weeks start on Sunday at 00:00 in UTC-7 (07:00 UTC), and
## that can't be changed.
const GOOGLE_WEEK_START := 1797750000

## When this device's store starts its weeks: WEEK_START, or GOOGLE_WEEK_START
## where Google Play Games keeps the boards (XoriaPlayGamesReports sets it).
var week_start := WEEK_START


## Which week a time (Unix seconds) falls in, counted from week_start.
func week_number(unix: int) -> int:
	return floori(float(unix - week_start) / WEEK_SECONDS)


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


## Remembers one of the things done on walks in Explore: set is one of
## WALK_SETS, which its number. Saves and tells only when it is new, so it can
## be called on every frame.
func add_walk(walk_set: String, which: int) -> void:
	if which < 0 or which >= int(WALK_SETS.get(walk_set, 0)):
		return
	var before: int = walks.get(walk_set, 0)
	if before & (1 << which):
		return
	walks[walk_set] = before | (1 << which)
	var new := PackedStringArray()
	for id: String in ["wanderer", "every_tree", "swim_lands", "round_rim"]:
		if not earned.has(id) and progress(id) >= int(info(id).goal):
			new.append(id)
	_earn(new)


## Earns an achievement that needs nothing counted. Does nothing the next time.
func earn(id: String) -> void:
	if not earned.has(id) and not info(id).is_empty():
		_earn([id])


func _earn(new: PackedStringArray) -> void:
	for id in new:
		earned[id] = int(Time.get_unix_time_from_system())
	save()
	changed.emit()
	for id in new:
		unlocked.emit(id)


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
		"wanderer":
			return _done("lands", range(9))
		"every_tree":
			return _done("trees", range(WALK_SETS.trees))
		"swim_lands":
			return _done("swum", SWIM_LANDS)
		"round_rim":
			var parts := 0
			for part in int(WALK_SETS.rim) / RIM_PART:
				if _done("rim", range(part * RIM_PART, (part + 1) * RIM_PART)) == RIM_PART:
					parts += 1
			return parts
	return 0


## How many of these numbers of a walk set have been done.
func _done(walk_set: String, numbers: Array) -> int:
	var bits: int = walks.get(walk_set, 0)
	return numbers.filter(func(i: int) -> bool: return bits & (1 << i) != 0).size()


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
		"week_wins": week_wins.duplicate(), "walks": walks.duplicate(),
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
	var wk: Variant = data.get("walks", {})
	if typeof(wk) == TYPE_DICTIONARY:
		for k: String in WALK_SETS:
			if _is_number(wk.get(k)):
				a.walks[k] = int(wk[k]) & ((1 << int(WALK_SETS[k])) - 1)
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
