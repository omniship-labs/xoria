class_name XoriaAchievementAnnouncer
extends RefCounted
## Announces an earned achievement once (issue #412). Game Center puts up
## Apple's own banner for a signed-in player, and the add-on has no switch for
## it, so the game then plays only its sound and keeps its toast away.
## Everyone else gets the toast. So does a signed-in player whose unlock did
## not reach Game Center, or nothing would tell them about it.

var _toast: XoriaAchievementToast
var _gc: XoriaGameCenter
## Achievement ids left to Apple's banner, until Game Center answers.
var _with_apple: PackedStringArray = []


func _init(toast: XoriaAchievementToast, gc: XoriaGameCenter) -> void:
	_toast = toast
	_gc = gc
	gc.reported.connect(_on_reported)


func announce(id: String) -> void:
	if not _gc.is_signed_in():
		_toast.push(id)
		return
	_with_apple.append(id)


## Takes away what is showing or waiting (a new game starts, say).
func clear() -> void:
	_with_apple.clear()
	_toast.clear()


## Progress and scores are reported too; only unlocks are waited for.
func _on_reported(ok: bool, store_id: String, _error: String) -> void:
	var id := store_id.trim_prefix(XoriaGameCenterReports.ACHIEVEMENT_PREFIX)
	var at := _with_apple.find(id)
	if at < 0:
		return
	_with_apple.remove_at(at)
	_toast.push(id, not ok)
