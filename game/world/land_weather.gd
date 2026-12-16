class_name XoriaLandWeather
extends RefCounted
## Each land's weather (falling snow, loose pine needles, drifting petals,
## blowing dust) runs only while the camera is down at that land: the land in
## play, the land a flight arrives at, or the land under the drone in free
## flight. From the zoomed-out view of the whole board no land has weather.
##
## Effects that belong to one thing on a land (a waterfall's spray and mist,
## a chimney's smoke, a peak's snow plume, night lights) are not weather and
## keep running wherever the camera is.
##
## Everything here is in board space (metres, the board's own axes).

const G = preload("res://game/world/board_geometry.gd")

## Particle nodes whose names start with one of these are weather.
const WEATHER_NAMES: Array[String] = [
	"snowfall", "spindrift", "loose_needles", "petals_", "drifting_dust", "dust_devil",
]

## The weather particles of each land, by land.
var _weather := {}
## The land whose weather runs now, or -1.
var active := -1


static func is_weather(node: Node) -> bool:
	if not node is GPUParticles3D:
		return false
	var name := String(node.name)
	for prefix in WEATHER_NAMES:
		if name.begins_with(prefix):
			return true
	return false


## Collects a land's weather and stops it until the camera comes near.
func add_land(land: int, land_root: Node) -> void:
	var found: Array[GPUParticles3D] = []
	for p: GPUParticles3D in land_root.find_children("*", "GPUParticles3D", true, false):
		if is_weather(p):
			p.emitting = false
			found.append(p)
	if not found.is_empty():
		_weather[land] = found


func particles(land: int) -> Array[GPUParticles3D]:
	var out: Array[GPUParticles3D] = []
	out.assign(_weather.get(land, []))
	return out


## The land under the middle of the view, when the camera is closer to that
## ground than reach; -1 when it is higher up or looks off the board.
static func land_near(eye: Vector3, forward: Vector3, reach: float) -> int:
	var ground := Vector3(eye.x, 0.0, eye.z)
	if forward.y < -0.05 and eye.y > 0.0:
		ground = eye + forward * (eye.y / -forward.y)
	if eye.distance_to(ground) > reach:
		return -1
	return G.land_at_point(ground)


## Starts the weather of one land (-1 for none) and lets the rest die away.
## Weather that starts is filled in at once, so it is already falling when the
## camera arrives; weather that stops lets its last flakes fall.
func set_active(land: int) -> void:
	if land == active:
		return
	active = land
	for l: int in _weather:
		for p: GPUParticles3D in _weather[l]:
			if not is_instance_valid(p):
				continue
			if l == land:
				p.restart()
				p.emitting = true
			else:
				p.emitting = false
