class_name XoriaGameCenter
extends RefCounted
## Game Center (Technical design, Online play, Game Center). Wraps the
## GameCenterKit add-on's `GameCenterKit` singleton when a build has it
## (iPhone and iPad builds, the Mac App Store build and the Mac editor) and
## does nothing everywhere else, so the rest of the game asks this one class
## and never checks the platform.
##
## Sign-in is quiet: start() asks Game Center for the player already signed in
## on the device; Apple shows its own sheet only when nobody is. A player who
## says no is never asked again in the same run.
##
## GameCenterKit covers sign-in, scores and achievements and Apple's own
## panels. It has no invites or friends, so friends play over the relay. On
## the Mac it has no leaderboard or achievements panel (show_leaderboard and
## show_achievements end in panel_failed); the corner badge works on both, and
## it is the only way in the game uses.

## Game Center knows who is playing. name is the player's Game Center name.
signal signed_in(name: String)
## Signing in did not work (no account, or the player said no).
signal sign_in_failed(reason: String)
## A score or achievement report finished (ok false carries an error).
signal reported(ok: bool, id: String, error: String)
## An Apple panel (leaderboard or achievements) could not open.
signal panel_failed(panel: String, error: String)

## The name the add-on registers with Godot. Tests pass their own object.
const SINGLETON := "GameCenterKit"
## What Apple can call the local player in place of a name; no use to friends.
const NOT_A_NAME := "Me"

var _kit: Object = null
var _signed_in := false
var _asked := false
var _name := ""


## True when this build can talk to Game Center at all.
static func is_supported() -> bool:
	return Engine.has_singleton(SINGLETON)


## A Game Center for this build, or one that does nothing when the add-on is
## missing. kit is for tests: any object with the add-on's methods and signals.
static func create(kit: Object = null) -> XoriaGameCenter:
	var g := XoriaGameCenter.new()
	if kit != null:
		g._kit = kit
	elif is_supported():
		g._kit = Engine.get_singleton(SINGLETON)
	if g._kit != null:
		g._kit.authenticated.connect(g._on_authenticated)
		g._kit.score_submitted.connect(g._on_reported)
		g._kit.achievement_reported.connect(g._on_reported)
		g._kit.panel_failed.connect(g._on_panel_failed)
	return g


func available() -> bool:
	return _kit != null


func is_signed_in() -> bool:
	return _signed_in


## The player's Game Center name, or "" when not signed in or not known.
func player_name() -> String:
	return _name


## Signs in quietly. Safe to call again; it asks Game Center once a run.
func start() -> void:
	if _kit == null or _asked:
		return
	_asked = true
	_kit.authenticate()


## Adds a score to a leaderboard. Does nothing when not signed in.
func submit_score(leaderboard_id: String, score: int) -> void:
	if _signed_in:
		_kit.submit_score(leaderboard_id, score)


## Sets an achievement's progress, 0 to 100. Does nothing when not signed in.
func report_achievement(achievement_id: String, percent: float) -> void:
	if _signed_in:
		_kit.report_achievement(achievement_id, percent)


## Opens Apple's leaderboard panel (iPhone and iPad only).
func show_leaderboard(leaderboard_id: String) -> void:
	if _signed_in:
		_kit.show_leaderboard(leaderboard_id)


## Opens Apple's achievements panel (iPhone and iPad only).
func show_achievements() -> void:
	if _signed_in:
		_kit.show_achievements()


## Shows or hides Apple's Game Center badge in the corner. Tapping it opens
## the Game Center dashboard: achievements, leaderboards and challenges. Does
## nothing when not signed in.
func set_access_point(on: bool) -> void:
	if _signed_in:
		_kit.set_access_point_visible(on)


func _on_authenticated(ok: bool, error: String) -> void:
	if not ok or not bool(_kit.is_authenticated()):
		_signed_in = false
		sign_in_failed.emit(error if not error.is_empty() else "not signed in")
		return
	_signed_in = true
	_name = readable(str(_kit.player_display_name()))
	if _name == NOT_A_NAME:
		_name = ""
	signed_in.emit(_name)


## The add-on hands over the name's UTF-8 bytes as one character each, so an
## accent or emoji arrives as two to four wrong letters. Puts them back
## together, and leaves a name that arrived whole as it is.
static func readable(text: String) -> String:
	var bytes := PackedByteArray()
	for ch in text:
		if ch.unicode_at(0) > 255:
			return text
		bytes.append(ch.unicode_at(0))
	if not _is_utf8(bytes):
		return text
	return bytes.get_string_from_utf8()


## Whether bytes are well-formed UTF-8 (Godot's own reader logs an error and
## fills in a mark when they aren't).
static func _is_utf8(bytes: PackedByteArray) -> bool:
	var more := 0
	for b in bytes:
		if more > 0:
			if b & 0xC0 != 0x80:
				return false
			more -= 1
		elif b >= 0xC2 and b <= 0xDF:
			more = 1
		elif b & 0xF0 == 0xE0:
			more = 2
		elif b >= 0xF0 and b <= 0xF4:
			more = 3
		elif b >= 0x80:
			return false
	return more == 0


func _on_reported(ok: bool, id: String, error: String) -> void:
	reported.emit(ok, id, error)


func _on_panel_failed(panel: String, error: String) -> void:
	panel_failed.emit(panel, error)
