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
## ground there (metres), the tilt (degrees, below level is negative) and the
## speed (1 is the drone's own). AUTO leaves height or tilt to the drone.
@export var tweaks: Dictionary = {}


## Land number -> how its playing view is moved from the automatic one:
## Vector4(east, south (metres), distance (times), tilt (degrees, more is
## further down)). Relative, so it holds on every screen shape.
@export var views: Dictionary = {}
const PLAIN_VIEW := Vector4(0.0, 0.0, 1.0, 0.0)


func view_of(land: int) -> Vector4:
	return views.get(land, PLAIN_VIEW)


func set_view(land: int, change: Vector4) -> void:
	if change.is_equal_approx(PLAIN_VIEW):
		views.erase(land)
	else:
		views[land] = change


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
		return routes[key(from, to)]
	var back: PackedVector2Array = routes.get(key(to, from), PackedVector2Array()).duplicate()
	back.reverse()
	return back


## The height, tilt and speed at each point of route(from, to).
func tweak(from: int, to: int) -> PackedVector3Array:
	var back := not routes.has(key(from, to))
	var k := key(to, from) if back else key(from, to)
	var out: PackedVector3Array = tweaks.get(k, PackedVector3Array()).duplicate()
	var size: int = routes.get(k, PackedVector2Array()).size()
	while out.size() < size:
		out.append(Vector3(AUTO, AUTO, 1.0))
	out.resize(size)
	if back:
		out.reverse()
	return out


func set_route(from: int, to: int, points: PackedVector2Array,
		settings: PackedVector3Array = PackedVector3Array()) -> void:
	if points.is_empty():
		routes.erase(key(from, to))
		tweaks.erase(key(from, to))
	else:
		routes[key(from, to)] = points.duplicate()
		tweaks[key(from, to)] = settings.duplicate()
