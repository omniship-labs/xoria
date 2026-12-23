class_name XoriaFirstGame
extends RefCounted
## A new player's first few minutes (UX spec, First game). It starts by
## itself the first time the game opens, before the name is asked: Wisp, a
## small cloud, says hello and tells how the first land rose, then teaches by
## playing. First plain three in a row on one land, then the whole world, where
## the line of help each turn (XoriaTurnHelp) takes over.
##
## main.gd owns it, sends it the speech bubble's buttons, and drops it when the
## real game starts or the player leaves.

enum Part { HELLO, STORY, LESSON, LAND_WON, WORLD }

## The land the lesson is played on: the village green in the middle, the
## oldest land, where the first ring fell (Story bible).
const LESSON_LAND := 4
const LINES := {
	"hello": "Oh, hello! I'm Wisp. I'm a cloud, a small one.",
	"story": "Long ago there was only sea and sky. Then a ring of light fell, and where it landed, the sea turned to land.",
	"place": "It landed right here! Want to play? Tap any field to put down your cross.",
	"mine": "Lovely. My turn!",
	"row": "Now try to get three crosses in a row.",
	"nearly": "One more and you have three in a row!",
	"won": "Three in a row! This land is yours, and its people will build your mark for everyone to see.",
	"again": "Oh, nobody made three in a row there. Let's clear the field and try again.",
	"lost": "Oops, I got three in a row. Let's clear the field and try again.",
	"world": "But look! More lights fell, and one land became nine. Win three lands in a row to win the game.",
}

var part := Part.HELLO
var _main: Node
var _speech: XoriaSpeech
## Who won the lesson's land, once it is closed.
var _owner := XoriaRules.NONE


func _init(main: Node) -> void:
	_main = main
	_speech = main.screens.speech


## The world from the title view, with the logo and no buttons.
func begin() -> void:
	part = Part.HELLO
	_say("hello", "Next", true)


## True while Wisp talks over the title view, before the lesson.
func is_opening() -> bool:
	return part in [Part.HELLO, Part.STORY]


## The button on a waiting line, or a tap anywhere.
func next() -> void:
	match part:
		Part.HELLO:
			part = Part.STORY
			_say("story", "Next", true)
		Part.STORY:
			_start_lesson()
		Part.LAND_WON:
			if _owner != _main.session.seat_marks[0]:
				_start_lesson()
				return
			part = Part.WORLD
			_main.play_view.view_world()
			_say("world", "Play")
		Part.WORLD:
			_main.start_real_first_game()


func _start_lesson() -> void:
	part = Part.LESSON
	_owner = XoriaRules.NONE
	_main.start_lesson(LESSON_LAND)


## The menu's Restart during the lesson.
func restart() -> void:
	_start_lesson()


## The lesson's land was won or filled up. Wisp waits for the mark to rise.
func lesson_ended(owner: int) -> void:
	_owner = owner
	_speech.hush()


## The line for the board as it stands.
func refresh() -> void:
	if part != Part.LESSON:
		return
	var s: XoriaGameSession = _main.session
	if _owner != XoriaRules.NONE:
		if _main.play_view.locked:
			return
		part = Part.LAND_WON
		if _owner == s.seat_marks[0]:
			_say("won", "Next")
		else:
			_say("again" if _owner == XoriaRules.TIED else "lost", "Try again")
		return
	var b := s.board()
	if s.is_computer_turn():
		if b.moves.size() == 1:
			_say("mine")
		return
	if b.moves.is_empty():
		_say("place")
	elif _can_win(b):
		_say("nearly")
	else:
		_say("row")


static func _can_win(b: XoriaBoard) -> bool:
	var land := b.sent_to
	var mine := b.cross_bits[land] if b.to_move == XoriaRules.CROSS else b.ring_bits[land]
	for field in XoriaRules.cells_of(b.empty_fields(land)):
		if XoriaRules.has_line(mine | (1 << field)):
			return true
	return false


func _say(key: String, button := "", can_skip := false) -> void:
	_speech.say(XoriaComputerLevels.character_name(XoriaComputerLevels.Level.BEGINNER),
		LINES[key], button, can_skip)
