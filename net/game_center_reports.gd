class_name XoriaGameCenterReports
extends RefCounted
## Sends achievements and scores to Game Center (Technical design, Online
## play, Game Center). The game keeps its own achievements and win rates on the
## device (XoriaAchievements); this only copies them across for a player who
## is signed in to Game Center, so the store's boards and the Achievements
## screen agree. Nothing is sent about friends: only the player's own numbers.
##
## Ids in App Store Connect are the achievement id and the board name behind
## these prefixes. A win rate goes as parts per thousand (a rate of 0.5 is 500).

const ACHIEVEMENT_PREFIX := "dev.omniship.xoria.ach."
const LEADERBOARD_PREFIX := "dev.omniship.xoria.lb."

var _gc: XoriaGameCenter
var _achievements: XoriaAchievements
## What was last sent, so an unchanged value is not sent again.
var _sent := {}


func _init(gc: XoriaGameCenter, achievements: XoriaAchievements) -> void:
	_gc = gc
	_achievements = achievements
	if gc == null or achievements == null:
		return
	gc.signed_in.connect(func(_name: String) -> void: send_all())
	achievements.changed.connect(send_all)


static func achievement_id(id: String) -> String:
	return ACHIEVEMENT_PREFIX + id


static func leaderboard_id(board: String) -> String:
	return LEADERBOARD_PREFIX + board


## The number a board takes: win rates (0 to 1) as parts per thousand.
static func score_value(board: String, value: float) -> int:
	if board.ends_with("_rate") or board.begins_with("win_rate_"):
		return roundi(value * 1000.0)
	return roundi(value)


## Sends every achievement (earned ones as done, others with their progress)
## and every score that changed since it was last sent.
func send_all() -> void:
	if _gc == null or not _gc.is_signed_in():
		return
	for info in XoriaAchievements.LIST:
		var id: String = info.id
		var percent := 0.0
		if _achievements.is_earned(id):
			percent = 100.0
		elif int(info.goal) > 0:
			percent = 100.0 * minf(1.0, float(_achievements.progress(id)) / float(info.goal))
		_send_achievement(id, percent)
	var scores := _achievements.leaderboard_scores()
	for board in scores:
		var v := score_value(board, float(scores[board]))
		var key := "lb:" + str(board)
		if _sent.get(key, -1) != v:
			_sent[key] = v
			_gc.submit_score(leaderboard_id(board), v)


func _send_achievement(id: String, percent: float) -> void:
	if percent <= 0.0:
		return
	var key := "ach:" + id
	if _sent.get(key, -1.0) == percent:
		return
	_sent[key] = percent
	_gc.report_achievement(achievement_id(id), percent)
