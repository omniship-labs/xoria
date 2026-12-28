class_name XoriaEase
extends RefCounted
## Makes the picture lighter on a device that can't keep up with it (issue
## #71): a cheap Android phone, or a computer without a graphics card. The
## frame rate gives way first (pace.gd). When even the least rate that looks
## smooth comes out short for a few seconds, the picture goes down a step, and
## another, until frames are on time. What costs most for what the eye misses
## goes first: on a phone the mist, on a computer the edge smoothing, which took
## a third to a half of the drawing there.
##
## It never goes back up in a game, where a picture that comes and goes would
## be worse than a plain one. The step is kept for the next launch, and the
## first launch of another day tries one step up: the device may have been hot
## or busy.

## How far down it goes.
const LAST := 4
## The rate a computer should hold. A phone's is the least of its pace.
const COMPUTER_RATE := 60
## Seconds of play it looks at before it judges, and how many times in a row
## they have to come out short.
const LOOK := 1.5
const LOOKS := 2
## Seconds left alone after a step, and after the launch: new settings have
## shaders to get ready.
const SETTLE := 3.0
## A frame is late when it takes this much longer than its share.
const LATE := 1.15
## They come out short when this many of the frames are late: a few long ones
## are pauses, which a lighter picture doesn't mend.
const SHORT := 0.6
## A longer frame than this, in seconds, is no drawing: the app was away.
const AWAY := 0.5
## The last step has to make frames at least this much shorter than the full
## picture's. Otherwise the picture wasn't what held them up.
const WORTH := 0.9

## Villagers and animals in each land from the step without a crowd on. They
## go at the next launch, not from under the player's eyes.
const FEW := 2

const SECTION := "ease"

## 0 is the full picture.
var step := 0
## Where the step is kept; empty keeps nothing.
var path := ""
## The day now, as text. Tests set it.
var today := func() -> String: return Time.get_date_string_from_system()

var _settling := SETTLE
var _spent := 0.0
var _frames := 0
var _late := 0
var _short_looks := 0
## The step this run started from, and how long its frames took on average.
var _from := -1
var _took_from := 0.0
var _gave_up := false


## What a step draws, for a phone or a computer: the most pixels of the 3D
## picture, the most edge smoothing, and which parts stay.
static func look(at: int, phone: bool) -> Dictionary:
	var s := clampi(at, 0, LAST)
	var pixels: Array = [XoriaPhoneTier.MAX_3D_PIXELS, 1_000_000, 750_000, 550_000, 400_000] if phone \
		else [XoriaPhoneTier.MAX_COMPUTER_PIXELS, 2_100_000, 1_300_000, 900_000, 600_000]
	var smoothing: Array[Viewport.MSAA] = [Viewport.MSAA_8X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED,
		Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED]
	return {
		"pixels": pixels[s],
		"msaa": smoothing[s],
		"near_detail": s < 1,
		"mist": s < (1 if phone else 2),
		"glow": s < 2,
		"shadows": s < 3,
		"shade": s < LAST,
		"crowd": s < 3,
	}


## Tells it how long the last frame took, in seconds, and the rate it should
## have held. True when the step changed.
func add_frame(seconds: float, rate: int) -> bool:
	if _gave_up or seconds > AWAY:
		return false
	if _settling > 0.0:
		_settling -= seconds
		return false
	_spent += seconds
	_frames += 1
	if seconds > LATE / rate:
		_late += 1
	if _spent < LOOK:
		return false
	var average := _spent / _frames
	var short := _late >= _frames * SHORT
	_spent = 0.0
	_frames = 0
	_late = 0
	_short_looks = _short_looks + 1 if short else 0
	if _short_looks < LOOKS:
		return false
	_short_looks = 0
	if _from < 0:
		_from = step
		_took_from = average
	if step < LAST:
		_go(step + 1)
		return true
	_gave_up = true
	if step > _from and average > _took_from * WORTH:
		_go(_from)
		return true
	return false


## The game was away, behind a menu or getting ready: start watching anew.
func rest() -> void:
	_spent = 0.0
	_frames = 0
	_late = 0
	_short_looks = 0


func _go(to: int) -> void:
	step = to
	_settling = SETTLE
	save()


func save() -> void:
	if path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "step", step)
	cfg.set_value(SECTION, "day", today.call())
	cfg.save(path)


## Starts where the last run ended, or a step up on another day.
func load_from(from: String) -> void:
	path = from
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(from) or cfg.load(from) != OK:
		return
	var kept: Variant = cfg.get_value(SECTION, "step", 0)
	if typeof(kept) != TYPE_INT:
		return
	step = clampi(kept, 0, LAST)
	if step > 0 and cfg.get_value(SECTION, "day", "") != today.call():
		step -= 1
		save()
