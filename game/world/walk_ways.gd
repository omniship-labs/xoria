class_name XoriaWalkWays
extends RefCounted
## Finds the way from one spot to another over the walk map (XoriaWalkMap): over
## open ground, and by its links across bridges, over jumps, up ladders and from
## raft to raft. Fields with a mark are closed, so ways go round them, and a
## bridge that lands on one is closed too.
##
## Two of the engine's own searches do the work, so a way right across the island
## takes about a millisecond: one over the links' ends, which says which links to
## take, and one over the cells, which says how to walk between them.

const DECK_OF_RAFT := 1000
## How fast someone goes over each kind of link, as metres a second along it, up
## and down counted.
const PACE := {XoriaWalkMap.Link.BRIDGE: 0.8, XoriaWalkMap.Link.JUMP: 2.4, XoriaWalkMap.Link.CLIMB: 0.6}
## However short a jump is, it takes this long, in seconds, and this much longer
## for every metre up or down.
const JUMP_SECONDS := 0.55
const JUMP_SECONDS_HIGH := 0.45
## Aboard a raft, from one walkway to the next.
const RAFT_PACE := 0.8
## A way is made of as few straight walks as these looks ahead find, in cells.
const LOOKS_AHEAD: Array[int] = [40, 20, 10, 5, 2]
## Ground costs this much of its length in the search over the cells, while what is
## left to go counts in full. So the search heads for the goal rather than weigh up
## every way there: many times quicker, and hardly longer.
const HEADS_STRAIGHT := 0.5
## A link on the ground they walk on anyway is taken when it saves this much, in
## metres.
const SHORT_CUT_SAVES := 1.0
## A way: points to go through, the last being where it ends, and how each is
## reached: WALK, a link's number, or DECK_OF_RAFT and up for a raft's field.
class Way:
	var points := PackedVector2Array()
	var by := PackedInt32Array()

	func add(point: Vector2, how: int) -> void:
		points.append(point)
		by.append(how)

	func found() -> bool:
		return not points.is_empty()

const WALK := -1

var map: XoriaWalkMap
var _cells := AStarGrid2D.new()
## The links' ends, two points each (2 i and 2 i + 1), and start and goal.
var _ends := AStar2D.new()
var _ground := PackedInt32Array()
## Ends by the ground they stand on.
var _on_ground := {}
## Links whose ends stand on one and the same ground, as a bridge over a stream
## that can also be walked round: {ground: [links]}.
var _short_cuts := {}
var _start := 0
var _goal := 0
## Which grounds can be reached from each other now, worked out when asked.
var _joined := {}
var _closed := PackedByteArray()
var _raft_at := {}


## rafts: the fields that ride the swell, as {move: [middle, reach]}.
func _init(walk_map: XoriaWalkMap, rafts: Dictionary = {}) -> void:
	map = walk_map
	_raft_at = rafts
	_cells.region = Rect2i(0, 0, XoriaWalkMap.SIZE, XoriaWalkMap.SIZE)
	_cells.cell_size = Vector2.ONE * XoriaWalkMap.CELL
	_cells.offset = Vector2.ONE * (XoriaWalkMap.CELL * 0.5 - XoriaWalkMap.HALF)
	_cells.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_cells.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_cells.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_cells.update()
	_cells.fill_weight_scale_region(_cells.region, HEADS_STRAIGHT)
	open_all()
	_place_ends()


# --- What is open -----------------------------------------------------------------

## Opens everything again, as before the first mark.
func open_all() -> void:
	_cells.fill_solid_region(_cells.region, true)
	var size := XoriaWalkMap.SIZE
	for z in size:
		var from := -1
		for x in size + 1:
			var stands := x < size and map.stretches[z * size + x] != 0
			if stands and from < 0:
				from = x
			elif not stands and from >= 0:
				_cells.fill_solid_region(Rect2i(from, z, x - from, 1), false)
				from = -1
	_closed.resize(map.link_count())
	_closed.fill(0)
	for id in _ends.get_point_ids():
		_ends.set_point_disabled(id, false)
	_joined.clear()


## Closes the ground a mark keeps clear, and the links that end on it.
func close(ground: Rect2, raft: int = -1) -> void:
	var first := Vector2i(((ground.position + Vector2.ONE * XoriaWalkMap.HALF) / XoriaWalkMap.CELL).floor())
	var last := Vector2i(((ground.end + Vector2.ONE * XoriaWalkMap.HALF) / XoriaWalkMap.CELL).floor())
	_cells.fill_solid_region(Rect2i(first, last - first + Vector2i.ONE).intersection(_cells.region), true)
	for i in map.link_count():
		for end in 2:
			var id := i * 2 + end
			if ground.has_point(_flat(map.link_end(i, end))) or (raft >= 0 and _ground[id] == DECK_OF_RAFT + raft):
				_closed[i] = 1
				_ends.set_point_disabled(i * 2, true)
				_ends.set_point_disabled(i * 2 + 1, true)
	_joined.clear()


func is_link_open(i: int) -> bool:
	return _closed[i] == 0


## True when someone could get from one spot to another now.
func reaches(from: Vector2, to: Vector2) -> bool:
	var a := map.stretch_at(from)
	var b := map.stretch_at(to)
	if a == b or a == 0 or b == 0:
		return a == b and a != 0
	if _joined.is_empty():
		_join()
	return _joined.get(a, -1) == _joined.get(b, -2)


## Fewer open cells than this, with closed ground all round, are a pocket: a mark
## has cut them off from the rest of their stretch.
const POCKET := 12


## True for a spot in a pocket, where whoever stands is shut in until the marks go.
func in_pocket(p: Vector2) -> bool:
	var start := _open_cell(p)
	if start.x < 0:
		return true
	var found: Array[Vector2i] = [start]
	var i := 0
	while i < found.size() and found.size() < POCKET:
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var c := found[i] + step
			if _cells.is_in_boundsv(c) and not _cells.is_point_solid(c) and not c in found:
				found.append(c)
		i += 1
	return found.size() < POCKET


## Numbers the grounds so that those joined by open links share a number.
func _join() -> void:
	var next := 1
	for start: int in _on_ground:
		if _joined.has(start):
			continue
		var queue := [start]
		_joined[start] = next
		while not queue.is_empty():
			for id: int in _on_ground[queue.pop_back()]:
				if _closed[id >> 1] != 0:
					continue
				var there := _ground[id ^ 1]
				if not _joined.has(there):
					_joined[there] = next
					queue.append(there)
		next += 1


# --- The links' ends ----------------------------------------------------------------

func _place_ends() -> void:
	var count := map.link_count()
	_ground.resize(count * 2)
	for i in count:
		for end in 2:
			var id := i * 2 + end
			var p := _flat(map.link_end(i, end))
			_ends.add_point(id, p)
			_ground[id] = _ground_at(p, i * 2 + end)
			(_on_ground.get_or_add(_ground[id], []) as Array).append(id)
		_ends.connect_points(i * 2, i * 2 + 1)
		if _ground[i * 2] == _ground[i * 2 + 1]:
			(_short_cuts.get_or_add(_ground[i * 2], []) as Array).append(i)
	for ground: int in _on_ground:
		var ids: Array = _on_ground[ground]
		for a in ids.size():
			for b in range(a + 1, ids.size()):
				_ends.connect_points(ids[a], ids[b])
	_start = count * 2
	_goal = _start + 1


## What someone at a link's end stands on: a stretch, a raft, or the end of
## another link that meets it in the air (numbered below zero).
func _ground_at(p: Vector2, id: int) -> int:
	for mv: int in _raft_at:
		if p.distance_to(_raft_at[mv][0]) < _raft_at[mv][1]:
			return DECK_OF_RAFT + mv
	var stretch := map.stretch_at(p)
	if stretch != 0:
		return stretch
	for other in id:
		if _ground[other] < 0 and _ends.get_point_position(other).distance_to(p) < 0.05:
			return _ground[other]
	return -1 - id


# --- Ways -----------------------------------------------------------------------------

## The way from one spot to another; found() is false when there is none now.
func way(from: Vector2, to: Vector2) -> Way:
	var out := Way.new()
	var here := map.stretch_at(from)
	var there := map.stretch_at(to)
	if here == 0 or there == 0 or not reaches(from, to):
		return out
	if here == there:
		_cross_ground(from, to, here, out)
		return out
	_ends.add_point(_start, from)
	_ends.add_point(_goal, to)
	for id: int in _on_ground.get(here, []):
		_ends.connect_points(_start, id)
	for id: int in _on_ground.get(there, []):
		_ends.connect_points(id, _goal)
	var ids := _ends.get_id_path(_start, _goal)
	_ends.remove_point(_start)
	_ends.remove_point(_goal)
	var at := from
	for k in range(1, ids.size()):
		var next := to if ids[k] == _goal else _flat(map.link_end(ids[k] >> 1, ids[k] & 1))
		if k > 1 and ids[k] != _goal and ids[k] == ids[k - 1] ^ 1:
			out.add(next, ids[k] >> 1)
		elif next.distance_squared_to(at) > 0.0025:
			var ground := here if k == 1 else _ground[ids[k - 1]]
			if ground >= DECK_OF_RAFT:
				out.add(next, ground)
			elif not _cross_ground(at, next, ground, out):
				return Way.new()
		at = next
	return out


## Adds the way over one ground: walking, or by a link on it when that is shorter
## than walking round.
func _cross_ground(from: Vector2, to: Vector2, ground: int, into: Way) -> bool:
	var around := Way.new()
	var walks := _walk(from, to, around)
	var shortest := _length(from, around) - SHORT_CUT_SAVES if walks else INF
	var best := around
	for link: int in _short_cuts.get(ground, []):
		if _closed[link] != 0:
			continue
		var a := _flat(map.link_end(link, 0))
		var b := _flat(map.link_end(link, 1))
		var onto := 0
		if from.distance_squared_to(b) < from.distance_squared_to(a):
			onto = 1
		var near := b if onto else a
		var far := a if onto else b
		if from.distance_to(near) + near.distance_to(far) + far.distance_to(to) >= shortest:
			continue
		var over := Way.new()
		if not _walk(from, near, over):
			continue
		over.add(far, link)
		if _walk(far, to, over) and _length(from, over) < shortest:
			shortest = _length(from, over)
			best = over
	into.points.append_array(best.points)
	into.by.append_array(best.by)
	return best.found()


static func _length(from: Vector2, way_there: Way) -> float:
	var out := 0.0
	for p in way_there.points:
		out += from.distance_to(p)
		from = p
	return out


## Adds a walk over one stretch of ground to a way: false when marks bar it.
func _walk(from: Vector2, to: Vector2, into: Way) -> bool:
	if _clear(from, to):
		into.add(to, WALK)
		return true
	var start := _open_cell(from)
	var goal := _open_cell(to)
	if start.x < 0 or goal.x < 0:
		return false
	var cells := _cells.get_point_path(start, goal)
	if cells.is_empty():
		return false
	cells[cells.size() - 1] = to
	# Only the turns: from each, the furthest they can see to walk straight.
	var at := from
	var i := 0
	while i < cells.size():
		var far := i
		for ahead in LOOKS_AHEAD:
			var k := mini(i + ahead, cells.size() - 1)
			if k > far and _clear(at, cells[k]):
				far = k
				break
		into.add(cells[far], WALK)
		at = cells[far]
		i = far + 1
	return true


## The cell at a spot, or an open one touching it when a mark's ground covers it.
func _open_cell(p: Vector2) -> Vector2i:
	var c := Vector2i(((p + Vector2.ONE * XoriaWalkMap.HALF) / XoriaWalkMap.CELL).floor())
	for near: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _cells.is_in_boundsv(c + near) and not _cells.is_point_solid(c + near):
			return c + near
	return Vector2i(-1, -1)


## True when a straight walk stays on open ground.
func _clear(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / (XoriaWalkMap.CELL * 0.6))
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		var c := Vector2i(((p + Vector2.ONE * XoriaWalkMap.HALF) / XoriaWalkMap.CELL).floor())
		if not _cells.is_in_boundsv(c) or _cells.is_point_solid(c):
			return false
	return true


# --- Along a link -------------------------------------------------------------------------

## Whether a spot at the far end of a link may be stepped onto right now, asked
## before anyone sets out over it (XoriaVillagers sets this).
var landing_ok := Callable()


func may_land(p: Vector2) -> bool:
	return not landing_ok.is_valid() or landing_ok.call(p)


## What someone going this way is seen doing.
func act(by: int) -> XoriaVillagerFigure.Act:
	if by < DECK_OF_RAFT:
		match map.link_kind(by):
			XoriaWalkMap.Link.JUMP:
				return XoriaVillagerFigure.Act.LEAP
			XoriaWalkMap.Link.CLIMB:
				return XoriaVillagerFigure.Act.CLIMB
	return XoriaVillagerFigure.Act.WALK


## Which way they face while going towards something: the ladder, up it or down.
func facing(by: int, to: Vector2) -> float:
	if by < DECK_OF_RAFT and map.link_kind(by) == XoriaWalkMap.Link.CLIMB:
		to = _flat(map.link_end(by, 1) - map.link_end(by, 0))
	return atan2(-to.x, -to.y)


## How fast someone goes the way they are going, in metres a second as measured
## over the ground.
func pace(by: int) -> float:
	if by >= DECK_OF_RAFT:
		return RAFT_PACE
	var a := map.link_end(by, 0)
	var b := map.link_end(by, 1)
	var kind := map.link_kind(by)
	var takes := a.distance_to(b) / float(PACE[kind])
	if kind == XoriaWalkMap.Link.JUMP:
		takes = maxf(takes, JUMP_SECONDS + absf(a.y - b.y) * JUMP_SECONDS_HIGH)
	return _flat(a).distance_to(_flat(b)) / takes


## How high someone at a spot part way over a link is.
func height(by: int, p: Vector2) -> float:
	var a := _flat(map.link_end(by, 0))
	var span := _flat(map.link_end(by, 1)) - a
	return map.link_height(by, clampf((p - a).dot(span) / maxf(span.length_squared(), 0.0001), 0.0, 1.0))


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
