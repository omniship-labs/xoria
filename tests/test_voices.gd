extends GutTest
## The voices of the villagers and animals (issue #59): who is heard, when, and
## from how far.

const Act = XoriaVillagerFigure.Act
const State = XoriaVillagerBrain.State

## Every kind of animal with a voice.
const KINDS: Array[String] = ["deer", "squirrel", "fox", "stag", "owl", "jay", "seal", "goat", "snow_hare", "raven", "snowy_owl",
	"marmot", "heron", "swifts", "brown_goat", "songbird", "hawk", "duck", "sheep", "dog", "cat", "dolphin", "crab",
	"whale", "octopus", "pelican", "gulls", "gull", "hare", "bees", "capybara", "pink_dolphin", "monkey", "frog",
	"parrot", "red_frog", "otter"]

var voices: XoriaVoices
var people: XoriaVillagers
var camera: Camera3D


func before_each() -> void:
	camera = Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	people = XoriaVillagers.new()
	add_child_autofree(people)
	people.populate(6)
	people.set_process(false)
	voices = XoriaVoices.new()
	add_child_autofree(voices)
	voices.set_process(false)
	voices.attach(people)
	camera.global_position = people.figures[0].global_position + Vector3.UP * 8.0
	for i in people.brains.size():
		_does(i, Act.STAND)
	_run(1.0)
	voices.played.clear()


func after_each() -> void:
	XoriaAudioLevels.set_level(XoriaAudioLevels.SOUND_BUS, 0.8)


func _does(i: int, act: Act) -> void:
	people.brains[i].busy([act], 1000.0)


func _run(seconds: float) -> void:
	for k in int(seconds / 0.1):
		voices.advance(0.1)


func _count(what: String) -> int:
	var n := 0
	for path in voices.played:
		n += int(path.contains(what))
	return n


func test_every_sound_is_there() -> void:
	for what: String in XoriaVoices.REACTIONS.values() + XoriaVoices.PASTIMES.values() + ["groan"]:
		for take in XoriaVoices.TAKES:
			assert_true(ResourceLoader.exists(XoriaVoices.person_file(what, take)), what)
	for kind: String in KINDS:
		assert_ne(XoriaVoices.animal_file(kind), "", kind)


func test_a_cheer_is_heard_once_when_it_starts() -> void:
	_does(0, Act.CHEER)
	_run(3.0)
	assert_eq(_count("person_cheer"), 1)


func test_a_land_cheering_together_never_uses_more_than_its_players() -> void:
	for i in 6:
		people.brains[i].cheer([Act.CHEER], 1000.0)
	_run(1.0)
	assert_between(_count("person_cheer"), 2, XoriaVoices.PLAYERS)


func test_sulking_over_a_land_is_a_groan() -> void:
	people.brains[1].cheer([Act.SULK], 1000.0)
	_run(1.0)
	_does(2, Act.SULK)
	_run(1.0)
	assert_eq(_count("person_groan"), 1)
	assert_eq(_count("person_grumble"), 1)


func test_everyday_sounds_leave_room_between_them() -> void:
	for i in 6:
		_does(i, Act.WAVE)
	voices.animal("sheep", camera.global_position)
	voices.animal("dog", camera.global_position)
	_run(1.0)
	assert_eq(voices.played.size(), 1)


func test_a_sleeper_snores_now_and_then() -> void:
	_does(0, Act.NAP)
	_run(16.0)
	assert_between(_count("person_snore"), 1, 5)


func test_friends_take_turns_to_talk() -> void:
	people.met.emit(0, 1, 6.0)
	_run(0.5)
	assert_eq(_count("person_murmur"), 1, "one speaks first")


func test_nobody_is_heard_from_far_off_behind_a_menu_or_with_sound_off() -> void:
	var near := camera.global_position
	camera.global_position = near + Vector3.UP * 200.0
	_does(0, Act.CHEER)
	_run(1.0)
	assert_eq(voices.played.size(), 0, "far off")
	camera.global_position = near
	voices.awake = func() -> bool: return false
	_does(1, Act.CHEER)
	voices.animal("sheep", near)
	_run(1.0)
	assert_eq(voices.played.size(), 0, "behind a menu")
	voices.awake = func() -> bool: return true
	XoriaAudioLevels.set_level(XoriaAudioLevels.SOUND_BUS, 0.0)
	_does(2, Act.CHEER)
	voices.animal("sheep", near)
	_run(1.0)
	assert_eq(voices.played.size(), 0, "sound off")


func test_animals_call_but_not_over_and_over() -> void:
	var at := camera.global_position
	voices.animal("sheep", at)
	voices.animal("sheep", at)
	voices.animal("butterfly", at)
	voices.animal("person_cheer_a", at)
	assert_eq(Array(voices.played), [XoriaVoices.animal_file("sheep")])
	_run(XoriaVoices.ANIMAL_REST + 0.2)
	voices.animal("sheep", at)
	assert_eq(voices.played.size(), 2)


func test_small_people_have_higher_voices() -> void:
	assert_gt(XoriaVoices.pitch_of("child", 0.6), XoriaVoices.pitch_of("child", 1.2))
	assert_eq(XoriaVoices.pitch_of("pell", 1.0), XoriaVoices.pitch_of("pell", 1.0))
