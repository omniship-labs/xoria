class_name XoriaSettings
extends RefCounted
## The player's settings (feature 13; Technical design, Saves and settings).
## Plain data with no nodes: the game reads it and applies it. Saved in the
## user folder (browser storage on the web) after every change, so every
## setting survives a restart.

signal changed

const DEFAULT_PATH := "user://settings.cfg"
const SECTION := "settings"

enum ThemeChoice { SYSTEM, LIGHT, DARK }

## System, Light or Dark.
var theme := ThemeChoice.SYSTEM
## The drone flies between lands after each move. Off cuts straight there.
var camera_flight := true
## A fade instead of a flight, no dips, still waves.
var reduced_motion := false
## Sound effects and music levels, 0 to 1.
var sound := 0.8
var music := 0.55
## On phones, a light tap when a mark lands.
var vibration := true
## The rule toggles for new games (Game design, section 1), all off for a
## classic game. Named as in XoriaRecord.toggles.
var most_boards_wins := false
var open_won_boards := false
var swap_rule := false

## Where save() writes; tests point it elsewhere.
var path := DEFAULT_PATH

const KEYS := ["theme", "camera_flight", "reduced_motion", "sound", "music", "vibration",
	"most_boards_wins", "open_won_boards", "swap_rule"]
const RULE_KEYS := ["most_boards_wins", "open_won_boards", "swap_rule"]


## The rule toggles for a new game, as XoriaRecord.new_game() takes them.
func rule_toggles() -> Dictionary:
	var d := {}
	for k in RULE_KEYS:
		d[k] = get(k)
	return d


## Sets one setting by name, keeps it in range, saves and tells listeners.
## Unknown names are ignored.
func set_value(key: String, value: Variant) -> void:
	if not key in KEYS:
		return
	set(key, _clean(key, value))
	save()
	changed.emit()


func to_dict() -> Dictionary:
	var d := {}
	for k in KEYS:
		d[k] = get(k)
	return d


func save() -> Error:
	var cfg := ConfigFile.new()
	for k in KEYS:
		cfg.set_value(SECTION, k, get(k))
	return cfg.save(path)


## Loads settings from a file. A missing or broken file, or a bad value, gives
## the default for what it can't read.
static func load_from(p: String = DEFAULT_PATH) -> XoriaSettings:
	var s := XoriaSettings.new()
	s.path = p
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(p) or cfg.load(p) != OK:
		return s
	for k in KEYS:
		if cfg.has_section_key(SECTION, k):
			var v: Variant = cfg.get_value(SECTION, k)
			if _type_ok(k, v, s.get(k)):
				s.set(k, _clean(k, v))
	return s


static func _type_ok(key: String, v: Variant, default: Variant) -> bool:
	match typeof(default):
		TYPE_BOOL:
			return typeof(v) == TYPE_BOOL
		TYPE_INT, TYPE_FLOAT:
			return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
	return false


static func _clean(key: String, v: Variant) -> Variant:
	match key:
		"theme":
			return clampi(int(v), ThemeChoice.SYSTEM, ThemeChoice.DARK)
		"sound", "music":
			return clampf(float(v), 0.0, 1.0)
	return bool(v)
