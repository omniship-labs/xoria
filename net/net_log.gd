class_name XoriaNetLog
extends RefCounted
## What the online link did lately, to find out why a game with a friend got
## stuck (Technical design, Online play, The connection log): links opening
## and closing, friends coming and going, and each message by its kind. Kept
## between runs, so a refreshed page still shows what came before. Shown by
## the frame meter's Connection log button. It holds no names, and only the
## start of codes and ids, so it is safe to pass on.

const MAX_LINES := 300
const PATH := "user://connection_log.txt"

## Where the lines are kept; "" keeps them in memory only (tests).
static var path := "" if DisplayServer.get_name() == "headless" else PATH
static var _lines := PackedStringArray()
static var _loaded := false


static func add(what: String) -> void:
	_load()
	_lines.append("%s  %s" % [Time.get_time_string_from_system(), what])
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	if path.is_empty():
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines))


static func lines() -> PackedStringArray:
	_load()
	return _lines.duplicate()


static func text() -> String:
	return "\n".join(lines())


static func clear() -> void:
	_loaded = true
	_lines = PackedStringArray()


## The start of a code or an id: enough to tell two apart, not to use one.
static func short(id: String) -> String:
	return id.left(3) + "…" if id.length() > 3 else id


## A message in a few words, such as "move n=12".
static func brief(msg: Dictionary) -> String:
	var out := str(msg.get("t", "?"))
	if msg.has("game"):
		out += " game " + short(str(msg["game"]))
	if msg.has("n"):
		out += " n=%d" % int(msg["n"])
	if msg.has("ok"):
		out += " ok" if msg["ok"] else " refused"
	if typeof(msg.get("record")) == TYPE_DICTIONARY and msg["record"].has("moves"):
		out += " with %d moves" % (msg["record"]["moves"] as Array).size()
	return out


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not path.is_empty() and FileAccess.file_exists(path):
		_lines = FileAccess.get_file_as_string(path).split("\n", false)
	if not path.is_empty():
		_lines.append("--- opened %s" % Time.get_datetime_string_from_system(false, true))
