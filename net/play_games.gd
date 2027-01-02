class_name XoriaPlayGames
extends RefCounted
## Google Play Games (Technical design, Online play), Game Center's
## counterpart on Android. Wraps the Google Play Games Services plugin's
## `GodotPlayGameServices` singleton when a build has it (the Google Play
## bundle only, see tools/ci/fetch_play_games.sh) and does nothing everywhere
## else, so the rest of the game asks this one class and never checks the
## platform.
##
## Sign-in is quiet: Google's library signs in the player's Play Games profile
## by itself when the game opens, and start() only asks whether that worked.
## The game never opens a sign-in sheet of its own.

## Google Play Games knows who is playing.
signal signed_in
## The player's Play Games name, asked for with load_name().
signal name_loaded(name: String)
## Nobody is signed in (no profile, no Play Games app, or the player said no).
signal sign_in_failed
## Google answered a report. unlocked is false both when an achievement is
## still under way and when the report failed; the plugin doesn't say which.
signal reported(id: String, unlocked: bool)
## Google took a score, or (ok false) it didn't arrive.
signal score_reported(id: String, ok: bool)

## The name the plugin registers with Godot. Tests pass their own object.
const SINGLETON := "GodotPlayGameServices"

var _plugin: Object = null
var _signed_in := false
var _asked := false


## True when this build can talk to Google Play Games at all.
static func is_supported() -> bool:
	return Engine.has_singleton(SINGLETON)


## A Google Play Games for this build, or one that does nothing when the
## plugin is missing. plugin is for tests: any object with its methods and
## signals.
static func create(plugin: Object = null) -> XoriaPlayGames:
	var g := XoriaPlayGames.new()
	if plugin != null:
		g._plugin = plugin
	elif is_supported():
		g._plugin = Engine.get_singleton(SINGLETON)
	if g._plugin != null:
		g._plugin.connect("userAuthenticated", g._on_authenticated)
		g._plugin.connect("currentPlayerLoaded", g._on_player)
		g._plugin.connect("achievementUnlocked", g._on_achievement)
		g._plugin.connect("scoreSubmitted", g._on_score)
	return g


func available() -> bool:
	return _plugin != null


func is_signed_in() -> bool:
	return _signed_in


## Starts Google's library, which signs in quietly, and asks whether it did.
## Safe to call again; it asks once a run.
func start() -> void:
	if _plugin == null or _asked:
		return
	_asked = true
	_plugin.call("initialize")
	_plugin.call("isAuthenticated")


## Asks for the player's Play Games name; name_loaded brings it. Nothing comes
## when Google can't say. Does nothing when not signed in.
func load_name() -> void:
	if _signed_in:
		_plugin.call("loadCurrentPlayer", false)


## Unlocks an achievement by Google's id. Does nothing when not signed in.
func unlock(google_id: String) -> void:
	if _signed_in:
		_plugin.call("unlockAchievement", google_id)


## Says how many steps of an achievement are done. Google keeps the highest
## number it has been told and unlocks the achievement at the last step. Does
## nothing when not signed in.
func set_steps(google_id: String, steps: int) -> void:
	if _signed_in and steps > 0:
		_plugin.call("setAchievementSteps", google_id, steps)


## Adds a score to a leaderboard by Google's id. Google keeps the player's best
## of the day, the week and all time. Does nothing when not signed in.
func submit_score(google_id: String, score: int) -> void:
	if _signed_in:
		_plugin.call("submitScore", google_id, score)


## Opens Google's own list of the game's leaderboards over the game. Does
## nothing when not signed in.
func show_leaderboards() -> void:
	if _signed_in:
		_plugin.call("showAllLeaderboards")


func _on_authenticated(ok: bool) -> void:
	_signed_in = ok
	if ok:
		signed_in.emit()
	else:
		sign_in_failed.emit()


## The plugin sends the player as JSON, of which only the name is read.
func _on_player(json: String) -> void:
	var parser := JSON.new()
	if parser.parse(json) != OK or not parser.data is Dictionary:
		return
	var shown: Variant = (parser.data as Dictionary).get("displayName")
	if shown is String and not (shown as String).is_empty():
		name_loaded.emit(shown)


func _on_achievement(unlocked: bool, google_id: String) -> void:
	reported.emit(google_id, unlocked)


func _on_score(ok: bool, google_id: String) -> void:
	score_reported.emit(google_id, ok)
