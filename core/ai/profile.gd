class_name XoriaMirrowProfile
extends RefCounted
## What Mirrow has learned about one player (Technical design, Mirrow's
## profile): plain counts, kept in a small file in the save folder, that never
## leave the device.
##
## - first moves, and the lands chosen when free to play anywhere later on,
## - the lands the player sends their opponent to,
## - the player's usual reply in positions seen before,
## - the last few results, to keep games close.
##
## Plain counts mean it learns from the first game and costs almost nothing.

const R = preload("res://core/rules.gd")
const FORMAT := "xoria-mirrow"
const VERSION := 1
## Where the profile lives. Forget deletes this file.
const DEFAULT_PATH := "user://mirrow_profile.json"

## Games learned before Mirrow is "settled" and fully blended in.
const SETTLED_AFTER := 10
## How often, at most, the search assumes the player's usual reply
## (**Default, to confirm:** 7 times in 10 after 10 games).
const MAX_BLEND := 0.7
## Thinking time for a new profile and once settled (Expert's). **Default, to
## confirm.** 500 ms plays about level with Strong: 18 won, 13 lost, 9 drawn
## against Strong at 300 ms over 40 seeded games (250 ms lost 10 to 22).
const NEW_BUDGET_MS := 500
const SETTLED_BUDGET_MS := 1500
## How many recent results keep the game close.
const RECENT := 10

var games_learned: int = 0
## Counts keyed by move or land number.
var first_moves := {}
var free_lands := {}
var sent_lands := {}
## Position hash -> {move: count}.
var replies := {}
## Recent results from the player's side: 1 won, 0 drew, -1 lost. Newest last.
var recent_results: Array[int] = []


## Learns from one finished game. player_side is the side the player played
## (R.CROSS or R.RING). Returns false, and learns nothing, when the game isn't
## finished.
func learn(record: XoriaRecord, player_side: int) -> bool:
	var final := record.board()
	if not final.is_over():
		return false
	var state := XoriaAIState.from_board(XoriaBoard.new_game(record.toggles))
	var played_first := false
	var moves := record.moves()
	for i in moves.size():
		var mv := moves[i]
		# After a swap of sides, the first mark was played by whoever now
		# plays ring.
		var mine := state.to_move == player_side
		if i == 0 and final.swapped:
			mine = not mine
		if mine:
			if not played_first:
				_bump(first_moves, mv)
			elif state.sent_to == R.ANY_LAND:
				_bump(free_lands, mv / 9)
			played_first = true
			_bump(sent_lands, mv % 9)
			var h := position_hash(state)
			if not replies.has(h):
				replies[h] = {}
			_bump(replies[h], mv)
		state.make(mv)
	games_learned += 1
	if final.winner == R.TIED:
		recent_results.append(0)
	else:
		recent_results.append(1 if final.winner == player_side else -1)
	while recent_results.size() > RECENT:
		recent_results.pop_front()
	return true


## The player's usual reply in this position, or -1 when it hasn't been seen
## (or the usual reply isn't legal there).
func usual_reply(state: XoriaAIState) -> int:
	var seen: Variant = replies.get(position_hash(state))
	if seen == null:
		return -1
	var best := -1
	var most := 0
	for mv in seen:
		if seen[mv] > most and state.is_legal(mv):
			most = seen[mv]
			best = mv
	return best


## The land the player most often picks when free to play anywhere, or -1.
func favourite_free_land() -> int:
	return _most(free_lands)


## How often the search should assume the usual reply: from never with a new
## profile to MAX_BLEND once settled.
func blend() -> float:
	return MAX_BLEND * minf(games_learned, SETTLED_AFTER) / SETTLED_AFTER


## Mirrow's thinking time: grows from about Strong's level to Expert's as it
## learns, then keeps games close: longer when the player wins often, shorter
## when they lose often.
func budget_ms() -> int:
	var t := float(mini(games_learned, SETTLED_AFTER)) / SETTLED_AFTER
	var base := lerpf(NEW_BUDGET_MS, SETTLED_BUDGET_MS, t)
	return int(base * closeness())


## 0.75 when the player lost every recent game, 1.25 when they won them all.
func closeness() -> float:
	if recent_results.is_empty():
		return 1.0
	var sum := 0
	for r in recent_results:
		sum += r
	return 1.0 + 0.25 * float(sum) / recent_results.size()


## new (nothing learned yet), learning, or settled.
func stage() -> String:
	if games_learned == 0:
		return "new"
	if games_learned < SETTLED_AFTER:
		return "learning"
	return "settled"


## A number naming the position for the profile: the marks, where the player
## is sent and whose turn it is.
static func position_hash(state: XoriaAIState) -> int:
	var h := 1469598103934665603
	for land in 9:
		h = (h ^ (state.cross[land] | (state.ring[land] << 9))) * 1099511628211
	h = (h ^ (state.sent_to + 2)) * 1099511628211
	h = (h ^ state.to_move) * 1099511628211
	return h


func to_dict() -> Dictionary:
	var rep := {}
	for h in replies:
		rep[str(h)] = _str_keys(replies[h])
	return {
		"format": FORMAT,
		"version": VERSION,
		"games_learned": games_learned,
		"first_moves": _str_keys(first_moves),
		"free_lands": _str_keys(free_lands),
		"sent_lands": _str_keys(sent_lands),
		"replies": rep,
		"recent_results": recent_results.duplicate(),
	}


## Builds a profile from saved data. A missing or broken file gives a new one.
static func from_dict(data: Variant) -> XoriaMirrowProfile:
	var p := XoriaMirrowProfile.new()
	if typeof(data) != TYPE_DICTIONARY or data.get("format") != FORMAT:
		return p
	if int(data.get("version", 0)) != VERSION:
		return p
	p.games_learned = int(data.get("games_learned", 0))
	p.first_moves = _int_keys(data.get("first_moves", {}))
	p.free_lands = _int_keys(data.get("free_lands", {}))
	p.sent_lands = _int_keys(data.get("sent_lands", {}))
	var rep: Variant = data.get("replies", {})
	if typeof(rep) == TYPE_DICTIONARY:
		for h in rep:
			p.replies[int(h)] = _int_keys(rep[h])
	var res: Variant = data.get("recent_results", [])
	if typeof(res) == TYPE_ARRAY:
		for r in res:
			p.recent_results.append(clampi(int(r), -1, 1))
	return p


func save(path: String = DEFAULT_PATH) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	return OK


static func load_from(path: String = DEFAULT_PATH) -> XoriaMirrowProfile:
	if not FileAccess.file_exists(path):
		return XoriaMirrowProfile.new()
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return XoriaMirrowProfile.new()
	return from_dict(json.data)


## Deletes the saved profile. Takes effect from the next game.
static func forget(path: String = DEFAULT_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func _bump(counts: Dictionary, key: int) -> void:
	counts[key] = counts.get(key, 0) + 1


static func _most(counts: Dictionary) -> int:
	var best := -1
	var most := 0
	for k in counts:
		if counts[k] > most:
			most = counts[k]
			best = k
	return best


static func _str_keys(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = d[k]
	return out


static func _int_keys(d: Variant) -> Dictionary:
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for k in d:
		out[int(k)] = int(d[k])
	return out
