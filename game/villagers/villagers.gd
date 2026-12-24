class_name XoriaVillagers
extends Node3D
## The villagers of all nine lands (issues #50 and #54, feature 14): where they
## are, and what the game's events mean to them. Each is one of their land's own
## people, with a figure (XoriaVillagerFigure), legs (XoriaVillagerBrain) and a
## mind of their own (XoriaVillagerMind). Lives under the world's board, so everything is
## in board space.
##
## Rules, checked every frame:
## - Each land has its own villagers, who stay in it.
## - Nobody stands on a field being chosen or on a field with a mark.
## - Nobody stands just south of a marked field, where the play view's slant
##   would put them in front of the mark.
## - They stand on solid, level ground they can walk to, never in a prop, in
##   water or on a roof: the walk map (XoriaWalkMap) says where that is and how
##   high. In a world without one, the terrain height map stands in for it.
## - When a mark lands, a few villagers of that land walk to spots round the
##   field (never south of it) and cheer, or whatever is their way; when a
##   land is won, all of its villagers react.
## - In between they follow their needs: work, rest, company, curiosity.
##   Friends who are each other's friend, and a child and their grown-up,
##   often set off together.
## - Some have a chore (XoriaVillagerLives.Chore): at dusk the lamplighter
##   walks from lamp to lamp lighting them, and the others gather by the lit
##   lamps; the baker leaves a loaf at the foot of a new mark, an orchard
##   keeper shakes petals over it and a ferry-keeper lets a reed boat drift
##   past it (XoriaVillagerProps).
## - When the game is close, everyone gets restless (XoriaVillagerMind).
## - In the pirate cove they hop aboard a raft that has no mark and isn't
##   being chosen, ride the swell on it a while and hop back to the shore;
##   anyone aboard a raft about to be played hops off at once.
## - They never hold up play: nothing waits for them.

## Two of them have met and talk for some seconds, the first having come to the
## other.
signal met(one: int, other: int, seconds: float)

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Act = XoriaVillagerFigure.Act
const Quirk = XoriaVillagerLives.Quirk
const Plan = XoriaVillagerMind.Plan
const Chore = XoriaVillagerLives.Chore
const BRAIN = preload("res://game/villagers/villager_brain.gd")

## Villagers per land: 4 on phones (36 in all, under the cap of 40), 6
## elsewhere (Technical design, World: Default, to confirm).
const PER_LAND_PHONE := 4
const PER_LAND := 6
## How many go to a new mark.
const GATHERERS := 3
## How far north of a villager it can hide a mark in the play view: about its
## height over the tangent of the view's 30 degree drop, plus a little.
const SHADOW := 2.0
## Looks for a random spot before settling for where one is.
const TRIES := 16
## Villagers keep this far apart when they pick a spot (metres, squared).
const ELBOW_ROOM := 0.8 * 0.8
## Room kept from a field's edge and from the land's edge, in metres.
const MARGIN := 0.35
## A villager who likes to greet waves at a camera this near; anyone does when
## it all but touches them (metres).
const GREETS_FROM := 9.0
const ALL_GREET_FROM := 4.0
## Seconds between looks round for a camera.
const LOOKS_ROUND := 0.5
## Where what they remember is kept, on this device only.
const DEFAULT_MEMORY := "user://villagers.json"
## Things standing taller than this (metres) on the height map are in the way
## (only where there is no walk map).
const OBSTACLE := 0.6
## Someone joins a friend setting off only from this near (metres).
const WALKS_WITH_FROM := 5.0
## A lamplighter stands this near a lamp to light it, at most (metres); a lamp
## no closer to any ground they can walk is left to light itself.
const LAMP_STAND := 1.2
## At night this many of those who rest or goof about do it by a lit lamp.
const BY_THE_LAMPS := 0.6
## A ferry-keeper's boat drifts along water within this much of the mark
## (metres), at least this far.
const BOAT_NEAR := 3.5
const BOAT_LEAST := 2.0
## Someone sent to do a chore for a mark gives up after this long; a boat sets
## off without them then.
const CHORE_SECONDS := 12.0
## Near enough to a field to leave something at its foot (metres from its edge).
const AT_THE_FOOT := 1.4
## The pirate cove's rafts: how far a villager hops from the shore to one at
## most (metres), and how likely they are to go aboard when they stroll or goof
## about (the lookouts whenever they work).
const RAFT_HOP := 1.8
const RAFT_CHANCE := 0.3
## Sent further than this at once (their field was chosen), they leap there:
## how long the leap lasts and how high it goes at least, in metres.
const LEAP_FROM := 0.45
const LEAP_SECONDS := 0.45
const LEAP_HEIGHT := 0.35

var world: XoriaWorld
var brains: Array = []
var minds: Array[XoriaVillagerMind] = []
## Where each one works, and where memories are saved (empty: nowhere).
var _posts := PackedVector2Array()
var memory_path := ""
var figures: Array[XoriaVillagerFigure] = []
## Fields with a mark on them, and the one being chosen (-1 for none).
var _marked := PackedByteArray()
var chosen := -1
## Per land, the ground its marks keep clear, and the middles of the cells left
## to stand on (null until asked for). A look for free ground is a pass over
## these, however full the land is.
var _kept_clear: Array[Array] = []
var _open: Array = []
## Who won each land, for the great mark that stands there then.
var _won := PackedInt32Array()
var _next_look := 0.0
var reduced_motion := false:
	set(v):
		reduced_motion = v
		for b in brains:
			b.calm = v
		props.reduced_motion = v

## Where they may stand (null until a world with painted lands is there).
var walk: XoriaWalkMap
## Where each figure was last drawn, and its leap: where from and how far
## through (1 when not leaping).
var _shown := PackedVector3Array()
var _leap_from := PackedVector3Array()
var _leap := PackedFloat32Array()
## The villagers' own clock, in seconds, so photo mode's pause stops them.
var _clock := 0.0
## What they leave round the marks: loaves, petals and reed boats.
var props := XoriaVillagerProps.new()
## A chore someone is on their way to do for a mark, by villager: {kind, move,
## spot, at (where it happens), until (clock time it is dropped)}, or empty.
var _chores: Array[Dictionary] = []
## The lamps a lamplighter still has to light tonight, by villager.
var _lamps_left: Array = []
## The raft each villager is aboard (-1 for none), and the shore spot they
## hopped from, to hop back to.
var _riding := PackedInt32Array()
var _shore := PackedVector2Array()
## Whether it was night when last looked, and how close the game is (0 to 1).
var _was_night := false
var restless := 0.0


func _init() -> void:
	name = "Villagers"
	add_child(props)
	_marked.resize(81)
	_marked.fill(0)
	_won.resize(9)
	_kept_clear.resize(9)
	_open.resize(9)
	_forget_ground()


## Makes the villagers: a fixed seed per villager, so the same people live in
## each land every time.
func populate(per_land: int = -1) -> void:
	for f in figures:
		f.queue_free()
	figures.clear()
	brains.clear()
	minds.clear()
	_posts.clear()
	_chores.clear()
	_lamps_left.clear()
	_riding.clear()
	_shore.clear()
	if per_land < 0:
		per_land = PER_LAND_PHONE if XoriaPhoneTier.is_phone() else PER_LAND
	if world and world.walkable() and walk == null:
		var baked := XoriaWalkMap.new()
		walk = baked if baked.load_baked() else null
	_forget_ground()
	for l in 9:
		var cast := XoriaVillagerFigure.people(XoriaLandArt.LANDS[l])
		for i in per_land:
			var b = BRAIN.new(l, 7919 * (l + 1) + 104729 * i)
			b.calm = reduced_motion
			for k in 12:
				b.position = random_spot(l, b.rng)
				if not _crowded(b, b.position):
					break
			b.timer = b.rng.randf_range(0.0, 3.0)
			brains.append(b)
			var who: Dictionary = cast[i % cast.size()]
			var mind := XoriaVillagerMind.new(XoriaLandArt.LANDS[l], who.name, b.rng)
			b.pace = 1.45 if mind.has(Quirk.RACER) else (0.7 if mind.has(Quirk.LATE) else 1.0)
			minds.append(mind)
			_chores.append({})
			_lamps_left.append([])
			_riding.append(-1)
			_shore.append(Vector2.ZERO)
			_posts.append(random_spot(l, b.rng, b.position))
			var fig := XoriaVillagerFigure.new()
			fig.become(who)
			add_child(fig)
			figures.append(fig)
	_shown.resize(figures.size())
	_leap_from.resize(figures.size())
	_leap.resize(figures.size())
	_leap.fill(1.0)
	for i in figures.size():
		_shown[i] = _standing(brains[i], i)
	_recall()
	_was_night = _is_night()
	_set_restless()
	_place_figures(0.0)


# --- Where villagers may stand ------------------------------------------------

## Keeps the marks in step with a board, e.g. after a move, an undo or a new
## game; anyone now standing somewhere they may not steps off at once.
func sync(board: XoriaBoard) -> void:
	for mv in 81:
		_marked[mv] = 1 if board != null \
			and board.field_owner(R.land_of(mv), R.field_of(mv)) != R.NONE else 0
	_forget_ground()
	for l in 9:
		_won[l] = board.land_owner[l] if board != null else R.NONE
	for mind in minds:
		if mind.to_see >= 0 and _marked[mind.to_see] == 0:
			mind.new_game()
	props.keep(_marked)
	_set_restless()
	_step_off_all()


func clear_marks() -> void:
	_marked.fill(0)
	_forget_ground()
	_won.fill(R.NONE)
	for mind in minds:
		mind.new_game()
	props.clear()
	_set_restless()


## The field a player is about to choose (-1 for none). Villagers step off it,
## the worriers run up to it and hold their heads, and idle ones look round.
func set_chosen(mv: int) -> void:
	chosen = mv
	if mv >= 0:
		var l := R.land_of(mv)
		_step_off_all(l)
		var c := _middle(mv)
		for i in brains.size():
			var b: XoriaVillagerBrain = brains[i]
			if b.land != l or b.state == BRAIN.State.GATHER or b.state == BRAIN.State.CHEER:
				continue
			if minds[i].has(Quirk.WORRIER):
				b.gather_at(spot_round(mv, b.rng, b.position), [Act.WORRY], 3.0, c)
			elif b.state == BRAIN.State.PAUSE and b.act() == Act.STAND:
				b.facing = c


## True when a ground point in board space may be stood on by a villager of
## land l. on_ground false leaves out whether there is ground (for a spot
## aboard a raft): only the fields and the marks count then.
func is_free(l: int, p: Vector2, on_ground := true) -> bool:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	if absf(p.x - c.x) > half or absf(p.y - c.z) > half:
		return false
	# The map first: one look-up, and it rules out most spots.
	if not on_ground:
		pass
	elif walk:
		if walk.stretch_at(p) == 0:
			return false
	elif world and world.terrain.height_at(p.x, p.y) > OBSTACLE:
		return false
	for ground: Rect2 in _kept_clear[l]:
		if ground.has_point(p):
			return false
	return chosen < 0 or R.land_of(chosen) != l or not _ground_of(chosen, false).has_point(p)


## The ground of a field where nobody may stand. Just south of a marked field,
## a villager would stand in front of its mark in the play view.
func _ground_of(mv: int, marked: bool) -> Rect2:
	var c := _middle(mv)
	var reach := _field_reach(mv) + MARGIN
	var out := Rect2(c.x - reach, c.y - reach, reach * 2.0, reach * 2.0)
	if marked:
		out.size.y += SHADOW
	return out


## The marks changed: works out again what they keep clear.
func _forget_ground() -> void:
	for l in 9:
		_kept_clear[l] = []
		_open[l] = null
	for mv in 81:
		if _marked[mv] != 0:
			_kept_clear[R.land_of(mv)].append(_ground_of(mv, true))


## One more mark: what is left of its land shrinks.
func _keep_clear(mv: int) -> void:
	if _marked[mv] != 0:
		return
	_marked[mv] = 1
	var l := R.land_of(mv)
	var ground := _ground_of(mv, true)
	_kept_clear[l].append(ground)
	if _open[l] != null:
		var left := PackedVector2Array()
		for p: Vector2 in _open[l]:
			if not ground.has_point(p):
				left.append(p)
		_open[l] = left


## The middles of the cells of a land that its marks leave free. The field being
## chosen may still cover some of them.
func _open_ground(l: int) -> PackedVector2Array:
	if _open[l] == null:
		var held := chosen
		chosen = -1
		var out := PackedVector2Array()
		var c := G.land_center(l)
		var corner := Vector2(c.x, c.z) - Vector2.ONE * (G.LAND_SIZE - XoriaWalkMap.CELL) * 0.5
		for z in XoriaWalkMap.LAND_CELLS:
			for x in XoriaWalkMap.LAND_CELLS:
				var p := corner + Vector2(x, z) * XoriaWalkMap.CELL
				if is_free(l, p):
					out.append(p)
		chosen = held
		_open[l] = out
	return _open[l]


func _field_centre(mv: int) -> Vector3:
	# Where it rests: the swell lifts and rocks a field but never moves it across.
	return world.fields.rest_pose(mv).origin if world else G.field_center(mv)


## The middle of a field on the ground.
func _middle(mv: int) -> Vector2:
	var c := _field_centre(mv)
	return Vector2(c.x, c.z)


func _field_reach(mv: int) -> float:
	return world.fields.reach(mv) if world else G.FIELD_SIZE * 0.5


## True when a villager can walk on from one spot to another beside it.
func can_step(l: int, from: Vector2, to: Vector2) -> bool:
	return is_free(l, to) and (walk == null or walk.stretch_at(from) == walk.stretch_at(to))


## A free spot in land l, picked at random. Given where a villager stands, one
## on the same stretch of ground; without, anywhere in the land.
func random_spot(l: int, rng: RandomNumberGenerator, from := Vector2.INF) -> Vector2:
	var ground := _open_ground(l)
	for i in TRIES if not ground.is_empty() else 0:
		var half := XoriaWalkMap.CELL * 0.5
		var p := ground[rng.randi() % ground.size()] \
			+ Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if is_free(l, p) if from == Vector2.INF else can_step(l, from, p):
			return p
	if from != Vector2.INF:
		return from
	var c := G.land_center(l)
	return nearest_free(l, Vector2(c.x, c.z))


## True when someone else stands at a spot or is on the way there.
func _crowded(who: XoriaVillagerBrain, p: Vector2) -> bool:
	for b: XoriaVillagerBrain in brains:
		if b != who and b.land == who.land and (b.position.distance_squared_to(p) < ELBOW_ROOM
				or b.target.distance_squared_to(p) < ELBOW_ROOM):
			return true
	return false


## A free spot a villager can walk to with nobody else at it, clear of a great
## mark if there is one.
func _roomy_spot(b: XoriaVillagerBrain) -> Vector2:
	var p := b.position
	for k in 6:
		p = random_spot(b.land, b.rng, b.position)
		if not _crowded(b, p) and not _under_great_mark(b.land, p):
			break
	return p


## A free spot a step or so from a point, on the same ground as a villager, or
## the villager's own spot when there is none.
func _spot_by(b: XoriaVillagerBrain, at: Vector2) -> Vector2:
	for k in 16:
		var q := at + Vector2.from_angle(b.rng.randf() * TAU) * b.rng.randf_range(0.85, 1.3)
		if can_step(b.land, b.position, q) and not _crowded(b, q):
			return q
	return b.position


## True where the great mark of a won land lies.
func _under_great_mark(l: int, p: Vector2) -> bool:
	if _won[l] != R.CROSS and _won[l] != R.RING:
		return false
	var c := G.land_center(l)
	var d := p - Vector2(c.x, c.z)
	var out := d.length()
	if out > XoriaLandResults.GREAT_REACH:
		return false
	if _won[l] == R.RING:
		return out > XoriaLandResults.GREAT_RING_HOLE
	return minf(absf(d.x - d.y), absf(d.x + d.y)) < 1.7


## A free spot round a field, never south of it (in front of it on screen).
## Given where a villager stands, one they can walk to: if the field is out of
## reach (across a chasm or water), the spot on their own ground nearest to it.
func spot_round(mv: int, rng: RandomNumberGenerator, from := Vector2.INF) -> Vector2:
	var l := R.land_of(mv)
	var fc := _field_centre(mv)
	var r := _field_reach(mv) + MARGIN + rng.randf_range(0.2, 0.7)
	for i in 24:
		# From west, round the north, to east.
		var a := rng.randf_range(PI, TAU)
		var p := Vector2(fc.x + cos(a) * r, fc.z + sin(a) * r)
		if is_free(l, p) if from == Vector2.INF else can_step(l, from, p):
			return p
	if from == Vector2.INF:
		return random_spot(l, rng)
	return nearest_free(l, Vector2(fc.x, fc.z), from)


## Whoever stands where they may not steps off: in one land, or in all (-1).
func _step_off_all(l: int = -1) -> void:
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if l >= 0 and b.land != l:
			continue
		if _riding[i] >= 0:
			# Aboard a raft about to be played (or with a mark now): back ashore.
			if not is_free(b.land, b.position, false):
				_hop_ashore(i)
				b.busy([Act.STAND], b.rng.randf_range(0.5, 1.5))
			continue
		if not is_free(b.land, b.position):
			b.position = nearest_free(b.land, b.position)
			b.busy([Act.STAND], b.rng.randf_range(0.5, 1.5))


## The free ground nearest to a point; the point itself when the land has none
## left (they are drawn only where they may stand). Given where a villager
## stands, the nearest they can walk to, or where they are.
func nearest_free(l: int, p: Vector2, from := Vector2.INF) -> Vector2:
	var best := p if from == Vector2.INF else from
	var near := INF if from == Vector2.INF else from.distance_squared_to(p)
	for q in _open_ground(l):
		var d := q.distance_squared_to(p)
		if d < near and (is_free(l, q) if from == Vector2.INF else can_step(l, from, q)):
			near = d
			best = q
	return best


# --- Game events --------------------------------------------------------------

## A mark has landed, by a player: a few of that land's villagers come round,
## and everyone there takes note.
func on_mark(mv: int, by: int = R.NONE) -> void:
	var l := R.land_of(mv)
	_keep_clear(mv)
	_step_off_all(l)
	var c := _middle(mv)
	var coming := []
	for i in brains.size():
		if brains[i].land != l:
			continue
		minds[i].saw_mark(mv, by)
		if not minds[i].has(Quirk.SHY):
			coming.append(i)
	coming.sort_custom(func(a: int, b: int) -> bool: return _keenness(a, c) < _keenness(b, c))
	# Those with a chore for a new mark see to it first.
	var busy_with_chore := []
	for i in brains.size():
		if brains[i].land == l and _chore_for_mark(i, mv):
			busy_with_chore.append(i)
	coming = coming.filter(func(i: int) -> bool: return not i in busy_with_chore)
	for i: int in coming.slice(0, GATHERERS - mini(busy_with_chore.size(), 1)):
		var b: XoriaVillagerBrain = brains[i]
		b.gather_at(spot_round(mv, b.rng, b.position), minds[i].at_mark(by, b.rng),
			b.rng.randf_range(2.2, 4.0), c)
	for i: int in coming.slice(GATHERERS - mini(busy_with_chore.size(), 1)):
		if minds[i].has(Quirk.POINTER):
			brains[i].busy([Act.POINT], 3.0, c)


## How soon someone sets out for a mark, lowest first: near ones do, and those
## who are always first.
func _keenness(i: int, at: Vector2) -> float:
	var far: float = brains[i].position.distance_to(at)
	return far * 0.3 if minds[i].has(Quirk.EARLY) else far


## A land was won by a player: all of its villagers react where they stand.
func on_land_won(l: int, owner: int = R.NONE) -> void:
	_won[l] = owner
	_set_restless()
	var c := G.land_center(l)
	for i in brains.size():
		if brains[i].land != l:
			continue
		minds[i].saw_land_won(owner)
		var does := minds[i].at_win(owner)
		var middle := Vector2(c.x, c.z)
		if minds[i].has(Quirk.GRUMBLER):
			# Turns their back on it.
			middle = brains[i].position * 2.0 - middle
		brains[i].cheer(does[0], does[1] * brains[i].rng.randf_range(0.8, 1.2), middle)


## The game is over: everyone remembers how it went in their land, and it is
## no longer close.
func on_game_over(board: XoriaBoard) -> void:
	for i in brains.size():
		minds[i].remember(board.land_owner[brains[i].land])
	_save_memories()
	restless = 0.0
	for mind in minds:
		mind.restless = 0.0


# --- How close the game is ------------------------------------------------------

## How close the game is, from the lands won: 1 when both players are a land
## away from a line of lands, 0.5 when one is, 0 otherwise.
static func closeness(won: PackedInt32Array) -> float:
	var near := 0
	for player: int in [R.CROSS, R.RING]:
		for line: int in R.LINES:
			var mine := 0
			var open := 0
			for land in R.cells_of(line):
				if won[land] == player:
					mine += 1
				elif won[land] == R.NONE:
					open += 1
			if mine == 2 and open == 1:
				near += 1
				break
	return near * 0.5


func _set_restless() -> void:
	restless = closeness(_won)
	for mind in minds:
		mind.restless = restless


# --- Chores ---------------------------------------------------------------------

## Sends someone to do their chore for a new mark, if they have one: true if
## they went.
func _chore_for_mark(i: int, mv: int) -> bool:
	var mind := minds[i]
	var b: XoriaVillagerBrain = brains[i]
	var c := _middle(mv)
	var kind := -1
	var spot := Vector2.INF
	var at := Vector3.ZERO
	var acts: Array = [Act.STAND]
	if mind.does(Chore.LOAF):
		kind = Chore.LOAF
		spot = _walkable_spot_round(mv, b)
		acts = [Act.PAT, Act.STAND, Act.CLAP]
	elif mind.does(Chore.PETALS):
		kind = Chore.PETALS
		spot = _walkable_spot_round(mv, b)
		at = _field_centre(mv)
		acts = [Act.WORK, Act.STAND, Act.POINT]
	elif mind.does(Chore.BOAT):
		var way := boat_way(mv)
		if way.is_empty():
			return false
		kind = Chore.BOAT
		var start := Vector2(way[0].x, way[0].z)
		spot = _spot_by(b, start)
		c = start
		at = way[0]
		_chores[i] = {"kind": kind, "move": mv, "spot": spot, "at": way[0], "to": way[1],
			"until": _clock + CHORE_SECONDS}
		b.gather_by(way(b.land, b.position, spot), [Act.WORK, Act.STAND, Act.POINT], 4.0, c)
		return true
	else:
		return false
	_chores[i] = {"kind": kind, "move": mv, "spot": spot, "at": at, "until": _clock + CHORE_SECONDS}
	b.gather_by(way(b.land, b.position, spot), acts, b.rng.randf_range(2.5, 4.0), c)
	return true


## A spot round a field that someone can walk to in a straight line (they
## don't find their way round canals), if there is one; any spot round it
## otherwise.
func _walkable_spot_round(mv: int, b: XoriaVillagerBrain) -> Vector2:
	var first := spot_round(mv, b.rng, b.position)
	if clear_walk(b.land, b.position, first):
		return first
	for k in 16:
		var p := spot_round(mv, b.rng, b.position)
		if clear_walk(b.land, b.position, p):
			return p
	return first


## The way from one spot to another on the same ground, by the walk map: the
## turns of it, the last being where they get to. Straight there where there
## is no map or no way round.
func way(l: int, from: Vector2, to: Vector2) -> PackedVector2Array:
	var straight := PackedVector2Array([to])
	if walk == null or clear_walk(l, from, to):
		return straight
	var start := XoriaWalkMap.cell_of(from)
	var goal := XoriaWalkMap.cell_of(to)
	if start < 0 or goal < 0:
		return straight
	# Breadth first over the cells of their ground.
	var came := {start: -1}
	var queue := PackedInt32Array([start])
	var head := 0
	var size := XoriaWalkMap.SIZE
	while head < queue.size() and not came.has(goal):
		var c := queue[head]
		head += 1
		var here := XoriaWalkMap.middle(c)
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				@warning_ignore("integer_division")
				var x: int = c % size + dx
				@warning_ignore("integer_division")
				var z: int = c / size + dz
				if x < 0 or z < 0 or x >= size or z >= size:
					continue
				var n: int = z * size + x
				if came.has(n):
					continue
				var there := XoriaWalkMap.middle(n)
				if n != goal and not can_step(l, here, there):
					continue
				came[n] = c
				queue.append(n)
	if not came.has(goal):
		return straight
	var cells := PackedVector2Array()
	var at := goal
	while at != start and at >= 0:
		cells.insert(0, XoriaWalkMap.middle(at))
		at = came[at]
	cells[cells.size() - 1] = to
	# Only the turns: from each, as far ahead as they can walk straight.
	var turns := PackedVector2Array()
	var was := from
	var i := 0
	while i < cells.size():
		var far := i
		for k in range(cells.size() - 1, i, -1):
			if clear_walk(l, was, cells[k]):
				far = k
				break
		turns.append(cells[far])
		was = cells[far]
		i = far + 1
	return turns


## True when a villager can walk straight from one spot to another.
func clear_walk(l: int, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / (XoriaWalkMap.CELL * 0.8))
	var was := from
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		if not can_step(l, was, p):
			return false
		was = p
	return true


## Someone has got where they were going: if it is to do a chore, they do it.
func _do_chore(i: int) -> void:
	var chore := _chores[i]
	if chore.is_empty():
		return
	_chores[i] = {}
	var b: XoriaVillagerBrain = brains[i]
	# Not quite where they meant to be, but at the foot of the mark will do.
	var near_enough: bool = chore.kind != Chore.BOAT and b.position.distance_to(_middle(chore.move)) \
		<= _field_reach(chore.move) + MARGIN + AT_THE_FOOT
	if (b.position.distance_to(chore.spot) > 0.5 and not near_enough) or _marked[chore.move] == 0:
		if chore.kind == Chore.BOAT:
			props.launch_boat(chore.at, chore.to)
		return
	match chore.kind:
		Chore.LOAF:
			# At their feet, a little way towards the mark.
			var m := _middle(chore.move)
			var toward := (m - b.position).normalized()
			var p := b.position + toward * 0.28
			if not is_free(b.land, p):
				p = b.position + toward * 0.12
			var y := walk.height_at(p) if walk else 0.0
			props.leave_loaf(chore.move, Vector3(p.x, y, p.y), atan2(toward.x, toward.y))
		Chore.PETALS:
			var over: Vector3 = chore.at
			props.drop_petals(chore.move, over, over.y, chore.move * 31 + i)
		Chore.BOAT:
			props.launch_boat(chore.at, chore.to)


## A chore not done in time is dropped (a boat sets off without them).
func _drop_late_chores() -> void:
	for i in _chores.size():
		if not _chores[i].is_empty() and _clock > float(_chores[i].until):
			var chore := _chores[i]
			_chores[i] = {}
			if chore.kind == Chore.BOAT:
				props.launch_boat(chore.at, chore.to)


## Where a reed boat drifts past a mark: [from, to] on the water, or empty
## when there is no water near enough (or no walk map to say).
func boat_way(mv: int) -> Array:
	if walk == null:
		return []
	var l := R.land_of(mv)
	var m := _middle(mv)
	# The water nearest the mark.
	var best := Vector2.INF
	var r := 0.0
	while r <= BOAT_NEAR and best == Vector2.INF:
		for k in 16:
			var q := m + Vector2.from_angle(TAU * k / 16.0) * r
			if XoriaWalkMap.land_at(q) == l and walk.water_at(q) != 0:
				best = q
				break
		r += XoriaWalkMap.CELL
	if best == Vector2.INF:
		return []
	var pond := walk.water_at(best)
	# The way along it that goes furthest.
	var longest := 0.0
	var ends := []
	for k in 8:
		var d := Vector2.from_angle(PI * k / 8.0)
		var a := _along(best, d, pond, l)
		var b := _along(best, -d, pond, l)
		if a.distance_to(b) > longest:
			longest = a.distance_to(b)
			ends = [b, a]
	if longest < BOAT_LEAST:
		return []
	var out := []
	for e: Vector2 in ends:
		out.append(Vector3(e.x, walk.water_height_at(e), e.y))
	return out


## How far one can go from a point in a direction and stay on the same water.
func _along(from: Vector2, d: Vector2, pond: int, l: int) -> Vector2:
	var p := from
	for k in 24:
		var q := p + d * XoriaWalkMap.CELL
		if XoriaWalkMap.land_at(q) != l or walk.water_at(q) != pond:
			break
		p = q
	return p


# --- Rafts ----------------------------------------------------------------------

## True when a field is one of the pirate cove's rafts.
func is_raft(mv: int) -> bool:
	return XoriaLandArt.LANDS[R.land_of(mv)] == "pirate_cove"


## True while a villager is aboard a raft.
func is_aboard(i: int) -> bool:
	return _riding[i] >= 0


## A raft someone could hop aboard from where they can walk: [raft, shore spot,
## spot aboard], or empty. A raft with a mark or being chosen won't do, nor a
## spot aboard that would hide a mark.
func raft_landing(i: int) -> Array:
	var b: XoriaVillagerBrain = brains[i]
	var l := b.land
	var first := b.rng.randi() % 9
	for n in 9:
		var mv := l * 9 + (first + n) % 9
		if not is_raft(mv) or _marked[mv] != 0 or mv == chosen:
			continue
		var m := _middle(mv)
		var reach := _field_reach(mv)
		var aboard := m + Vector2.from_angle(b.rng.randf() * TAU) * reach * b.rng.randf_range(0.1, 0.55)
		if not is_free(l, aboard, false) or _crowded(b, aboard):
			continue
		for k in 16:
			var a := TAU * k / 16.0
			var d := Vector2.from_angle(a)
			for step in 4:
				var q := m + d * (reach + 0.3 + step * (RAFT_HOP - 0.3) / 3.0)
				if q.distance_to(aboard) > RAFT_HOP + reach * 0.6:
					break
				if can_step(l, b.position, q):
					return [mv, q, aboard]
	return []


## Sends someone to the shore by a raft, to hop aboard when they get there.
func _go_to_raft(i: int, landing: Array, acts: Array, seconds: float) -> Vector2:
	var b: XoriaVillagerBrain = brains[i]
	_chores[i] = {"kind": -2, "move": landing[0], "spot": landing[1], "aboard": landing[2],
		"acts": acts, "seconds": seconds, "until": INF}
	b.will_do([Act.STAND], 0.4, landing[2])
	return _set_off(b, landing[1])


## They have reached the shore by their raft: they hop aboard, if it is still
## free, and do what they came for there.
func _hop_aboard(i: int, chore: Dictionary) -> void:
	var b: XoriaVillagerBrain = brains[i]
	var mv: int = chore.move
	if _marked[mv] != 0 or mv == chosen or not is_free(b.land, chore.aboard, false):
		return
	_riding[i] = mv
	_shore[i] = b.position
	b.position = chore.aboard
	b.target = chore.aboard
	# Facing out to sea, away from the shore.
	b.busy(chore.acts, chore.seconds, chore.aboard * 2.0 - _shore[i])


func _hop_ashore(i: int) -> void:
	var b: XoriaVillagerBrain = brains[i]
	_riding[i] = -1
	b.position = _shore[i]
	b.target = _shore[i]


# --- Lamps ----------------------------------------------------------------------

func _is_night() -> bool:
	return world != null and world.night


## A land's night lights and lamps (XoriaLandNight), or null.
func night_lights_of(l: int) -> XoriaLandNight:
	return world.night_lights(l) if world else null


## The lamps of a land and where to stand to light each: {lamp: spot}, only
## those a villager standing at from can walk to.
func lamp_spots(l: int, from: Vector2) -> Dictionary:
	var out := {}
	var lights := night_lights_of(l)
	if lights == null:
		return out
	var c := G.land_center(l)
	for k in lights.lamp_count():
		var at := lights.lamp_at(k)
		var foot := Vector2(c.x + at.x, c.z + at.z)
		var best := foot if can_step(l, from, foot) else Vector2.INF
		for ring in range(1, 6):
			if best != Vector2.INF:
				break
			for a in 8:
				var q := foot + Vector2.from_angle(TAU * a / 8.0) * ring * LAMP_STAND / 5.0
				if can_step(l, from, q):
					best = q
					break
		# A hand must reach it from there.
		if best != Vector2.INF and walk and absf(at.y - walk.height_at(best)) > XoriaLandNight.LAMP_REACH:
			best = Vector2.INF
		if best != Vector2.INF:
			out[k] = best
	return out


## Dusk: each lamplighter sets off to light their land's lamps, nearest first.
func _dusk() -> void:
	for i in brains.size():
		if not minds[i].does(Chore.LAMPS):
			continue
		var b: XoriaVillagerBrain = brains[i]
		var spots := lamp_spots(b.land, b.position)
		if spots.is_empty():
			continue
		night_lights_of(b.land).tend(spots.keys())
		_lamps_left[i] = spots.keys()
		if b.state == BRAIN.State.PAUSE:
			b.timer = 0.0


func _dawn() -> void:
	for i in _lamps_left.size():
		_lamps_left[i] = []


## A free spot by a lit lamp in someone's land, or Vector2.INF.
func _by_a_lamp(b: XoriaVillagerBrain) -> Vector2:
	var lights := night_lights_of(b.land)
	if lights == null:
		return Vector2.INF
	var lit := []
	for k in lights.lamp_count():
		if lights.is_lamp_lit(k):
			lit.append(k)
	if lit.is_empty():
		return Vector2.INF
	var at := lights.lamp_at(lit[b.rng.randi() % lit.size()])
	var c := G.land_center(b.land)
	return _spot_by(b, Vector2(c.x + at.x, c.z + at.z))


# --- Memory -------------------------------------------------------------------

func _key(i: int) -> String:
	return "%s/%s" % [XoriaLandArt.LANDS[brains[i].land], minds[i].person]


func _save_memories() -> void:
	if memory_path.is_empty():
		return
	# Keep those of people this device isn't showing.
	var all := _saved()
	for i in minds.size():
		all[_key(i)] = minds[i].to_dict()
	var f := FileAccess.open(memory_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(all))
		f.close()


func _recall() -> void:
	var all := _saved()
	for i in minds.size():
		if all.get(_key(i)) is Dictionary:
			minds[i].from_dict(all[_key(i)])


func _saved() -> Dictionary:
	if memory_path.is_empty() or not FileAccess.file_exists(memory_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(memory_path)) != OK or not json.data is Dictionary:
		return {}
	return json.data


# --- What next ----------------------------------------------------------------

## Decides what a villager does next and gives the spot to do it at.
func _next_spot(i: int) -> Vector2:
	var b: XoriaVillagerBrain = brains[i]
	var mind := minds[i]
	var marks := 0
	for field in 9:
		marks += _marked[b.land * 9 + field]
	if _riding[i] >= 0:
		# Done aboard: back ashore, then on with their day.
		_hop_ashore(i)
	b.route.clear()
	if not _lamps_left[i].is_empty():
		# The lamps come first tonight.
		return _next_lamp(i)
	b.route.clear()
	var plan := mind.decide(_is_night(), marks, b.rng)
	if XoriaLandArt.LANDS[b.land] == "pirate_cove" and (plan == Plan.STROLL or plan == Plan.PLAY \
			or (plan == Plan.WORK and mind.job == XoriaVillagerLives.LOOKOUT)):
		var keen := 1.0 if plan == Plan.WORK else RAFT_CHANCE
		if b.rng.randf() < keen:
			var landing := raft_landing(i)
			if not landing.is_empty():
				return _go_to_raft(i, landing, mind.poses(b.rng), mind.spell(b.rng))
	var spot := b.position
	var toward := Vector2.INF
	match plan:
		Plan.WORK:
			spot = _posts[i]
			if not can_step(b.land, b.position, spot) or _crowded(b, spot) \
					or _under_great_mark(b.land, spot):
				# Somewhere else will have to do from now on.
				spot = _roomy_spot(b)
				_posts[i] = spot
		Plan.CHAT:
			var f := _friend_of(i)
			if f < 0:
				spot = _roomy_spot(b)
			else:
				toward = brains[f].target if brains[f].state != BRAIN.State.PAUSE else brains[f].position
				spot = _spot_by(b, toward)
		Plan.LOOK:
			spot = spot_round(mind.to_see, b.rng, b.position)
			toward = _middle(mind.to_see)
		_:
			var lead := _lead_of(i)
			if plan == Plan.STROLL and lead >= 0:
				spot = _spot_by(b, brains[lead].target)
			else:
				spot = _roomy_spot(b)
			if _is_night() and (plan == Plan.REST or plan == Plan.PLAY) \
					and b.rng.randf() < BY_THE_LAMPS:
				var by_lamp := _by_a_lamp(b)
				if by_lamp != Vector2.INF:
					spot = by_lamp
	b.will_do(mind.poses(b.rng), mind.spell(b.rng), toward)
	if plan == Plan.STROLL or plan == Plan.PLAY or plan == Plan.REST:
		_take_along(i, spot)
	return spot


## Off to light the next lamp, the nearest one left.
func _next_lamp(i: int) -> Vector2:
	var b: XoriaVillagerBrain = brains[i]
	var spots := lamp_spots(b.land, b.position)
	var left: Array = _lamps_left[i].filter(func(k: int) -> bool: return spots.has(k))
	_lamps_left[i] = left
	if left.is_empty():
		b.will_do([Act.STAND], 1.0)
		return b.position
	left.sort_custom(func(one: int, two: int) -> bool:
		return b.position.distance_squared_to(spots[one]) < b.position.distance_squared_to(spots[two]))
	var k: int = left[0]
	var lights := night_lights_of(b.land)
	var at := lights.lamp_at(k)
	var c := G.land_center(b.land)
	# Reaches up with the taper, then on to the next.
	b.will_do([Act.WAVE, Act.STAND], 1.6, Vector2(c.x + at.x, c.z + at.z))
	_chores[i] = {"kind": Chore.LAMPS, "lamp": k, "spot": spots[k], "until": INF}
	return _set_off(b, spots[k])


## Sets someone's way to a spot, round whatever is in the way: gives the first
## turn of it (the brain walks there and on by the rest).
func _set_off(b: XoriaVillagerBrain, spot: Vector2) -> Vector2:
	var turns := way(b.land, b.position, spot)
	b.route = turns.slice(1)
	return turns[0]


## Someone setting off: the one they walk with comes too, if they are near and
## doing nothing much.
func _take_along(i: int, spot: Vector2) -> void:
	var c := companion_of(i)
	if c < 0:
		return
	var b: XoriaVillagerBrain = brains[i]
	var other: XoriaVillagerBrain = brains[c]
	if other.state != BRAIN.State.PAUSE or not seen_doing(c) in [Act.STAND, Act.SULK] \
			or not _chores[c].is_empty() or not _lamps_left[c].is_empty() \
			or other.position.distance_to(b.position) > WALKS_WITH_FROM:
		return
	var beside := _spot_by(other, spot)
	if beside == other.position:
		return
	minds[c].plan = minds[i].plan
	other.will_do(minds[c].poses(other.rng), minds[c].spell(other.rng), spot)
	other.walk_with(b, beside)
	b.alongside = other


## Who someone walks with: a friend whose friend they are too, or for a child
## their grown-up (their friend); -1 for nobody.
func companion_of(i: int) -> int:
	var f := _friend_of(i)
	if f < 0:
		return -1
	if minds[i].person == "child" or minds[f].friend == minds[i].person:
		return f
	return -1


## Someone in the same land by name, or -1.
func _find(i: int, who: String) -> int:
	for k in minds.size():
		if k != i and brains[k].land == brains[i].land and minds[k].person == who:
			return k
	return -1


func _friend_of(i: int) -> int:
	return _find(i, minds[i].friend)


## Who a copycat follows: the lead villager, the first in their land.
func _lead_of(i: int) -> int:
	if not minds[i].has(Quirk.COPYCAT):
		return -1
	for k in i:
		if brains[k].land == brains[i].land:
			return k
	return -1


## Someone has reached their friend: if the friend is free, they talk.
func _meet(i: int) -> void:
	var f := _friend_of(i)
	if f < 0:
		return
	var b: XoriaVillagerBrain = brains[i]
	var other: XoriaVillagerBrain = brains[f]
	if other.state != BRAIN.State.PAUSE or other.position.distance_to(b.position) > 2.0 \
			or other.act() == Act.NAP:
		return
	b.busy(minds[i].chat(minds[f], true), b.timer, other.position)
	other.busy(minds[f].chat(minds[i], false), b.timer, b.position)
	minds[f].company = 0.0
	met.emit(i, f, b.timer)


## Who an animal here could come up to: someone near enough who is standing about
## awake, or -1.
func someone_free(l: int, near: Vector2, reach: float) -> int:
	var best := -1
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		var far := b.position.distance_to(near)
		if b.land == l and far < reach and b.state == BRAIN.State.PAUSE and b.act() != Act.NAP \
				and _riding[i] < 0:
			best = i
			reach = far
	return best


## An animal comes up to someone: they turn to it, wait so many seconds until
## it is there, and stroke it.
func pat(i: int, from: Vector2, wait: float) -> void:
	# What they do is gone through from the last to the first as the time runs out.
	var acts: Array = [Act.PAT, Act.PAT]
	var waits := ceili(wait / BRAIN.BEAT)
	for k in waits:
		acts.append(Act.STAND)
	brains[i].busy(acts, (waits + 2) * BRAIN.BEAT - 0.01, from)
	minds[i].company = 0.0


## Those standing about wave at a camera that comes close.
func _greet() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var eye := to_local(cam.global_position)
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if b.state != BRAIN.State.PAUSE or b.act() == Act.NAP:
			continue
		var far := eye.distance_to(_shown[i])
		if far < ALL_GREET_FROM or (far < GREETS_FROM and minds[i].has(Quirk.GREETER)):
			b.busy([Act.WAVE], 1.5, Vector2(eye.x, eye.z))


# --- Every frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	var night := _is_night()
	if night and not _was_night:
		_dusk()
	elif _was_night and not night:
		_dawn()
	_was_night = night
	_drop_late_chores()
	_next_look -= delta
	if _next_look <= 0.0:
		_next_look = LOOKS_ROUND
		_greet()
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		minds[i].live(delta)
		b.step(delta, func(p: Vector2) -> bool: return can_step(b.land, b.position, p),
			_next_spot.bind(i))
		if b.arrived:
			b.arrived = false
			if not _chores[i].is_empty():
				if _chores[i].kind == Chore.LAMPS:
					_light(i)
				elif _chores[i].kind == -2:
					var chore := _chores[i]
					_chores[i] = {}
					if b.position.distance_to(chore.spot) <= 0.5:
						_hop_aboard(i, chore)
				else:
					_do_chore(i)
			elif minds[i].plan == Plan.CHAT and b.state == BRAIN.State.PAUSE:
				_meet(i)
	props.advance(delta)
	_place_figures(delta)


## A lamplighter has reached a lamp: it is lit, and one fewer to go.
func _light(i: int) -> void:
	var chore := _chores[i]
	_chores[i] = {}
	var b: XoriaVillagerBrain = brains[i]
	var lights := night_lights_of(b.land)
	if lights == null or b.position.distance_to(chore.spot) > 0.5:
		return
	lights.light_lamp(chore.lamp)
	_lamps_left[i].erase(chore.lamp)


## Where a villager stands, on the ground under them, or on the deck of the
## raft they are aboard as it rides the swell.
func _standing(b: XoriaVillagerBrain, i: int = -1) -> Vector3:
	if i >= 0 and _riding[i] >= 0:
		var mv := _riding[i]
		var rest := _field_centre(mv)
		var at_rest := Vector3(b.position.x, rest.y, b.position.y)
		if world == null:
			return at_rest
		return world.fields.pose(mv) * (world.fields.rest_pose(mv).affine_inverse() * at_rest)
	var y := walk.height_at(b.position) if walk else 0.0
	return Vector3(b.position.x, y, b.position.y)


func _place_figures(delta: float) -> void:
	for i in figures.size():
		var b: XoriaVillagerBrain = brains[i]
		var at := _standing(b, i)
		if _shown[i].distance_squared_to(at) > LEAP_FROM * LEAP_FROM and _leap[i] >= 1.0:
			_leap_from[i] = _shown[i]
			_leap[i] = 0.0
		if _leap[i] < 1.0:
			_leap[i] = minf(_leap[i] + delta / LEAP_SECONDS, 1.0)
			var t := _leap[i]
			var up := LEAP_HEIGHT + absf(at.y - _leap_from[i].y) * 0.5
			at = _leap_from[i].lerp(at, t) + Vector3.UP * up * 4.0 * t * (1.0 - t)
		_shown[i] = at
		# Nowhere left to stand in a full land: they step out of the picture.
		figures[i].visible = walk == null or _riding[i] >= 0 or walk.stretch_at(b.position) != 0
		if not figures[i].visible:
			continue
		var fig := figures[i]
		fig.walked = b.walked
		fig.pose(seen_doing(i) if _leap[i] >= 1.0 else Act.CHEER,
			_clock + i * 1.7, delta, reduced_motion)
		fig.stand(at + Vector3.UP * b.hop(), b.heading)


## What someone is seen doing: their own thing, or for a copycat standing near
## the lead villager, whatever the lead does.
func seen_doing(i: int) -> Act:
	var b: XoriaVillagerBrain = brains[i]
	if b.state == BRAIN.State.PAUSE:
		var lead := _lead_of(i)
		if lead >= 0 and brains[lead].state != BRAIN.State.WANDER \
				and brains[lead].state != BRAIN.State.GATHER \
				and brains[lead].position.distance_to(b.position) < 2.5:
			return brains[lead].act()
	return b.act()
