class_name XoriaVillagerProps
extends Node3D
## What villagers leave behind round the marks (Game design, Villagers,
## Quirks): the baker's loaf at the foot of a new mark, the petals an orchard
## keeper shakes down over it, and the small reed boat a ferry-keeper lets drift
## past it; and the rope ladders the lands' people climb. Lives beside the villagers, in board space. Loaves and petals stay
## until a new game; a boat drifts by and goes.
##
## The maths (where a petal is as it falls, where a boat is on its way) is in
## static functions, tested headless.

## Loaves kept in one land at most: one per field.
const LOAVES_PER_LAND := 9
## Petals in one fall, how far round the mark they come down (metres), how
## high they start over it and how fast they fall (metres per second).
const PETALS := 64
const PETAL_SPREAD := 0.8
const PETAL_FROM := 1.6
const PETAL_FALL := 0.42
## Falls kept at once; the oldest goes first.
const FALLS := 12
## A reed boat drifts this fast (metres per second), and takes this long to
## sink out of sight at the end.
const DRIFT := 0.32
const SINKS := 1.5

const LOAF_COLOUR := Color(0.78, 0.42, 0.16)
const CRUST_COLOUR := Color(0.86, 0.64, 0.36)
const PETAL_COLOURS := [Color(0.98, 0.74, 0.8), Color(1.0, 0.86, 0.9), Color(0.95, 0.64, 0.74)]
const REED_COLOUR := Color(0.55, 0.4, 0.18)
const ROPE_COLOUR := Color(0.5, 0.37, 0.2)
## A rope ladder's width, how far apart its rungs are and how far in front of
## whoever climbs it hangs, in metres.
const LADDER_WIDE := 0.34
const RUNG_APART := 0.2
const LADDER_AHEAD := 0.16
const SAIL_COLOUR := Color(0.93, 0.89, 0.76)

var reduced_motion := false
## The rope ladders, or null where there is no walk map.
var ladders: MeshInstance3D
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
static var _petal_mesh: Mesh


func _init() -> void:
	name = "VillagerProps"


# --- Rope ladders -------------------------------------------------------------------

## A rope ladder at each climb of the walk map, all in one mesh.
func hang_ladders(walk: XoriaWalkMap) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for i in walk.link_count():
		if walk.link_kind(i) == XoriaWalkMap.Link.CLIMB:
			_add_ladder(st, walk.link_end(i, 0), walk.link_end(i, 1))
			any = true
	if not any:
		return
	st.generate_normals()
	var rope := StandardMaterial3D.new()
	rope.albedo_color = ROPE_COLOUR
	rope.roughness = 1.0
	st.set_material(XoriaPaintedMaterial.painted(rope))
	if ladders == null:
		ladders = MeshInstance3D.new()
		ladders.name = "Ladders"
		ladders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ladders)
	ladders.mesh = st.commit()


## Two ropes and the rungs between them, a hand's breadth in front of whoever
## climbs, reaching a little past the top to hold on to.
static func _add_ladder(st: SurfaceTool, foot: Vector3, top: Vector3) -> void:
	var up := (top - foot).normalized()
	var side := up.cross(Vector3.UP).normalized()
	var off := side.cross(up).normalized() * LADDER_AHEAD
	if off.dot(top - foot) < 0.0 and off.y > 0.0:
		off = -off
	foot += off
	top += off + up * 0.3
	for s: float in [-0.5, 0.5]:
		_add_beam(st, foot + side * s * LADDER_WIDE, top + side * s * LADDER_WIDE, 0.022)
	for k in range(1, floori(foot.distance_to(top) / RUNG_APART)):
		var at := foot + up * k * RUNG_APART
		_add_beam(st, at - side * LADDER_WIDE * 0.55, at + side * LADDER_WIDE * 0.55, 0.02)


## A square beam between two points, half as thick as given.
static func _add_beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float) -> void:
	var along := (b - a).normalized()
	var u := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized() * thick
	var v := along.cross(u)
	var ring := [u + v, v - u, -u - v, u - v]
	for k in 4:
		var p: Vector3 = ring[k]
		var q: Vector3 = ring[(k + 1) % 4]
		for corner: Vector3 in [a + p, b + q, b + p, a + p, a + q, b + q]:
			st.add_vertex(corner)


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


## A round-ended country loaf with a paler slashed top, about a third of a
## metre long: big enough to see from the play view.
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
	body.radius = 0.09
	body.height = 0.13
	body.radial_segments = 12
	body.rings = 6
	var arrays := body.get_mesh_arrays()
	var mesh := ArrayMesh.new()
	# Stretched into a loaf, sitting on the ground.
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var v := verts[i]
		verts[i] = Vector3(v.x * 1.8, maxf(v.y, -0.03) + 0.04, v.z * 1.1)
		norms[i] = Vector3(norms[i].x / 1.9, norms[i].y, norms[i].z / 1.15).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, XoriaPaintedMaterial.painted(crust))
	# Three pale slashes across the top.
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var x := (k - 1) * 0.065
		var y := 0.112
		var a := Vector3(x - 0.016, y, -0.05)
		var b := Vector3(x + 0.016, y, -0.05)
		var c := Vector3(x + 0.028, y, 0.05)
		var d := Vector3(x - 0.004, y, 0.05)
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


static func petal_mesh() -> Mesh:
	if _petal_mesh:
		return _petal_mesh
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Flat colour, like the land's own drifting petals.
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# A small rounded petal with a notch at its tip, about 6 by 4 cm, lying
	# in its own x-y plane like the quad it replaces.
	var outline := PackedVector2Array()
	for k in 10:
		var a := TAU * k / 10.0
		var r := 1.0 - (0.35 if k == 0 else 0.0)
		outline.append(Vector2(cos(a) * 0.03 * r, sin(a) * 0.021) + Vector2(0.004, 0.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for k in outline.size():
		var a := outline[k]
		var b := outline[(k + 1) % outline.size()]
		for p: Vector2 in [Vector2.ZERO, a, b]:
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	st.set_material(look)
	_petal_mesh = st.commit()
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


## A small boat of two bound reed bundles, curled up at both ends, about
## half a metre long, with a stick mast and a pale leaf of a sail.
static func boat_mesh() -> Mesh:
	if _boat_mesh:
		return _boat_mesh
	var reed := StandardMaterial3D.new()
	reed.albedo_color = REED_COLOUR
	reed.roughness = 1.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 12
	var sides := 6
	for bundle in 2:
		var x0 := (bundle - 0.5) * 0.085
		for r in rings:
			for k in sides:
				var quad: Array[Vector3] = []
				for dr: int in [0, 1]:
					for dk: int in [0, 1]:
						var u := float(r + dr) / rings
						var z := (u - 0.5) * 0.48
						var ends := absf(u - 0.5) * 2.0
						var lift := pow(ends, 3.0) * 0.1
						var rad := 0.05 * (1.0 - ends * ends * 0.6)
						var a := TAU * (k + dk) / sides
						quad.append(Vector3(x0 * (1.0 - ends * ends * 0.5) + cos(a) * rad,
							0.025 + sin(a) * rad + lift, z))
				for p in [quad[0], quad[3], quad[1], quad[0], quad[2], quad[3]]:
					st.add_vertex(p)
	# The mast: a thin square stick.
	var w := 0.006
	var top := 0.28
	for c in 4:
		var a := Vector2(w, w).rotated(PI * 0.5 * c)
		var b := Vector2(w, w).rotated(PI * 0.5 * (c + 1))
		for p in [Vector3(a.x, 0.04, a.y), Vector3(b.x, top, b.y), Vector3(b.x, 0.04, b.y),
				Vector3(a.x, 0.04, a.y), Vector3(a.x, top, a.y), Vector3(b.x, top, b.y)]:
			st.add_vertex(p)
	st.generate_normals()
	st.set_material(XoriaPaintedMaterial.painted(reed))
	var mesh := st.commit()
	# The sail: a leaf shape, both sides showing.
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = SAIL_COLOUR
	cloth.roughness = 1.0
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sail := SurfaceTool.new()
	sail.begin(Mesh.PRIMITIVE_TRIANGLES)
	sail.set_normal(Vector3.RIGHT)
	var leaf := [Vector3(0, 0.08, 0.012), Vector3(0, 0.16, 0.1), Vector3(0, 0.27, 0.012),
		Vector3(0, 0.17, -0.05)]
	for p in [leaf[0], leaf[1], leaf[2], leaf[0], leaf[2], leaf[3]]:
		sail.add_vertex(p)
	sail.set_material(cloth)
	_boat_mesh = sail.commit(mesh)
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
