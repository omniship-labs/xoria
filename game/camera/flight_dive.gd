class_name XoriaFlightDive
extends RefCounted
## Which way a flight between lands takes under the pirate cove's water, and how
## fast it goes there: the dip that the first flight of a game to cross the bay
## takes. XoriaFlightPath flies it, XoriaSeaRoom knows the room there is.

## The share of the flight the way through takes. It lies half way through the
## flight's time, or up to this much later or sooner if the way there is the
## longer part or the way on.
const THROUGH := 0.32
const LATER := 0.09
## The drone is down from the first play view this much sooner than it goes in,
## and sets off up into the next this much after it comes out.
const SPARE := 0.02
## It takes this much longer than the same flight without the dip (seconds), and
## is well under water for at least this long.
const SECONDS := 3.0
const LEAST_UNDER := 1.1
const WELL_UNDER := -0.2
## How much further it may go than straight across: this many times, and metres.
const DETOUR := 1.15
const DETOUR_MORE := 6.5
## It never turns further than this where it goes in or comes out (degrees), and
## would rather go this much further than turn right round (metres).
const SHARPEST := 120.0
const TURNING := 5.0
## The ways it tries out, best first.
const TRIES := 12
const ALIKE := 0.45
## Never pulled harder than this to any side (metres a second, each second).
const MOST_PULL := 72.0
## It starts going down and is up again this far outside the way through (metres).
const LEAD := 1.6
## And flies straight on for this far before it goes in and after it comes out.
const RUN := 1.0
## It looks along its way through the water, a little down (degrees), and this
## much of the way with it as it goes down and comes up.
const LOOK := -4.0
const LOOKS_ALONG := 0.45


## The ways through the bay worth trying from one play view's spot to another's:
## each as the place it goes in and the place it comes out, best first.
static func ways(sea: XoriaSeaRoom, a: Vector2, b: Vector2) -> Array[PackedVector2Array]:
	var straight := a.distance_to(b)
	var found: Array[PackedVector2Array] = []
	var costs := {}
	for i in range(0, sea.lanes.size(), 2):
		for turned in 2:
			var into := sea.lanes[i + turned]
			var out := sea.lanes[i + 1 - turned]
			var far := a.distance_to(into) + into.distance_to(out) + out.distance_to(b)
			if far > straight * DETOUR + DETOUR_MORE:
				continue
			var one := absf((into - a).angle_to(out - into))
			var two := absf((out - into).angle_to(b - out))
			if maxf(one, two) > deg_to_rad(SHARPEST):
				continue
			var way := PackedVector2Array([into, out])
			costs[way] = far + TURNING * (2.0 - cos(one) - cos(two))
			found.append(way)
	found.sort_custom(func(p: PackedVector2Array, q: PackedVector2Array) -> bool: return costs[p] < costs[q])
	# Ways that hardly differ do no better where one doesn't fit.
	var best: Array[PackedVector2Array] = []
	for way in found:
		if best.size() < TRIES and best.all(func(p: PackedVector2Array) -> bool:
				return p[0].distance_to(way[0]) + p[1].distance_to(way[1]) > ALIKE):
			best.append(way)
	return best


## When in the flight (0 to 1) the drone goes in and comes out, if that is at
## `into` and `out` of its way.
static func times(into: float, out: float) -> Vector2:
	var middle := 0.5 + LATER * (into - (1.0 - out)) / maxf(into + 1.0 - out, 0.001)
	return Vector2(middle - THROUGH * 0.5, middle + THROUGH * 0.5)


## How far along its way (0 to 1) the drone is at each step of the flight, so
## that it is at `into` and `out` of its way at those times: one
## speed for each of the three parts, easing from one to the next. Empty if no
## such flight runs smoothly forward.
static func pace(into: float, out: float, at: Vector2, steps: int) -> PackedFloat32Array:
	var rows: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for i in steps:
		var u := (i + 0.5) / steps
		rows[0 if u < at.x else (1 if u < at.y else 2)] += _parts(u, at)
	# The speeds that cover each part's way in its time.
	var sums := Basis(rows[0], rows[1], rows[2]).transposed()
	if absf(sums.determinant()) < 0.001:
		return PackedFloat32Array()
	var speeds := sums.inverse() * Vector3(into, out - into, 1.0 - out)
	if minf(speeds.x, minf(speeds.y, speeds.z)) <= 0.0:
		return PackedFloat32Array()
	var along := PackedFloat32Array([0.0])
	for i in steps:
		along.append(along[i] + _parts((i + 0.5) / steps, at).dot(speeds))
	return along


## How much of each part's speed the drone has at u of the flight, easing in at
## the start and out at the end like every camera move.
static func _parts(u: float, at: Vector2) -> Vector3:
	var ease_in := smoothstep(0.0, XoriaCameraRig.EASE_SHARE, u) * smoothstep(0.0, XoriaCameraRig.EASE_SHARE, 1.0 - u)
	var second := smoothstep(at.x - 0.12, at.x + 0.02, u)
	var third := smoothstep(at.y - 0.02, at.y + 0.12, u)
	return Vector3(1.0 - second, second - third, third) * ease_in
