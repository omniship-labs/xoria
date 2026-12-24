class_name XoriaVoices
extends Node
## The voices of the villagers and the animals (issue #59), heard from where
## they stand: louder close by, silent far off. Nobody speaks a word. The files
## are made by art/audio/voices/make_voices.py.
##
## People are watched: what they are seen doing decides what is heard. Cheers
## and groans come at once; humming, snoring and chatter now and then. An
## animal makes its sound when something calls animal().

const Act = XoriaVillagerFigure.Act

const DIR := "res://assets/audio/voices/"
## Each of the people's sounds comes in three takes.
const TAKES := "abc"
## Heard as soon as someone is seen doing it.
const REACTIONS := {
	Act.CHEER: "cheer", Act.SULK: "grumble", Act.WORRY: "gasp", Act.WAVE: "hello", Act.CLAP: "clap",
}
## Heard now and then while someone keeps at it.
const PASTIMES := {Act.WORK: "hum", Act.NAP: "snore", Act.DANCE: "laugh", Act.POINT: "murmur"}
## Seconds between two pastime sounds, whoever makes them.
const PAUSE_MIN := 2.5
const PAUSE_MAX := 7.0
## A crowd's voices are spread over this long, in seconds.
const SPREAD := 0.45
## Seconds before the same person, or the same kind of animal, is heard again.
const REST := 6.0
const ANIMAL_REST := 6.0
## After any everyday sound the next one waits this long, in seconds, so the
## lands are never full of chatter. Cheers and groans for a mark or a land don't
## wait.
const LULL_MIN := 1.6
const LULL_MAX := 3.6
## Between turns in a chat, in seconds.
const TURN := 2.2
## Voices at once; reactions may use them all, the rest leave some free.
const PLAYERS := 5
const PLAYERS_LIGHT := 3
const KEPT_FREE := 2
## Level before distance: under the marks, over the ambience.
const LEVEL_DB := 3.0
## Small creatures, quieter by this much.
const SMALL: Array[String] = ["bees", "crab", "hare", "octopus", "squirrel"]
const SMALL_DB := -6.0
## Kinds that sound like another (kinds are in game/animals/animal_kinds.gd).
const SOUNDS_LIKE := {
	"stag": "deer", "snow_hare": "hare", "brown_goat": "goat", "red_frog": "frog", "gulls": "gull",
}
## Full level within this distance of the camera, and none past the other
## (metres).
const CLOSE := 14.0
const EARSHOT := 36.0
## Seconds between looks at what everyone is doing.
const LOOK := 0.1

## Whether anyone may be heard now (not behind menus or on the title).
var awake := func() -> bool: return true
var villagers: XoriaVillagers
## Files played, newest last (tests read it).
var played: PackedStringArray = []

var _players: Array[AudioStreamPlayer3D] = []
var _streams := {} # path -> AudioStream
var _was: PackedInt32Array = []
var _rested := {} # who -> the time they may be heard again
## Sounds to come: {at, who, what, animal}.
var _queue: Array[Dictionary] = []
var _clock := 0.0
var _next_look := 0.0
var _lull_ends := 0.0
var _next_pastime := PAUSE_MIN
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Voices"


func _ready() -> void:
	XoriaAudioLevels.ensure_buses()
	var light := XoriaPhoneTier.is_phone() or OS.has_feature("web")
	for i in PLAYERS_LIGHT if light else PLAYERS:
		var p := AudioStreamPlayer3D.new()
		p.bus = XoriaAudioLevels.SOUND_BUS
		p.unit_size = CLOSE
		p.max_distance = EARSHOT
		p.max_db = 3.0
		p.panning_strength = 0.6
		p.attenuation_filter_db = 0.0 # no muffling; the web cannot do it
		add_child(p)
		_players.append(p)


func attach(p_villagers: XoriaVillagers) -> void:
	villagers = p_villagers
	villagers.met.connect(_on_met)


## An animal makes its sound at a place in the world. Kinds without one are
## silent, and one kind is not heard again straight away, so call it freely.
func animal(kind: String, at: Vector3) -> void:
	kind = SOUNDS_LIKE.get(kind, kind)
	if not may_be_heard(at) or _clock < _rested.get(kind, 0.0) or _lulled() or _free() == null:
		return
	var path := animal_file(kind)
	if path.is_empty():
		return
	_rested[kind] = _clock + ANIMAL_REST
	_begin_lull()
	_play(path, at, _rng.randf_range(0.94, 1.06), SMALL_DB if kind in SMALL else 0.0)


## A kind's file, or nothing when it has no voice.
static func animal_file(kind: String) -> String:
	var path := "%s%s.ogg" % [DIR, SOUNDS_LIKE.get(kind, kind)]
	return path if not kind.begins_with("person") and ResourceLoader.exists(path) else ""


static func person_file(what: String, take: String) -> String:
	return "%sperson_%s_%s.ogg" % [DIR, what, take]


## Small people have high voices, and no two are quite alike.
static func pitch_of(who: String, tall: float) -> float:
	var own := 0.92 + 0.16 * float(hash(who) % 1000) / 1000.0
	return clampf(pow(1.0 / maxf(tall, 0.3), 0.8) * own, 0.75, 1.6)


func may_be_heard(at: Vector3) -> bool:
	if not awake.call() or AudioServer.is_bus_mute(AudioServer.get_bus_index(XoriaAudioLevels.SOUND_BUS)):
		return false
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.global_position.distance_to(at) < EARSHOT


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	for wait: Dictionary in _queue.filter(func(q: Dictionary) -> bool: return q.at <= _clock):
		_queue.erase(wait)
		_speak(wait.who, wait.what)
	_next_look -= delta
	# Held still (photo mode, a menu on a phone), they say nothing new.
	if _next_look > 0.0 or villagers == null or not villagers.can_process():
		return
	_next_look = LOOK
	_watch()
	if _clock >= _next_pastime:
		_next_pastime = _clock + _rng.randf_range(PAUSE_MIN, PAUSE_MAX)
		_pass_time()


## Those who have just begun something say so.
func _watch() -> void:
	var fresh := _was.size() != villagers.figures.size()
	_was.resize(villagers.figures.size())
	for i in _was.size():
		var act := villagers.seen_doing(i)
		if act == _was[i]:
			continue
		_was[i] = act
		if fresh or not REACTIONS.has(act) or _clock < _rested.get(i, 0.0) or not _heard(i):
			continue
		var what: String = REACTIONS[act]
		var moved: bool = villagers.brains[i].state == XoriaVillagerBrain.State.CHEER
		if not moved:
			if _lulled():
				continue
			_begin_lull()
		# Sulking over a mark or a land is a groan; on an ordinary day, a grumble.
		if act == Act.SULK and moved:
			what = "groan"
		_rested[i] = _clock + REST
		_queue.append({"at": _clock + _rng.randf() * SPREAD, "who": i, "what": what})


## One of those within earshot is heard at what they are doing.
func _pass_time() -> void:
	if _lulled() or _playing() >= _players.size() - KEPT_FREE:
		return
	var busy := []
	for i in _was.size():
		if PASTIMES.has(_was[i]) and _clock >= _rested.get(i, 0.0) and _heard(i):
			busy.append(i)
	if busy.is_empty():
		return
	var who: int = busy[_rng.randi() % busy.size()]
	_rested[who] = _clock + REST
	_speak(who, PASTIMES[_was[who]])
	_begin_lull()


## Two friends take turns until they are done.
func _on_met(one: int, other: int, seconds: float) -> void:
	if not _heard(one):
		return
	var at := 0.3
	var turn := 0
	while at < seconds - 0.5:
		_queue.append({"at": _clock + at, "who": other if turn % 2 else one, "what": "murmur"})
		at += TURN * _rng.randf_range(0.9, 1.5)
		turn += 1


func _heard(i: int) -> bool:
	return villagers.figures[i].visible and may_be_heard(villagers.figures[i].global_position)


func _speak(i: int, what: String) -> void:
	if villagers == null or i >= villagers.figures.size() or not _heard(i):
		return
	# A chat ends when either walks off, and leaves room for the rest.
	if what == "murmur" and (villagers.brains[i].state != XoriaVillagerBrain.State.PAUSE
			or _lulled() or _playing() >= _players.size() - KEPT_FREE):
		return
	if what == "murmur":
		_begin_lull()
	var fig := villagers.figures[i]
	var who := "%d/%s" % [villagers.brains[i].land, fig.person]
	var pitch := 1.0 if what == "clap" else pitch_of(who, fig.tall) * _rng.randf_range(0.97, 1.03)
	_play(person_file(what, TAKES[_rng.randi() % TAKES.length()]), fig.global_position, pitch)


func _lulled() -> bool:
	return _clock < _lull_ends


func _begin_lull() -> void:
	_lull_ends = _clock + _rng.randf_range(LULL_MIN, LULL_MAX)


func _free() -> AudioStreamPlayer3D:
	for p in _players:
		if not p.playing:
			return p
	return null


func _playing() -> int:
	var n := 0
	for p in _players:
		n += int(p.playing)
	return n


func _play(path: String, at: Vector3, pitch: float, db := 0.0) -> void:
	var p := _free()
	if p == null:
		return # enough can be heard already
	if not _streams.has(path):
		_streams[path] = load(path)
	p.stream = _streams[path]
	p.global_position = at
	p.pitch_scale = pitch
	p.volume_db = LEVEL_DB + db
	p.play()
	played.append(path)
	if played.size() > 32:
		played.remove_at(0)
