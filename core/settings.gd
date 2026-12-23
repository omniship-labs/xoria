class_name XoriaSettings
extends RefCounted
## The player's settings (feature 13; Technical design, Saves and settings).
## Plain data with no nodes: the game reads it and applies it. Saved in the
## user folder (browser storage on the web) after every change, so every
## setting survives a restart.

signal changed

const DEFAULT_PATH := "user://settings.cfg"
const SECTION := "settings"
## Saves from before version 2 hold System as the theme whether or not the
## player chose it, from when System was the default; they load as Light.
const VERSION := 2

enum ThemeChoice { SYSTEM, LIGHT, DARK, SKY }

## System, Light, Dark, or Sky (follows the real sun and moon). Light until
## the player picks another.
var theme := ThemeChoice.LIGHT
## The drone flies between lands after each move. Off cuts straight there.
var camera_flight := true
## A fade instead of a flight, no dips, still waves.
var reduced_motion := false
## Sound effects and music levels, 0 to 1.
var sound := 0.8
var music := 0.55
## On phones, a light tap when a mark lands.
var vibration := true
## Draw at most 30 frames a second instead of the screen's full rate, to save
## battery on phones and tablets.
var battery_saver := false
## The rule toggles for new games (Game design, section 1). Named as in
## XoriaRecord.toggles. The first three change the classic game and start off;
## early draw only saves playing out a game nobody can win, and starts on.
var most_boards_wins := false
var open_won_boards := false
var swap_rule := false
var early_draw := true
## What friends nearby see (UX spec, First open). Empty until the player picks
## one, which is how the game knows to ask.
var player_name := ""
## A random id that stays the same for this player, so friends recognise them
## and saved nearby games know whose they are. Made on first load.
var player_id := ""
## True once How to play has been shown before a first game, so it shows only
## once on its own. It can still be opened from Settings and the menu.
var rules_seen := false
## Games finished with a line of help each turn (XoriaTurnHelp). The line
## stops after HELPED_GAMES.
const HELPED_GAMES := 3
var helped_games := 0

## Text size: 0 Normal, 1 Large, 2 Largest. The whole interface grows with
## it (Accessibility, decision 17 Dec).
var text_size := 0
## Solid panels, stronger edges and lines, and brighter small text.
var high_contrast := false

## How much bigger each text size draws the interface.
const TEXT_SCALES := [1.0, 1.15, 1.3]

## Where save() writes; tests point it elsewhere.
var path := DEFAULT_PATH

const KEYS := ["theme", "camera_flight", "reduced_motion", "sound", "music", "vibration", "battery_saver",
	"most_boards_wins", "open_won_boards", "swap_rule", "early_draw", "player_name", "player_id", "rules_seen", "helped_games",
	"text_size", "high_contrast"]
const RULE_KEYS := ["most_boards_wins", "open_won_boards", "swap_rule", "early_draw"]


## How much bigger the interface draws for the chosen text size.
func text_scale() -> float:
	return TEXT_SCALES[text_size]


## The rule toggles for a new game, as XoriaRecord.new_game() takes them.
func rule_toggles() -> Dictionary:
	var d := {}
	for k in RULE_KEYS:
		d[k] = get(k)
	return d


## True until the player has picked the name friends see.
func needs_name() -> bool:
	return player_name.is_empty()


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
	cfg.set_value(SECTION, "version", VERSION)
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
		s.player_id = _new_id()
		return s
	for k in KEYS:
		if cfg.has_section_key(SECTION, k):
			var v: Variant = cfg.get_value(SECTION, k)
			if _type_ok(k, v, s.get(k)):
				s.set(k, _clean(k, v))
	# Someone who has played since before the help existed doesn't need it.
	if s.rules_seen and not cfg.has_section_key(SECTION, "helped_games"):
		s.helped_games = HELPED_GAMES
	if int(cfg.get_value(SECTION, "version", 1)) < VERSION and s.theme == ThemeChoice.SYSTEM:
		s.theme = ThemeChoice.LIGHT
	if s.player_id.is_empty():
		s.player_id = _new_id()
	return s


static func _type_ok(key: String, v: Variant, default: Variant) -> bool:
	match typeof(default):
		TYPE_BOOL:
			return typeof(v) == TYPE_BOOL
		TYPE_INT, TYPE_FLOAT:
			return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
		TYPE_STRING:
			return typeof(v) == TYPE_STRING
	return false


static func _clean(key: String, v: Variant) -> Variant:
	match key:
		"theme":
			return clampi(int(v), ThemeChoice.SYSTEM, ThemeChoice.SKY)
		"text_size":
			return clampi(int(v), 0, TEXT_SCALES.size() - 1)
		"helped_games":
			return clampi(int(v), 0, HELPED_GAMES)
		"sound", "music":
			return clampf(float(v), 0.0, 1.0)
		"player_name":
			return XoriaPlayerNames.clean(str(v))
		"player_id":
			var id := str(v)
			return id if _is_id(id) else _new_id()
	return bool(v)


static func _is_id(id: String) -> bool:
	if id.length() < 8 or id.length() > 64:
		return false
	for ch in id:
		if not ch in "0123456789abcdef":
			return false
	return true


static func _new_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x" % [rng.randi(), rng.randi()]
