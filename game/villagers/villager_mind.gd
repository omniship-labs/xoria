class_name XoriaVillagerMind
extends RefCounted
## One villager's mind (issue #54; Game design, Villagers): what they need, how
## they feel about the game, what they remember, and so what they do next.
## Simple rules on the device, not an AI model. The legs are XoriaVillagerBrain.
##
## Needs (work, rest, company, curiosity) grow with time and are met by doing
## something about them; the strongest one wins. Now and then they long to see
## somewhere else and go visiting another land, and once there they miss home more
## and more until they go back: home is always where they spend most of their time.
## Mood rises when the player
## they lean towards does well in their land and sinks when the other does,
## then settles back to how the last few games left them. Someone let down
## three games running changes sides. When the game is close (both players a
## land away from winning it) the whole land gets restless: more pacing and
## fretting, less rest and goofing.

const R = preload("res://core/rules.gd")
const Act = XoriaVillagerFigure.Act
const Quirk = XoriaVillagerLives.Quirk

enum Plan { STROLL, WORK, REST, CHAT, LOOK, PLAY, GAZE, VISIT, HOME }

## Seconds for each need to grow from nothing to pressing.
const WORK_GROWS := 26.0
const REST_GROWS := 75.0
const COMPANY_GROWS := 45.0
const CURIOSITY_GROWS := 90.0
const WANDERLUST_GROWS := 600.0
## Away from home, how long before they miss it as much as anything.
const HOMESICK_GROWS := 26.0
## How long a mood takes to settle, in seconds.
const MOOD_SETTLES := 60.0
## How many games they remember, and how many let-downs in a row turn them.
const REMEMBERS := 5
const LET_DOWNS := 3
## The shy wait this long after a mark before they come.
const SHY_WAITS := 9.0

var person := ""
var friend := ""
var quirks: Array = []
var job: Array = XoriaVillagerLives.HANDS
## The player they lean towards.
var likes := R.CROSS
## From -1 (gloomy) to 1 (delighted).
var mood := 0.0
## What the last games in their land were to them, oldest first: 1 the player
## they lean towards won it, -1 the other did, 0 neither.
var recent: Array[int] = []

var work := 0.0
var rest := 0.0
var company := 0.0
var curiosity := 0.0
var wanderlust := 0.0
var homesick := 0.0
## Whether they are in another land than their own, and whether they could leave it
## at all (they can't where there is no walk map).
var away := false
var can_roam := false
var plan := Plan.STROLL
## What they do for their land besides (XoriaVillagerLives.Chore).
var chores: Array = []
## From 0 (calm) to 1 (the game hangs on the next land): how close the game
## is, which XoriaVillagers works out from the lands won.
var restless := 0.0
## The mark they mean to go and see, as a move (-1 for none).
var to_see := -1
var _shy_for := 0.0


func _init(land: String = "", who: String = "", rng: RandomNumberGenerator = null) -> void:
	person = who
	var life: Array = (XoriaVillagerLives.LIVES.get(land, {}) as Dictionary).get(who, [])
	if not life.is_empty():
		quirks = [life[0], life[1]]
		friend = life[2]
		likes = life[3]
		job = life[4]
	chores = XoriaVillagerLives.chores(land, who)
	if rng:
		work = rng.randf()
		rest = rng.randf() * 0.7
		company = rng.randf()
		curiosity = rng.randf() * 0.4
		wanderlust = rng.randf()


func has(quirk: Quirk) -> bool:
	return quirk in quirks


func does(chore: XoriaVillagerLives.Chore) -> bool:
	return chore in chores


# --- Needs, and what to do next --------------------------------------------------

func live(delta: float) -> void:
	work = minf(work + delta / WORK_GROWS * (1.8 if has(Quirk.DILIGENT) else 1.0), 1.5)
	rest = minf(rest + delta / REST_GROWS * (1.8 if has(Quirk.NAPPER) else 1.0), 1.5)
	company = minf(company + delta / COMPANY_GROWS * (2.0 if has(Quirk.CHATTER) else 1.0), 1.5)
	curiosity = minf(curiosity + delta / CURIOSITY_GROWS, 1.5)
	wanderlust = minf(wanderlust + delta / WANDERLUST_GROWS * _footloose(), 1.5)
	homesick = minf(homesick + delta / HOMESICK_GROWS, 2.0) if away else 0.0
	_shy_for = maxf(_shy_for - delta, 0.0)
	mood = lerpf(mood, usual_mood(), 1.0 - exp(-delta / MOOD_SETTLES))


## How readily they leave home, by their quirks.
func _footloose() -> float:
	var much := 1.0
	for quirk: Quirk in quirks:
		match quirk:
			Quirk.RACER, Quirk.CHATTER, Quirk.GREETER, Quirk.COLLECTOR:
				much *= 1.4
			Quirk.ELDER, Quirk.SHY, Quirk.DILIGENT:
				much *= 0.75
	return much


## Decides what to do next, and starts on it. night and marks (how many marks
## their land has) change what they are drawn to; chance breaks ties.
func decide(night: bool, marks: int, rng: RandomNumberGenerator) -> Plan:
	var pull := pulls(night, marks)
	var best := Plan.STROLL
	var most := -1.0
	for p: Plan in pull:
		var s: float = pull[p] * rng.randf_range(0.75, 1.25)
		if s > most:
			most = s
			best = p
	plan = best
	match best:
		Plan.WORK: work = 0.0
		Plan.REST: rest = 0.0
		Plan.CHAT: company = 0.0
		Plan.LOOK: curiosity = 0.0
		Plan.PLAY: company *= 0.5
		Plan.STROLL: work += 0.15
		Plan.VISIT: wanderlust = 0.0
	return best


## How strongly each thing draws them right now.
func pulls(night: bool, marks: int) -> Dictionary:
	var glad := maxf(mood, 0.0)
	# A close game keeps them on their feet: pacing, not resting or goofing.
	var calm := 1.0 - restless
	return {
		Plan.STROLL: 0.42 + 0.6 * restless,
		# Their work is at home.
		Plan.WORK: 0.0 if away else work * (0.5 if night else 1.0) * (1.0 - 0.5 * restless),
		Plan.REST: rest * (1.6 if night else 0.9) * (1.0 - 0.7 * restless),
		Plan.CHAT: company * (1.2 if night else 0.8),
		# Only when there is a mark to see, and the shy only once it is quiet.
		Plan.LOOK: curiosity * 1.3 if to_see >= 0 and _shy_for <= 0.0 else 0.0,
		# The fuller the land, the more they goof about.
		Plan.PLAY: (0.12 + 0.06 * marks + 0.4 * glad + (0.25 if has(Quirk.SHOW_OFF) else 0.0)) \
			* (0.4 + 0.6 * calm),
		Plan.GAZE: 1.1 if night and has(Quirk.STARGAZER) else 0.0,
		# Few go visiting at night, or when the game hangs on the next land.
		Plan.VISIT: wanderlust * (0.45 if night else 1.0) * (1.0 - 0.6 * restless) \
			if can_roam and not away else 0.0,
		Plan.HOME: homesick * (1.5 if night else 1.1) if away else 0.0,
	}


## What a plan looks like once they are there: poses gone through in turn.
func poses(rng: RandomNumberGenerator) -> Array:
	match plan:
		Plan.WORK:
			return job
		Plan.REST:
			return [Act.NAP] if has(Quirk.NAPPER) or rng.randf() < 0.3 else [Act.SIT]
		Plan.LOOK:
			if has(Quirk.NAPPER):
				return [Act.NAP]
			if has(Quirk.COLLECTOR):
				return [Act.WORK, Act.WORK, Act.STAND]
			return [Act.STAND, Act.POINT, Act.STAND]
		Plan.PLAY:
			return [Act.DANCE] if mood >= -0.3 else [Act.SULK]
		Plan.GAZE:
			return [Act.SIT, Act.SIT, Act.POINT]
	if mood < -0.55:
		return [Act.SULK]
	if restless >= 0.5:
		# Can't keep still: fret, look up, fret.
		return [Act.WORRY, Act.STAND] if has(Quirk.WORRIER) or rng.randf() < restless * 0.6 \
			else [Act.STAND, Act.POINT]
	return [Act.STAND]


## How long they keep at it, in seconds; shorter in a close game.
func spell(rng: RandomNumberGenerator) -> float:
	return _spell(rng) * (1.0 - 0.45 * restless)


func _spell(rng: RandomNumberGenerator) -> float:
	match plan:
		Plan.WORK:
			return rng.randf_range(6.0, 12.0)
		Plan.REST, Plan.GAZE:
			return rng.randf_range(8.0, 16.0)
		Plan.CHAT, Plan.VISIT:
			return rng.randf_range(6.0, 10.0)
		Plan.LOOK, Plan.PLAY:
			return rng.randf_range(4.0, 7.0)
	return rng.randf_range(1.0, 3.5)


## A chat with a friend: warm when they lean the same way, an argument when
## they don't and either of them is out of sorts. The second one to speak is
## a beat behind.
func chat(other: XoriaVillagerMind, first: bool, from_afar := false) -> Array:
	# Someone from another land is greeted, shown about and waved at again.
	var talk := [Act.WAVE, Act.POINT, Act.STAND, Act.WAVE] if from_afar \
		else [Act.STAND, Act.WAVE, Act.STAND, Act.CLAP]
	if likes != other.likes and minf(mood, other.mood) < -0.1:
		talk = [Act.POINT, Act.SULK, Act.POINT, Act.STAND]
	if not first:
		talk.push_front(talk.pop_back())
	return talk


# --- The game --------------------------------------------------------------------

## A mark went down in their land.
func saw_mark(mv: int, by: int) -> void:
	to_see = mv
	curiosity += 0.35
	if has(Quirk.SHY):
		_shy_for = SHY_WAITS
		curiosity += 0.5
	if by != R.NONE:
		_feel(0.1 if by == likes else -0.07)


## What they do on reaching a new mark.
func at_mark(by: int, rng: RandomNumberGenerator) -> Array:
	if has(Quirk.FAN) and by != R.NONE and by != likes:
		return [Act.SULK]
	if has(Quirk.SHOW_OFF):
		return [Act.WAVE, Act.DANCE]
	if has(Quirk.POINTER):
		return [Act.POINT, Act.CHEER]
	if has(Quirk.ELDER) or mood < -0.4:
		return [Act.CLAP]
	return [[Act.CHEER], [Act.CHEER, Act.CLAP], [Act.CHEER, Act.DANCE], [Act.WAVE, Act.CHEER]][rng.randi() % 4]


## Their land was won.
func saw_land_won(owner: int) -> void:
	if owner == R.CROSS or owner == R.RING:
		_feel(0.5 if owner == likes else -0.45)


## What they do about it: [poses, seconds].
func at_win(owner: int) -> Array:
	var ours := owner == likes or owner == R.NONE
	if has(Quirk.GRUMBLER):
		return [[Act.SULK], 6.0]
	if has(Quirk.ELDER):
		return [[Act.CLAP], 5.0]
	if has(Quirk.FAN) and not ours:
		return [[Act.SULK], 7.0]
	if has(Quirk.DANCER):
		return [[Act.DANCE], 9.0]
	return [[Act.CHEER, Act.DANCE], 6.0] if ours else [[Act.CLAP], 3.0]


## A game is over: they remember how it went in their land.
func remember(land_owner: int) -> void:
	var was := 0
	if land_owner == R.CROSS or land_owner == R.RING:
		was = 1 if land_owner == likes else -1
	recent.append(was)
	while recent.size() > REMEMBERS:
		recent.pop_front()
	if not has(Quirk.FAN) and recent.size() >= LET_DOWNS \
			and recent.slice(-LET_DOWNS).all(func(r: int) -> bool: return r < 0):
		# Let down once too often. A true fan never turns.
		likes = R.RING if likes == R.CROSS else R.CROSS
		recent.clear()


## A new game: yesterday's marks are gone, the feeling stays.
func new_game() -> void:
	to_see = -1
	_shy_for = 0.0


## The mood they settle back to: how the games they remember went.
func usual_mood() -> float:
	if recent.is_empty():
		return 0.0
	var sum := 0
	for r in recent:
		sum += r
	return 0.4 * sum / recent.size()


func _feel(by: float) -> void:
	mood = clampf(mood + by * (1.6 if has(Quirk.FAN) else 1.0), -1.0, 1.0)


# --- Memory ----------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"likes": likes, "mood": snappedf(mood, 0.01), "recent": recent.duplicate()}


## Takes back what was saved; anything odd in it is left as it was.
func from_dict(d: Dictionary) -> void:
	var l: Variant = d.get("likes")
	if (l is float or l is int) and int(l) in [R.CROSS, R.RING]:
		likes = int(l)
	var m: Variant = d.get("mood")
	if m is float or m is int:
		mood = clampf(float(m), -1.0, 1.0)
	var past: Variant = d.get("recent")
	if past is Array:
		recent.clear()
		for r: Variant in (past as Array).slice(-REMEMBERS):
			if r is float or r is int:
				recent.append(clampi(int(r), -1, 1))
