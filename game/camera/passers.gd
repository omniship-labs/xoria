class_name XoriaPassers
extends RefCounted
## Keeps the drone out of the villagers and animals (issue #570). The flight's
## way and the drone's floor only know the land, which never moves; whoever
## walks about on it is looked at here, every frame.
##
## The drone rises over them: up is always free, while a swerve could end in a
## wall. How far is worked out from where everyone stands right now, as a hill
## that is as high as it must be over each of them and runs out softly all
## round. So it needs no memory, can't be surprised by someone who walks into
## the way, and lifts and sinks without a jolt. The hills reach further along
## the way the drone flies, the faster it goes, and only a little to the side,
## so those who merely stand beside its way leave it low.

## Room between the drone and the top of whoever it flies over, and beside
## them on top of half its own width (metres).
const CLEAR := 0.35
const BODY := XoriaFreeFlight.BODY
const SPARE := 0.1
## The rise starts this long before the drone is over someone, in seconds, and
## never nearer to them than ASIDE, nor further than FURTHEST (metres).
const RISE_SECONDS := 1.0
const ASIDE := 1.1
const FURTHEST := 6.0
## To the side it looks this much further for every metre ahead, so that someone
## round the next bend doesn't come as a surprise.
const FANS_OUT := 0.4
## No one further off than this on top of the reach can matter: half a whale and
## the height of the tallest (metres).
const WIDEST := 4.0
## How softly the rise begins for someone the drone only just clears (metres).
const ROUND := 0.7
## Someone up on a roof or a ledge counts from this far under their feet, so a
## drone passing below stays below (metres).
const BELOW := 0.9

var villagers: XoriaVillagers
var animals: XoriaAnimals


## How far the drone must rise above `at` (board space), flying at `velocity`
## (metres a second, only x and z count).
func lift(at: Vector3, velocity := Vector3.ZERO) -> float:
	var flat := Vector2(velocity.x, velocity.z)
	var pace := flat.length()
	var along := clampf(pace * RISE_SECONDS, ASIDE, FURTHEST)
	var way := flat / pace if pace > 0.001 else Vector2.RIGHT
	# Blended so that two hills close together join without a crease, and never
	# lower than the higher of them.
	var sum := 0.0
	# Most of them are nowhere near: told apart by this alone, for speed.
	var near := (along + WIDEST) * (along + WIDEST)
	if villagers:
		for i in villagers.figures.size():
			if villagers.standing_at(i).distance_squared_to(at) < near \
					and villagers.figures[i].visible and i != villagers.borrowed:
				sum += pow(_hill(at, villagers.body(i), way, along), 4.0)
	if animals:
		for i in animals.figures.size():
			# Flocks part round the drone instead (flock.gdshader).
			var fig := animals.figures[i]
			if fig.position.distance_squared_to(at) < near and fig.visible and not fig.is_flock:
				sum += pow(_hill(at, animals.body(i), way, along), 4.0)
	return pow(sum, 0.25)


## The rise one of them asks for. body: x, feet, z and how wide (half), and top.
static func _hill(at: Vector3, body: Body, way: Vector2, along: float) -> float:
	var off := Vector2(body.feet.x - at.x, body.feet.z - at.z)
	var wide := body.wide + BODY + SPARE
	# How much too low the drone is, easing in from nothing.
	var short := body.top + CLEAR - at.y
	if short <= -ROUND:
		return 0.0
	if short < ROUND:
		short = (short + ROUND) * (short + ROUND) / (4.0 * ROUND)
	var ahead := maxf(absf(off.dot(way)) - wide, 0.0)
	var aside := maxf(absf(off.cross(way)) - wide, 0.0)
	var far := Vector2(ahead / along, aside / (ASIDE + ahead * FANS_OUT)).length()
	if far >= 1.0:
		return 0.0
	var near := 1.0 - far * far * far * (far * (far * 6.0 - 15.0) + 10.0)
	return short * near * smoothstep(body.feet.y - BELOW, body.feet.y - CLEAR, at.y)


## The room someone takes up: where they stand, half their width, and the
## height of their top, hat, raised arms and leaps included.
class Body:
	var feet: Vector3
	var wide: float
	var top: float

	func _init(at: Vector3, half: float, head: float) -> void:
		feet = at
		wide = half
		top = head
