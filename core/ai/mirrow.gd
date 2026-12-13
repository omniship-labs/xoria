class_name XoriaMirrow
extends XoriaMCTS
## Mirrow, the Watcher (Game design, section 6; Technical design, Mirrow's
## profile): Expert's search, but where the player has a usual reply it
## expects that reply instead of a random one, more often as it learns. So it
## steers toward positions the player handles badly and stops falling for
## their favourite trap.
##
## Its thinking time comes from the profile (see XoriaMirrowProfile.budget_ms):
## about Strong's level with a new profile, growing to Expert's.

## How many moves past the position being thought about still look up the
## player's habits. Habits are positions seen before, which random play soon
## leaves behind, so deeper look-ups would only cost time.
const HABIT_PLIES := 12

var profile: XoriaMirrowProfile
## How many times the last search used a usual reply, for tests.
var habits_used: int = 0

var _blend: float = 0.0


func _init(p_seed: int = 0, p_profile: XoriaMirrowProfile = null) -> void:
	super(p_seed)
	level_name = "Mirrow"
	profile = p_profile if p_profile != null else XoriaMirrowProfile.new()


## Mirrow's own thinking time for this move, from what it has learned.
func budget_ms(on_phone: bool = false) -> int:
	var ms := profile.budget_ms()
	if on_phone:
		ms = int(ms * float(XoriaComputerLevels.PHONE_SEARCH_MS) / XoriaMirrowProfile.SETTLED_BUDGET_MS)
	return ms


func _begin_search(legal: PackedInt32Array) -> void:
	_blend = profile.blend()
	habits_used = 0
	super(legal)


func _predicted_reply() -> int:
	# The search state starts each think at ply 0.
	if _blend <= 0.0 or _state.ply > HABIT_PLIES:
		return -1
	if rng.randf() >= _blend:
		return -1
	var mv := profile.usual_reply(_state)
	if mv >= 0:
		habits_used += 1
	return mv
