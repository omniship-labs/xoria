class_name XoriaFlightRoutes
extends Resource
## Flight routes drawn by hand in the flight editor
## (tools/flights/flight_editor.tscn), saved in game/camera/flight_routes.tres.
## A flight with no drawn route finds its own way.

const PATH := "res://game/camera/flight_routes.tres"
## A dot's height or tilt left to the drone.
const AUTO := -1000.0

## "from>to" (land numbers 0 to 8) -> the points the drone passes on the way,
## over the ground in board space (x, z), in flying order. The two play views'
## own spots are not listed.
@export var routes: Dictionary = {}
## "from>to" -> one Vector3 for each point of the route: the height over the
## ground there (metres) and the tilt (degrees, below level is negative). AUTO
## leaves either to the drone. (The third number was a speed; see legs.)
@export var tweaks: Dictionary = {}
## "from>to" -> for each point of the route, the place on the ground (x, z) the
## camera looks at as it passes, or NO_AIM to look the way it flies.
@export var aims: Dictionary = {}
## "from>to" -> one Vector3 for each stretch (one more than there are points):
## its speed (1 is the drone's own), how it turns (a TURN_ value) and the sum of
## OTHER_WAY and REVERSE where set.
@export var legs: Dictionary = {}
const NO_AIM := Vector2(AUTO, AUTO)
const PLAIN_LEG := Vector3(1.0, 0.0, 0.0)
## Turns with the path, or from the heading at the start of the stretch to the
## one at its end: early in the stretch, all along it, or late.
enum { TURN_PATH, TURN_EARLY, TURN_STEADY, TURN_LATE }
## Turns the other way round; flies backwards, facing where it came from.
const OTHER_WAY := 1
const REVERSE := 2


## Land number -> how its playing view is moved from the automatic one:
## Vector4(east, south (metres), distance (times), tilt (degrees, more is
## further down)). Relative, so it holds on every screen shape.
@export var views: Dictionary = {}
## Land number -> the banks of mist over its playing view: (east, south, radius
## in metres, thickness 0 to 1) each, for every screen shape.
@export var mist: Dictionary = {}
## How thick the mist lies round the land in play (0 is none, 1 thickest).
@export var surround := 0.6
## How much further than the land itself stays clear of it (metres).
@export var surround_radius := 1.0
const PLAIN_VIEW := Vector4(0.0, 0.0, 1.0, 0.0)
## What upright screens (phones) have of their own, on top of the rest: a path
## or a view not drawn here is the same as on a wide screen.
@export var phone: Resource


## The layer for upright screens, made when first asked for.
func upright_layer() -> XoriaFlightRoutes:
	if phone == null:
		phone = XoriaFlightRoutes.new()
	return phone


## Whether a route was drawn from one land to the other, either way.
func has_route(from: int, to: int) -> bool:
	return routes.has(key(from, to)) or routes.has(key(to, from))


## Where the route from one land to another is read on a screen that is upright
## or not.
func for_flight(upright: bool, from: int, to: int) -> XoriaFlightRoutes:
	if upright and phone and (phone as XoriaFlightRoutes).has_route(from, to):
		return phone
	return self


## Where a land's view is read.
func for_view(upright: bool, land: int) -> XoriaFlightRoutes:
	if upright and phone and (phone as XoriaFlightRoutes).views.has(land):
		return phone
	return self


func view_of(land: int) -> Vector4:
	return views.get(land, PLAIN_VIEW)


func set_view(land: int, change: Vector4) -> void:
	if change.is_equal_approx(PLAIN_VIEW):
		views.erase(land)
	else:
		views[land] = change


func mist_of(land: int) -> PackedVector4Array:
	return mist.get(land, PackedVector4Array()).duplicate()


func set_mist(land: int, spots: PackedVector4Array) -> void:
	if spots.is_empty():
		mist.erase(land)
	else:
		mist[land] = spots.duplicate()


static func load_saved() -> XoriaFlightRoutes:
	if ResourceLoader.exists(PATH):
		var saved := load(PATH) as XoriaFlightRoutes
		if saved:
			return saved
	return XoriaFlightRoutes.new()


static func key(from: int, to: int) -> String:
	return "%d>%d" % [from, to]


## The route from one land to another: its own, else the way back's in
## reverse, else empty.
func route(from: int, to: int) -> PackedVector2Array:
	if routes.has(key(from, to)):
		return routes[key(from, to)].duplicate() # the caller may change it
	var back: PackedVector2Array = routes.get(key(to, from), PackedVector2Array()).duplicate()
	back.reverse()
	return back


## The height and tilt at each point of route(from, to).
func tweak(from: int, to: int) -> PackedVector3Array:
	var back := _is_back(from, to)
	var k := key(to, from) if back else key(from, to)
	var out: PackedVector3Array = tweaks.get(k, PackedVector3Array()).duplicate()
	var size: int = routes.get(k, PackedVector2Array()).size()
	while out.size() < size:
		out.append(Vector3(AUTO, AUTO, 1.0))
	out.resize(size)
	if back:
		out.reverse()
	return out


## Where the camera looks from each point of route(from, to).
func aim(from: int, to: int) -> PackedVector2Array:
	var back := _is_back(from, to)
	var k := key(to, from) if back else key(from, to)
	var out: PackedVector2Array = aims.get(k, PackedVector2Array()).duplicate()
	var size: int = routes.get(k, PackedVector2Array()).size()
	while out.size() < size:
		out.append(NO_AIM)
	out.resize(size)
	if back:
		out.reverse()
	return out


## The speed and turning of each stretch of route(from, to), one more than its
## points; empty if there is no route.
func leg(from: int, to: int) -> PackedVector3Array:
	var back := _is_back(from, to)
	var k := key(to, from) if back else key(from, to)
	var size: int = routes.get(k, PackedVector2Array()).size()
	var out: PackedVector3Array = legs.get(k, PackedVector3Array()).duplicate()
	if size == 0:
		return PackedVector3Array()
	# A route saved with a speed at each point keeps it on the stretch before.
	if out.is_empty():
		for t: Vector3 in tweaks.get(k, PackedVector3Array()):
			out.append(Vector3(t.z, 0.0, 0.0))
	while out.size() < size + 1:
		out.append(PLAIN_LEG)
	out.resize(size + 1)
	if back:
		out.reverse()
	return out


func _is_back(from: int, to: int) -> bool:
	return not routes.has(key(from, to))


func set_route(from: int, to: int, points: PackedVector2Array,
		settings: PackedVector3Array = PackedVector3Array(),
		looks: PackedVector2Array = PackedVector2Array(),
		stretches: PackedVector3Array = PackedVector3Array()) -> void:
	var k := key(from, to)
	if points.is_empty():
		for book: Dictionary in [routes, tweaks, aims, legs]:
			book.erase(k)
	else:
		routes[k] = points.duplicate()
		tweaks[k] = settings.duplicate()
		aims[k] = looks.duplicate()
		legs[k] = stretches.duplicate()
