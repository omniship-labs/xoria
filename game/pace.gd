class_name XoriaPace
extends RefCounted
## Finds how many frames a second a phone can hold, up to the 120 of a fast
## screen (issue #71). Even frames look smoother than more of them, so it only
## picks rates the screen divides into, each shown for the same time: 120, 60,
## 40 or 30 on a 120 Hz screen, 60 or 30 on a 60 Hz one.
##
## It starts at 60, or the nearest below, and tries the next rate up. One that comes out short is left
## at once, and tried again later, less and less often: the picture may have
## become lighter, or the phone cooler.

## The least it goes down to, whether the phone holds it or not.
const LEAST := 30
## Where it starts: most phones hold it at once, and one that doesn't is down
## again in a moment.
const START := 60
const RATES: Array[int] = [30, 40, 45, 60, 90, 120]
## Seconds a rate is watched for before it is judged.
const LOOK := 0.6
## Seconds a rate has to hold before the next one up is tried.
const SETTLED := 1.2
## A frame may take this much longer than its share, on average.
const SLACK := 1.06
## A frame this many times its share is a one-off hitch and says nothing.
const HITCH := 4.0
## Seconds before a rate that came out short is tried again, doubled each time.
const AGAIN := 15.0
const AGAIN_MOST := 240.0

## The rates this screen allows, slowest first.
var rates: Array[int] = []
## The rate now.
var rate := START

var _screen := 60
var _spent := 0.0
var _frames := 0
var _held := 0.0
## Seconds left until each rate may be tried again, and how long it waited last.
var _wait := {}
var _waited := {}


func _init(refresh: float = 60.0) -> void:
	set_screen(refresh)


## The screen's own rate, in frames a second. It drops to 60 while an iPhone is
## in Low Power Mode.
func set_screen(refresh: float) -> void:
	var screen := roundi(refresh) if refresh > 1.0 else 60
	var found: Array[int] = []
	for r in RATES:
		if r == LEAST or (r <= screen and screen % r == 0):
			found.append(r)
	_screen = screen
	if found == rates:
		return
	rates = found
	rate = found.filter(func(r: int) -> bool: return r <= START)[-1]
	_wait.clear()
	_waited.clear()
	_look_afresh()


## What to set Engine.max_fps to. The screen itself holds its own rate, and
## more evenly than the engine's cap would on top.
func cap() -> int:
	return 0 if rate == _screen else rate


## Tells it how long the last frame took, in seconds. True when the rate changed.
func add_frame(seconds: float) -> bool:
	for r: int in _wait:
		_wait[r] = maxf(0.0, _wait[r] - seconds)
	var share := 1.0 / rate
	if seconds > share * HITCH:
		return false
	_spent += seconds
	_frames += 1
	if _spent < LOOK:
		return false
	var average := _spent / _frames
	_held += _spent
	_spent = 0.0
	_frames = 0
	var at := rates.find(rate)
	if average > share * SLACK:
		_held = 0.0
		if at == 0:
			return false
		_waited[rate] = minf(_waited.get(rate, AGAIN * 0.5) * 2.0, AGAIN_MOST)
		_wait[rate] = _waited[rate]
		rate = rates[at - 1]
		_look_afresh()
		return true
	if _held < SETTLED or at == rates.size() - 1 or _wait.get(rates[at + 1], 0.0) > 0.0:
		return false
	rate = rates[at + 1]
	_look_afresh()
	return true


func _look_afresh() -> void:
	_spent = 0.0
	_frames = 0
	_held = 0.0
