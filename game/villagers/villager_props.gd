class_name XoriaVillagerProps
extends Node3D
## What villagers leave behind round the marks (Game design, Villagers,
## Quirks): the baker's loaf at the foot of a new mark, the petals an orchard
## keeper shakes down over it, and the small reed boat a ferry-keeper lets drift
## past it. Lives beside the villagers, in board space. Loaves and petals stay
## until a new game; a boat drifts by and goes.
##
## The maths (where a petal is as it falls, where a boat is on its way) is in
## static functions, tested headless.

## Loaves kept in one land at most: one per field.
const LOAVES_PER_LAND := 9
## Petals in one fall, how far round the mark they come down (metres), how
## high they start over it and how fast they fall (metres per second).
const PETALS := 28
const PETAL_SPREAD := 0.95
const PETAL_FROM := 1.6
const PETAL_FALL := 0.42
## Falls kept at once; the oldest goes first.
const FALLS := 12
## A reed boat drifts this fast (metres per second), and takes this long to
## sink out of sight at the end.
const DRIFT := 0.32
const SINKS := 1.5

const LOAF_COLOUR := Color(0.72, 0.45, 0.2)
const CRUST_COLOUR := Color(0.86, 0.64, 0.36)
const PETAL_COLOURS := [Color(1.0, 0.8, 0.86), Color(1.0, 0.9, 0.93), Color(0.98, 0.72, 0.8)]
const REED_COLOUR := Color(0.74, 0.64, 0.38)

var reduced_motion := false
## Each loaf, with the land it lies in and the mark it was left for.
var loaves: Array[MeshInstance3D] = []
var _loaf_land := PackedInt32Array()
var _loaf_move := PackedInt32Array()
## Each fall of petals: {node, move, seeds (Array of [offset, start height,
## phase]), ground, age}.
var falls: Array[Dictionary] = []
## Each boat on its way: {node, from, to, age, last}.
var boats: Array[Dictionary] = []

static var _loaf_mesh: Mesh
static var _boat_mesh: Mesh
static var _petal_mesh: QuadMesh


func _init() -> void:
	name = "VillagerProps"


# --- Loaves -----------------------------------------------------------------------

## A loaf on the ground at a point, its long side across heading.
func leave_loaf(mv: int, at: Vector3, heading: float) -> MeshInstance3D:
	@warning_ignore("integer_division")
	var land := mv / 9
	var kept := 0
	for l in _loaf_land:
		kept += 1 if l == land else 0
	if kept >= LOAVES_PER_LAND:
		for i in loaves.size():
			if _loaf_land[i] == land:
				loaves[i].queue_free()
				loaves.remove_at(i)
				_loaf_land.remove_at(i)
				_loaf_move.remove_at(i)
				break
	var loaf := MeshInstance3D.new()
	loaf.name = "Loaf%d" % loaves.size()
	loaf.mesh = loaf_mesh()
	loaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loaf.transform = Transform3D(Basis(Vector3.UP, heading), at)
	add_child(loaf)
	loaves.append(loaf)
	_loaf_land.append(land)
	_loaf_move.append(mv)
	return loaf


## A round-ended country loaf with a paler slashed top, about 22 cm long.
static func loaf_mesh() -> Mesh:
	if _loaf_mesh:
		return _loaf_mesh
	var crust := StandardMaterial3D.new()
	crust.albedo_color = LOAF_COLOUR
	crust.roughness = 1.0
	var top := StandardMaterial3D.new()
	top.albedo_color = CRUST_COLOUR
	top.roughness = 1.0
	var st := SurfaceTool.new()
	var body := SphereMesh.new()
	body.radius = 0.06
	body.height = 0.09
	body.radial_segments = 12
	body.rings = 6
	var arrays := body.get_mesh_arrays()
	var mesh := ArrayMesh.new()
	# Stretched into a loaf, sitting on the ground.
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var v := verts[i]
		verts[i] = Vector3(v.x * 1.9, maxf(v.y, -0.02) + 0.03, v.z * 1.15)
		norms[i] = Vector3(norms[i].x / 1.9, norms[i].y, norms[i].z / 1.15).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, XoriaPaintedMaterial.painted(crust))
	# Three pale slashes across the top.
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var x := (k - 1) * 0.045
		var y := 0.077
		var a := Vector3(x - 0.012, y, -0.035)
		var b := Vector3(x + 0.012, y, -0.035)
		var c := Vector3(x + 0.02, y, 0.035)
		var d := Vector3(x - 0.004, y, 0.035)
		st.set_normal(Vector3.UP)
		for p: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(p)
	st.set_material(XoriaPaintedMaterial.painted(top))
	_loaf_mesh = st.commit(mesh)
	return _loaf_mesh


# --- Petals -----------------------------------------------------------------------

## A puff of petals over a point, to settle on the ground (ground: its height).
func drop_petals(mv: int, over: Vector3, ground: float, seed_value: int = 0) -> Dictionary:
	if falls.size() >= FALLS:
		(falls[0].node as Node).queue_free()
		falls.remove_at(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var seeds := []
	for i in PETALS:
		var r := sqrt(rng.randf()) * PETAL_SPREAD
		var a := rng.randf() * TAU
		seeds.append([Vector2(cos(a) * r, sin(a) * r), PETAL_FROM + rng.randf() * 0.7, rng.randf() * TAU])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = petal_mesh()
	mm.instance_count = PETALS
	for i in PETALS:
		mm.set_instance_color(i, PETAL_COLOURS[i % PETAL_COLOURS.size()])
	var node := MultiMeshInstance3D.new()
	node.name = "Petals%d" % falls.size()
	node.multimesh = mm
	node.position = Vector3(over.x, 0.0, over.z)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var fall := {"node": node, "move": mv, "seeds": seeds, "ground": ground, "age": 0.0}
	falls.append(fall)
	_place_petals(fall)
	return fall


## Where a petal is at age t seconds after the puff, relative to the point over
## the mark: it flutters down, swaying, and lies flat once down.
static func petal_at(petal_seed: Array, ground: float, t: float, calm: bool = false) -> Transform3D:
	var off: Vector2 = petal_seed[0]
	var from: float = ground + float(petal_seed[1])
	var phase: float = petal_seed[2]
	var fall := PETAL_FALL * (0.7 if calm else 1.0)
	var rest := ground + 0.012
	# Seconds until it is down; after that it lies where it came to rest.
	var lands := (from - rest) / fall
	var down := t >= lands
	var s := minf(t, lands)
	var sway := 0.0 if calm else 0.12
	var at := off + Vector2(sin(s * 1.7 + phase), cos(s * 1.3 + phase * 0.7)) * sway
	var spin := phase + s * (0.6 if calm else 2.4)
	var tilt := 0.0 if down else sin(t * 3.0 + phase) * 0.9
	var b := Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, -PI * 0.5 + tilt)
	return Transform3D(b, Vector3(at.x, maxf(from - s * fall, rest), at.y))


## True once every petal of a fall is down.
static func all_down(seeds: Array, ground: float, t: float, calm: bool = false) -> bool:
	for s: Array in seeds:
		if petal_at(s, ground, t, calm).origin.y > ground + 0.013:
			return false
	return true


static func petal_mesh() -> QuadMesh:
	if _petal_mesh:
		return _petal_mesh
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.roughness = 1.0
	_petal_mesh = QuadMesh.new()
	_petal_mesh.size = Vector2(0.045, 0.035)
	_petal_mesh.material = look
	return _petal_mesh


func _place_petals(fall: Dictionary) -> void:
	var mm: MultiMesh = (fall.node as MultiMeshInstance3D).multimesh
	var seeds: Array = fall.seeds
	for i in seeds.size():
		mm.set_instance_transform(i, petal_at(seeds[i], fall.ground, fall.age, reduced_motion))


# --- Reed boats -------------------------------------------------------------------

## A small reed boat drifting from one point on the water to another.
func launch_boat(from: Vector3, to: Vector3) -> Dictionary:
	var node := MeshInstance3D.new()
	node.name = "ReedBoat%d" % boats.size()
	node.mesh = boat_mesh()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var boat := {"node": node, "from": from, "to": to, "age": 0.0}
	boats.append(boat)
	_place_boat(boat)
	return boat


## How long a boat takes to drift its way, in seconds.
static func drift_seconds(from: Vector3, to: Vector3) -> float:
	return maxf(from.distance_to(to) / DRIFT, 0.5)


## Where a boat is at age t, bobbing gently, and how far it has sunk at the
## end (0 to 1, 1 gone).
static func boat_at(from: Vector3, to: Vector3, t: float, calm: bool = false) -> Array:
	var takes := drift_seconds(from, to)
	var along := clampf(t / takes, 0.0, 1.0)
	var sunk := clampf((t - takes) / SINKS, 0.0, 1.0)
	var bob := 0.0 if calm else sin(t * 2.1) * 0.012
	var at := from.lerp(to, along) + Vector3.UP * (bob - sunk * 0.08)
	var d := to - from
	var heading := atan2(-d.x, -d.z)
	var roll := 0.0 if calm else sin(t * 1.6) * 0.06
	return [Transform3D(Basis(Vector3.UP, heading) * Basis(Vector3.BACK, roll), at), sunk]


## A small boat of bound reeds, curled up at both ends, about 30 cm long.
static func boat_mesh() -> Mesh:
	if _boat_mesh:
		return _boat_mesh
	var reed := StandardMaterial3D.new()
	reed.albedo_color = REED_COLOUR
	reed.roughness = 1.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two bundles side by side, each a tube that lifts at bow and stern.
	var rings := 10
	var sides := 6
	for bundle in 2:
		var x0 := (bundle - 0.5) * 0.05
		for r in rings:
			for k in sides:
				var quad: Array[Vector3] = []
				for dr: int in [0, 1]:
					for dk: int in [0, 1]:
						var u := float(r + dr) / rings
						var z := (u - 0.5) * 0.3
						var lift := pow(absf(u - 0.5) * 2.0, 3.0) * 0.07
						var rad := 0.026 * (1.0 - pow(absf(u - 0.5) * 2.0, 2.0) * 0.6)
						var a := TAU * (k + dk) / sides
						quad.append(Vector3(x0 + cos(a) * rad, 0.022 + sin(a) * rad + lift, z))
				var n := (quad[1] - quad[0]).cross(quad[2] - quad[0]).normalized()
				st.set_normal(n)
				for p in [quad[0], quad[1], quad[3], quad[0], quad[3], quad[2]]:
					st.add_vertex(p)
	st.set_material(XoriaPaintedMaterial.painted(reed))
	st.generate_normals()
	_boat_mesh = st.commit()
	return _boat_mesh


func _place_boat(boat: Dictionary) -> void:
	var where := boat_at(boat.from, boat.to, boat.age, reduced_motion)
	(boat.node as MeshInstance3D).transform = where[0]


# --- All of them -----------------------------------------------------------------

## A new game: the loaves and petals of the last one are cleared away.
func clear() -> void:
	keep(PackedByteArray())


## Keeps only what was left for marks still on the board (marked[mv] != 0),
## e.g. after an undo.
func keep(marked: PackedByteArray) -> void:
	for i in range(loaves.size() - 1, -1, -1):
		var mv := _loaf_move[i]
		if mv >= marked.size() or marked[mv] == 0:
			loaves[i].queue_free()
			loaves.remove_at(i)
			_loaf_land.remove_at(i)
			_loaf_move.remove_at(i)
	for i in range(falls.size() - 1, -1, -1):
		var mv: int = falls[i].move
		if mv >= marked.size() or marked[mv] == 0:
			(falls[i].node as Node).queue_free()
			falls.remove_at(i)


func advance(delta: float) -> void:
	for fall in falls:
		if fall.get("down", false):
			continue
		fall.age += delta
		_place_petals(fall)
		fall.down = all_down(fall.seeds, fall.ground, fall.age, reduced_motion)
	for i in range(boats.size() - 1, -1, -1):
		var boat: Dictionary = boats[i]
		boat.age += delta
		_place_boat(boat)
		if boat.age > drift_seconds(boat.from, boat.to) + SINKS:
			(boat.node as Node).queue_free()
			boats.remove_at(i)
