class_name XoriaWidgetFeed
extends RefCounted
## What the Home and Lock Screen widgets show (Technical design, Widgets and
## other native surfaces; issue #298). Widgets never run the game: on iPhone
## and iPad the native code keeps the last snapshot this sends in the App
## Group the app shares with its widget extension, and the widgets draw it.
##
## The snapshot holds the games with friends that are in progress (those
## waiting on this player first) and the player's stats. poll() rebuilds it
## every few seconds and sends it only when something changed, so no game
## code has to remember to tell the widgets.
##
## Snapshot (format xoria-widgets, version 1):
##   updated   Unix time it was made
##   games     up to MAX_GAMES, waiting on this player first, then the most
##             recently played. Each: id, friend (name), mark (this player's,
##             1 cross or 2 ring), my_turn, cells (81 characters, land by land
##             and field by field, "." empty, "x" cross, "o" ring), lands (9
##             characters for who holds each land, "." open, "x", "o", "t" a
##             tie), last (the last move, 0-80, or -1), sent_to (the land the
##             next move must go to, or -1 for anywhere), updated.
##   waiting   how many games wait on this player (all of them, not only
##             those listed)
##   stats     wins, losses, ties (against the computer and friends; two
##             people sharing the device don't count), lands (lands won
##             at least once, 0-9), achievements (earned) and achievements_of
##             (how many there are)

const FORMAT := "xoria-widgets"
const VERSION := 1
const MAX_GAMES := 4
## How often poll() looks for a change, in milliseconds.
const EVERY_MS := 3000
const R = preload("res://core/rules.gd")

var native: XoriaNativeBridge
## Where the games in progress come from; null until play with friends is set
## up.
var games: XoriaNearbyGames
var achievements: XoriaAchievements
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec
## Unix time now. Tests swap in their own.
var unix_now: Callable = func() -> float: return Time.get_unix_time_from_system()

var _next := 0
## The last snapshot sent, without its time, to tell a change.
var _sent := ""


func _init(p_native: XoriaNativeBridge, p_achievements: XoriaAchievements = null,
		p_games: XoriaNearbyGames = null) -> void:
	native = p_native
	achievements = p_achievements
	games = p_games


## Sends the snapshot when the widgets can show it and it changed. Cheap to
## call every frame.
func poll() -> void:
	var now: int = clock.call()
	if now < _next:
		return
	_next = now + EVERY_MS
	if not native.has("widgets"):
		return
	var snap := snapshot(games, achievements, unix_now.call())
	var body := snap.duplicate()
	body.erase("updated")
	var key := JSON.stringify(body, "", true)
	if key == _sent:
		return
	if native.send({"op": "widgets", "snapshot": snap}):
		_sent = key


## Looks right now: the player is leaving the game, and a move made in the
## last few seconds must still reach the widgets.
func flush() -> void:
	_next = 0
	poll()


## Forgets what was sent, so the next poll sends again (the native side
## reconnected, or a test wants a fresh start).
func resend() -> void:
	_sent = ""
	_next = 0


static func snapshot(p_games: XoriaNearbyGames, p_achievements: XoriaAchievements,
		now: float) -> Dictionary:
	var list: Array[Dictionary] = []
	var waiting := 0
	if p_games:
		var mine: Array[Dictionary] = []
		var theirs: Array[Dictionary] = []
		for id in p_games.ids():
			var g := game_entry(p_games, id)
			if g.is_empty():
				continue
			if g.my_turn:
				waiting += 1
				mine.append(g)
			else:
				theirs.append(g)
		list.append_array(mine)
		list.append_array(theirs)
		list = list.slice(0, MAX_GAMES)
	return {
		"format": FORMAT,
		"version": VERSION,
		"updated": int(now),
		"games": list,
		"waiting": waiting,
		"stats": stats_entry(p_achievements),
	}


## One game in progress, or {} when its record is gone or finished.
static func game_entry(p_games: XoriaNearbyGames, id: String) -> Dictionary:
	var r := p_games.record(id)
	if r == null:
		return {}
	var b := r.board()
	if b.is_over():
		return {}
	var moves := b.moves
	return {
		"id": id,
		"friend": p_games.friend_name(id),
		"mark": p_games.my_mark(id),
		"my_turn": b.to_move == p_games.my_mark(id),
		"cells": cells_text(b),
		"lands": lands_text(b),
		"last": moves[moves.size() - 1] if moves.size() > 0 and moves[moves.size() - 1] >= 0 else -1,
		"sent_to": b.sent_to,
		"updated": int(p_games.last_played(id)),
	}


## The 81 fields, land by land: "." empty, "x" cross, "o" ring.
static func cells_text(b: XoriaBoard) -> String:
	var out := ""
	for land in 9:
		for field in 9:
			out += _mark_char(b.field_owner(land, field))
	return out


## Who holds each land: "." still open, "x", "o", or "t" for a tie.
static func lands_text(b: XoriaBoard) -> String:
	var out := ""
	for land in 9:
		var owner := b.land_owner[land]
		out += "t" if owner == R.TIED else _mark_char(owner)
	return out


static func stats_entry(a: XoriaAchievements) -> Dictionary:
	var wins := 0
	var losses := 0
	var ties := 0
	var lands := 0
	var earned := 0
	if a:
		for kind in a.stats:
			# Two people sharing the device aren't this player's own games.
			if str(kind) == XoriaAchievements.LOCAL:
				continue
			var s := a.stat(str(kind))
			wins += int(s.wins)
			losses += int(s.losses)
			ties += int(s.ties)
		for land in 9:
			if a.lands_won & (1 << land):
				lands += 1
		earned = a.earned.size()
	return {
		"wins": wins,
		"losses": losses,
		"ties": ties,
		"lands": lands,
		"achievements": earned,
		"achievements_of": XoriaAchievements.LIST.size(),
	}


static func _mark_char(owner: int) -> String:
	match owner:
		R.CROSS:
			return "x"
		R.RING:
			return "o"
	return "."


## What a widget tap asks the game to open, from the link it opened the app
## with: {"open": "game", "id": ...} for xoria://game?id=..., {"open":
## "achievements"} for xoria://achievements, else {"open": ""} (just the game,
## or a link that isn't a widget's).
static func parse_link(url: String) -> Dictionary:
	if not url.begins_with("xoria://"):
		return {"open": ""}
	var rest := url.trim_prefix("xoria://")
	var query := ""
	var q := rest.find("?")
	if q >= 0:
		query = rest.substr(q + 1)
		rest = rest.substr(0, q)
	rest = rest.trim_suffix("/")
	if rest == "achievements":
		return {"open": "achievements"}
	if rest == "game":
		for pair in query.split("&", false):
			var kv := pair.split("=", true, 1)
			if kv.size() == 2 and kv[0] == "id" and not kv[1].is_empty():
				return {"open": "game", "id": kv[1].uri_decode()}
	return {"open": ""}
