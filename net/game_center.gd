class_name XoriaGameCenter
extends RefCounted
## Game Center sign-in (Technical design, Online play, Game Center). Wraps the
## GodotApplePlugins GameCenterManager when this build has it (iPhone, iPad and
## Mac builds that ship the plugin) and does nothing everywhere else, so the
## rest of the game asks this one class and never checks the platform.
##
## Sign-in is quiet: start() asks Game Center for the player already signed in
## on the device. Apple shows its own sheet only when nobody is signed in. A
## player who says no is never asked again in the same run.

## Game Center knows who is playing. name is the player's Game Center name.
signal signed_in(name: String)
## Signing in did not work (no account, or the player cancelled).
signal sign_in_failed(reason: String)

## The class the plugin adds. Tests swap in their own manager.
const MANAGER_CLASS := "GameCenterManager"

var _manager: Object = null
var _signed_in := false
var _asked := false
var _name := ""
var _player_id := ""


## True when this build can talk to Game Center at all.
static func is_supported() -> bool:
	return ClassDB.class_exists(MANAGER_CLASS)


## A Game Center for this build, or one that does nothing when the plugin is
## missing. manager is for tests: any object with authenticate(), the signals
## authentication_result(bool) and authentication_error(String), and a
## local_player with is_authenticated, display_name and game_player_id.
static func create(manager: Object = null) -> XoriaGameCenter:
	var g := XoriaGameCenter.new()
	if manager != null:
		g._manager = manager
	elif is_supported():
		g._manager = ClassDB.instantiate(MANAGER_CLASS)
	if g._manager != null:
		g._manager.authentication_result.connect(g._on_result)
		g._manager.authentication_error.connect(g._on_error)
	return g


func available() -> bool:
	return _manager != null


func is_signed_in() -> bool:
	return _signed_in


## The player's Game Center name, or "" when not signed in.
func player_name() -> String:
	return _name


## Game Center's stable id for this player, or "" when not signed in.
func player_id() -> String:
	return _player_id


## Signs in quietly. Safe to call again; it asks Game Center only once a run.
func start() -> void:
	if _manager == null or _asked:
		return
	_asked = true
	_manager.authenticate()


func _on_result(ok: bool) -> void:
	if not ok:
		_signed_in = false
		sign_in_failed.emit("not signed in")
		return
	var local: Object = _manager.local_player
	if local == null or not bool(local.is_authenticated):
		_signed_in = false
		sign_in_failed.emit("not signed in")
		return
	_signed_in = true
	_name = str(local.display_name)
	_player_id = str(local.game_player_id)
	signed_in.emit(_name)


func _on_error(message: String) -> void:
	_signed_in = false
	sign_in_failed.emit(message)
