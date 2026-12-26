class_name XoriaPlayGamesReports
extends RefCounted
## Sends achievements and scores to Google Play Games (issue #336), as
## XoriaGameCenterReports does to Game Center. The game keeps its own
## achievements on the device (XoriaAchievements); this only copies them
## across for a player who is signed in, so what was earned before signing in,
## or before the game had Google Play Games, arrives at the next sign-in.
## Nothing is sent about friends: only how many of them were played.
##
## An achievement that counts (its goal in XoriaAchievements.LIST) is an
## incremental one in Play Console with the same number of steps; the others
## are only ever unlocked.
##
## Scores are the ones Game Center gets, a win rate as parts per thousand too.
## Google always keeps a player's best, so a win rate board shows the best rate
## they have had. Each weekly board counts wins in Google's week; its "this
## week" view is the week's ranking, and its "all time" view the best week.

const Ids = preload("res://net/play_games_ids.gd")

var _games: XoriaPlayGames
var _achievements: XoriaAchievements
## Steps last sent by achievement id (1 for an unlock), so an unchanged value
## is not sent again in the same run.
var _sent := {}
## Scores last sent, by board name.
var _sent_scores := {}


func _init(games: XoriaPlayGames, achievements: XoriaAchievements) -> void:
	_games = games
	_achievements = achievements
	if games == null or achievements == null:
		return
	if games.available():
		achievements.week_start = XoriaAchievements.GOOGLE_WEEK_START
	games.score_reported.connect(_on_score_reported)
	games.signed_in.connect(send_all)
	achievements.changed.connect(send_all)


## Sends every achievement earned or under way, and every score, that changed
## since it was last sent.
func send_all() -> void:
	if _games == null or not _games.is_signed_in():
		return
	for info in XoriaAchievements.LIST:
		var id: String = info.id
		var goal: int = info.goal
		var earned := _achievements.is_earned(id)
		var steps := 0
		if goal > 0:
			steps = goal if earned else mini(_achievements.progress(id), goal)
		elif earned:
			steps = 1
		if steps <= 0 or _sent.get(id, 0) == steps or not Ids.ACHIEVEMENTS.has(id):
			continue
		_sent[id] = steps
		if goal > 0:
			_games.set_steps(Ids.ACHIEVEMENTS[id], steps)
		else:
			_games.unlock(Ids.ACHIEVEMENTS[id])
	var scores := _achievements.leaderboard_scores()
	for board: String in scores:
		var v := XoriaGameCenterReports.score_value(board, float(scores[board]))
		if v <= 0 or _sent_scores.get(board, 0) == v or not Ids.LEADERBOARDS.has(board):
			continue
		_sent_scores[board] = v
		_games.submit_score(Ids.LEADERBOARDS[board], v)


## A score that didn't arrive (no connection) goes again with the next change.
func _on_score_reported(google_id: String, ok: bool) -> void:
	if not ok:
		_sent_scores.erase(Ids.LEADERBOARDS.find_key(google_id))
