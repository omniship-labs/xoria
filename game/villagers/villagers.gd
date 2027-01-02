class_name XoriaVillagers
extends Node3D
## The villagers of all nine lands (issues #50 and #54, feature 14): where they
## are, and what the game's events mean to them. Each is one of their land's own
## people, with a figure (XoriaVillagerFigure), legs (XoriaVillagerBrain) and a
## mind of their own (XoriaVillagerMind). Lives under the world's board, so everything is
## in board space.
##
## Rules, checked every frame:
## - Each land has its own villagers. Home is the whole of it, the outskirts past
##   the fields included, and most of their time is spent there.
## - They are not bound to it: now and then they visit another land, stop to talk
##   to its people, and go home again when they miss it. Where the ground breaks
##   off they cross bridges, jump, climb and go from raft to raft (XoriaWalkWays).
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

## Whoever the player is walking about as (Explore's Walk), or -1. They do
## nothing by themselves meanwhile; everyone else still sees them there.
var borrowed := -1
## Someone who has just waved at the player walking by doesn't again for this
## long, in seconds, and only waves from this near, in metres.
const WAVES_AGAIN := 14.0
const WAVES_AT_WALKER := 2.4
var _waved := {}
## Someone this near the line from the camera to the player's person is in the
## way, in metres, and is drawn this faintly.
const IN_VIEW := 0.42
const FADED := 0.2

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
## Out of a stroll, a rest or a bit of fun at home, this many are in the outskirts;
## and out of their work, this many are at one of the land's sites
## (XoriaVillagerLives.SITES) rather than at their own post.
const OUTSKIRTS := 0.4
const AT_A_SITE := 0.6
## Of those who go visiting, this many go up to someone there.
const CALLS_ON := 0.7
## Two people from different lands who come this close stop to talk, if either
## has been without company for a while.
const RUNS_INTO := 1.7
const WANTS_COMPANY := 0.75
## Visitors this near a new mark turn to watch and clap.
const WATCHES_FROM := 7.0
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
## Finds their way over it.
var ways: XoriaWalkWays
## Who each one is on the way to talk to (-1 for nobody).
var _to_meet := PackedInt32Array()
## Ways looked for in this frame: one who can wait does so, so that a frame never
## holds more than one long look (see advance).
var _looked := 0
## The ground round each place there is work, by where that is: worked out once.
var _site_ground := {}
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
	_to_meet.clear()
	if per_land < 0:
		per_land = PER_LAND_PHONE if XoriaPhoneTier.is_phone() else PER_LAND
	if world and world.walkable() and walk == null:
		var baked := XoriaWalkMap.new()
		walk = baked if baked.load_baked() else null
	if walk and world and ways == null:
		var rafts := {}
		for mv in 81:
			if world.fields.swell(mv) > 0.0:
				rafts[mv] = [_middle(mv), _field_reach(mv)]
		ways = XoriaWalkWays.new(walk, rafts)
		ways.landing_ok = func(p: Vector2) -> bool: return may_stand(p, false)
		props.hang_ladders(walk)
	_forget_ground()
	for l in 9:
		var cast := XoriaVillagerFigure.people(XoriaLandArt.LANDS[l])
		for i in per_land:
			var b = BRAIN.new(l, 7919 * (l + 1) + 104729 * i)
			b.calm = reduced_motion
			b.ways = ways
			for k in 12:
				b.position = random_spot(l, b.rng)
				if not _crowded(b, b.position):
					break
			b.timer = b.rng.randf_range(0.0, 3.0)
			brains.append(b)
			var who: Dictionary = cast[i % cast.size()]
			var mind := XoriaVillagerMind.new(XoriaLandArt.LANDS[l], who.name, b.rng)
			b.pace = 1.45 if mind.has(Quirk.RACER) else (0.7 if mind.has(Quirk.LATE) else 1.0)
			mind.can_roam = ways != null
			minds.append(mind)
			_to_meet.append(-1)
			_chores.append({})
			_lamps_left.append([])
			_riding.append(-1)
			_shore.append(Vector2.ZERO)
			_posts.append(random_spot(l, b.rng, b.position))
			var fig := XoriaVillagerFigure.new()
			fig.become(who)
			add_child(fig)
			figures.append(fig)
	borrowed = -1
	_waved.clear()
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
		_step_off_all()
		var c := _middle(mv)
		for i in brains.size():
			var b: XoriaVillagerBrain = brains[i]
			if b.land != l or whereabouts(i) != l or b.is_crossing() or b.state == BRAIN.State.GATHER or b.state == BRAIN.State.CHEER:
				continue
			if minds[i].has(Quirk.WORRIER):
				_hurry(b, spot_round(mv, b.rng, b.position), [Act.WORRY], 3.0, c)
			elif b.state == BRAIN.State.PAUSE and b.act() == Act.STAND:
				b.facing = c


## True when a ground point in board space may be stood on by an animal or a
## villager who keeps to the fields of land l. on_ground false leaves out whether
## there is ground (for a spot aboard a raft): only the fields and the marks count.
func is_free(l: int, p: Vector2, on_ground := true) -> bool:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	if absf(p.x - c.x) > half or absf(p.y - c.z) > half:
		return false
	return may_stand(p, on_ground)


## True when a ground point anywhere on the island may be stood on.
func may_stand(p: Vector2, on_ground := true) -> bool:
	# The map first: one look-up, and it rules out most spots.
	if not on_ground:
		pass
	elif walk:
		if walk.stretch_at(p) == 0:
			return false
	elif world and world.terrain.height_at(p.x, p.y) > OBSTACLE:
		return false
	for ground: Rect2 in _kept_clear[XoriaWalkMap.land_at(p)]:
		if ground.has_point(p):
			return false
	return chosen < 0 or not _ground_of(chosen, false).has_point(p)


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
	if ways:
		ways.open_all()
	for mv in 81:
		if _marked[mv] != 0:
			_close(mv)


## Keeps the ground of a marked field clear, in its own land and in any other it
## reaches into: a field at a land's south edge casts its shadow over the next.
func _close(mv: int) -> void:
	var ground := _ground_of(mv, true)
	for l in 9:
		var c := G.land_center(l)
		var land := Rect2(c.x - G.LAND_SIZE * 0.5, c.z - G.LAND_SIZE * 0.5, G.LAND_SIZE, G.LAND_SIZE)
		# The outer lands run on past the board, whose edge has no shadow of its own.
		if l == R.land_of(mv) or land.intersects(ground):
			_kept_clear[l].append(ground)
			if _open[l] != null:
				var left := PackedVector2Array()
				for p: Vector2 in _open[l]:
					if not ground.has_point(p):
						left.append(p)
				_open[l] = left
	if ways:
		ways.close(ground, mv if is_raft(mv) else -1)


## One more mark: what is left of its land shrinks.
func _keep_clear(mv: int) -> void:
	if _marked[mv] != 0:
		return
	_marked[mv] = 1
	_close(mv)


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
func can_step(from: Vector2, to: Vector2) -> bool:
	if walk == null:
		return is_free(XoriaWalkMap.land_at(from), to)
	return may_stand(to) and walk.stretch_at(from) == walk.stretch_at(to)


## True when a villager can get from one spot to another, over links too.
func reaches(from: Vector2, to: Vector2) -> bool:
	if ways == null:
		return XoriaWalkMap.land_at(from) == XoriaWalkMap.land_at(to) \
			and (walk == null or walk.stretch_at(from) == walk.stretch_at(to))
	return ways.reaches(from, to)


## A free spot among the fields of land l, picked at random. Given where a
## villager stands, one they can get to; without, anywhere there.
func random_spot(l: int, rng: RandomNumberGenerator, from := Vector2.INF) -> Vector2:
	var ground := _open_ground(l)
	for i in TRIES if not ground.is_empty() else 0:
		var half := XoriaWalkMap.CELL * 0.5
		var p := ground[rng.randi() % ground.size()] \
			+ Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if is_free(l, p) and (from == Vector2.INF or reaches(from, p)):
			return p
	if from != Vector2.INF:
		return from
	var c := G.land_center(l)
	return nearest_free(l, Vector2(c.x, c.z))


## A free spot in the outskirts of land l, out between the board and the island's
## rim, that a villager can get to from where they stand; Vector2.INF when there
## is none, as in the village green, which has other lands all round it.
func outskirts_spot(l: int, rng: RandomNumberGenerator, from: Vector2) -> Vector2:
	if ways == null or l == 4:
		return Vector2.INF
	var c := G.land_center(l)
	var near := Vector2(c.x, c.z) - Vector2.ONE * G.LAND_SIZE * 0.5
	var far := near + Vector2.ONE * G.LAND_SIZE
	var rim := XoriaRoundIsland.RADIUS
	near = Vector2(-rim if l % 3 == 0 else near.x, -rim if l < 3 else near.y)
	far = Vector2(rim if l % 3 == 2 else far.x, rim if l > 5 else far.y)
	for i in TRIES * 3:
		var p := Vector2(rng.randf_range(near.x, far.x), rng.randf_range(near.y, far.y))
		if not XoriaWalkMap.on_the_board(p) and may_stand(p) and reaches(from, p):
			return p
	return Vector2.INF


## Which land someone is in now, its outskirts included.
func whereabouts(i: int) -> int:
	return XoriaWalkMap.land_at(brains[i].position)


## True when someone else stands at a spot or is on the way there.
func _crowded(who: XoriaVillagerBrain, p: Vector2) -> bool:
	for b: XoriaVillagerBrain in brains:
		if b != who and (b.position.distance_squared_to(p) < ELBOW_ROOM
				or b.target.distance_squared_to(p) < ELBOW_ROOM):
			return true
	return false


## A free spot in a land that a villager can get to with nobody else at it, clear
## of a great mark if there is one. outskirts is how likely it is to be out past
## the fields.
func _roomy_spot(b: XoriaVillagerBrain, l: int = -1, outskirts := 0.0) -> Vector2:
	var p := b.position
	if l < 0:
		l = b.land
	var out := outskirts > 0.0 and b.rng.randf() < outskirts
	for k in 6:
		p = outskirts_spot(l, b.rng, b.position) if out else Vector2.INF
		if p == Vector2.INF:
			p = random_spot(l, b.rng, b.position)
		if not _crowded(b, p) and not _under_great_mark(XoriaWalkMap.land_at(p), p):
			break
	return p


## A free spot a step or so from a point that a villager can get to, or the
## villager's own spot when there is none.
func _spot_by(b: XoriaVillagerBrain, at: Vector2, near := 0.85, far := 1.3) -> Vector2:
	for k in 16:
		var q := at + Vector2.from_angle(b.rng.randf() * TAU) * b.rng.randf_range(near, far)
		if (may_stand(q) if walk else can_step(b.position, q)) and reaches(b.position, q) \
				and not _crowded(b, q):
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
		if is_free(l, p) and (from == Vector2.INF or reaches(from, p)):
			return p
	if from == Vector2.INF:
		return random_spot(l, rng)
	return nearest_free(l, Vector2(fc.x, fc.z), from)


## Whoever stands where they may not steps off.
func _step_off_all() -> void:
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if _riding[i] >= 0:
			# Aboard a raft about to be played (or with a mark now): back ashore.
			if not may_stand(b.position, false):
				_hop_ashore(i)
				b.busy([Act.STAND], b.rng.randf_range(0.5, 1.5))
			continue
		if b.is_crossing():
			# On the way to somewhere they may no longer stand.
			if may_stand(b.target, false) and may_stand(b.position, false):
				continue
			b.busy([Act.STAND], b.rng.randf_range(0.5, 1.5))
		if not may_stand(b.position):
			b.position = _way_off(b)
			b.busy([Act.STAND], b.rng.randf_range(0.5, 1.5))


## Where someone standing where they may not goes: the nearest free ground in the
## land they are in, or when that is full, its outskirts or the next land.
func _way_off(b: XoriaVillagerBrain) -> Vector2:
	var l := XoriaWalkMap.land_at(b.position)
	var best := nearest_free(l, b.position)
	if walk == null or may_stand(best):
		return best
	var near := INF
	for k in 9:
		var p := nearest_free(k, b.position) if k != l else _nearest_outside(b.position)
		if may_stand(p) and p.distance_squared_to(b.position) < near:
			near = p.distance_squared_to(b.position)
			best = p
	return best


## The nearest free ground past the board's edge, looking outward ring by ring.
func _nearest_outside(p: Vector2) -> Vector2:
	for ring in range(1, 40):
		var r := ring * XoriaWalkMap.CELL * 2.0
		for k in 24:
			var q := p + Vector2.from_angle(TAU * k / 24.0) * r
			if not XoriaWalkMap.on_the_board(q) and may_stand(q):
				return q
	return p


## The free ground nearest to a point; the point itself when the land has none
## left (they are drawn only where they may stand). Given where a villager
## stands, the nearest they can walk to, or where they are.
func nearest_free(l: int, p: Vector2, from := Vector2.INF) -> Vector2:
	var best := p if from == Vector2.INF else from
	var near := INF if from == Vector2.INF else from.distance_squared_to(p)
	for q in _open_ground(l):
		var d := q.distance_squared_to(p)
		if d < near and is_free(l, q) and (from == Vector2.INF or reaches(from, q)) \
				and (ways == null or not ways.in_pocket(q)):
			near = d
			best = q
	return best


# --- Game events --------------------------------------------------------------

## A mark has landed, by a player: a few of that land's villagers come round,
## and everyone there takes note.
func on_mark(mv: int, by: int = R.NONE) -> void:
	var l := R.land_of(mv)
	_keep_clear(mv)
	_step_off_all()
	var c := _middle(mv)
	var coming := []
	for i in brains.size():
		if brains[i].land != l:
			if whereabouts(i) == l:
				_watch(i, c, [Act.STAND, Act.CLAP])
			continue
		minds[i].saw_mark(mv, by)
		if brains[i].is_crossing():
			continue
		if whereabouts(i) != l:
			# Away: they hear of it, and miss home the more.
			minds[i].homesick += 0.3
			continue
		if not minds[i].has(Quirk.SHY):
			coming.append(i)
	coming.sort_custom(func(a: int, b: int) -> bool: return _keenness(a, c) < _keenness(b, c))
	# Those with a chore for a new mark see to it first.
	var busy_with_chore := []
	for i in brains.size():
		if brains[i].land == l and whereabouts(i) == l and _chore_for_mark(i, mv):
			busy_with_chore.append(i)
	coming = coming.filter(func(i: int) -> bool: return not i in busy_with_chore)
	for i: int in coming.slice(0, GATHERERS - mini(busy_with_chore.size(), 1)):
		var b: XoriaVillagerBrain = brains[i]
		_hurry(b, spot_round(mv, b.rng, b.position), minds[i].at_mark(by, b.rng),
			b.rng.randf_range(2.2, 4.0), c)
	for i: int in coming.slice(GATHERERS - mini(busy_with_chore.size(), 1)):
		if minds[i].has(Quirk.POINTER):
			brains[i].busy([Act.POINT], 3.0, c)


## Sends someone hurrying to a spot by whatever way there is.
func _hurry(b: XoriaVillagerBrain, spot: Vector2, acts: Array, seconds: float, toward: Vector2) -> void:
	b.gather_by(_trip(b.position, spot), acts, seconds, toward)


## A visitor standing about near something that happens turns to it.
func _watch(i: int, at: Vector2, acts: Array) -> void:
	var b: XoriaVillagerBrain = brains[i]
	if b.state == BRAIN.State.PAUSE and not b.is_crossing() and _riding[i] < 0 and b.act() != Act.NAP \
			and b.position.distance_to(at) < WATCHES_FROM:
		b.busy(acts, b.rng.randf_range(2.5, 4.0), at)


## How soon someone sets out for a mark, lowest first: near ones do, and those
## who are always first.
func _keenness(i: int, at: Vector2) -> float:
	var far: float = brains[i].position.distance_to(at)
	return far * 0.3 if minds[i].has(Quirk.EARLY) else far


## A land was won by a player: all of its villagers react where they stand, at
## home or away, and its visitors clap.
func on_land_won(l: int, owner: int = R.NONE) -> void:
	_won[l] = owner
	_set_restless()
	var c := G.land_center(l)
	for i in brains.size():
		if brains[i].land != l:
			if whereabouts(i) == l:
				_watch(i, Vector2(c.x, c.z), [Act.CLAP])
			continue
		minds[i].saw_land_won(owner)
		if brains[i].is_crossing():
			# Half way over a bridge or up a ladder: they get to the end first.
			continue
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
		b.gather_by(_trip(b.position, spot), [Act.WORK, Act.STAND, Act.POINT], 4.0, c)
		return true
	else:
		return false
	_chores[i] = {"kind": kind, "move": mv, "spot": spot, "at": at, "until": _clock + CHORE_SECONDS}
	b.gather_by(_trip(b.position, spot), acts, b.rng.randf_range(2.5, 4.0), c)
	return true


## A spot round a field that someone can walk to in a straight line, if there is
## one; any spot round it otherwise.
func _walkable_spot_round(mv: int, b: XoriaVillagerBrain) -> Vector2:
	var first := spot_round(mv, b.rng, b.position)
	if clear_walk(b.position, first):
		return first
	for k in 16:
		var p := spot_round(mv, b.rng, b.position)
		if clear_walk(b.position, p):
			return p
	return first


## The way from one spot to another: straight there where there is no walk map or
## no way that marks leave open (they go as far as they can then).
func _trip(from: Vector2, to: Vector2) -> XoriaWalkWays.Way:
	if ways and from.distance_squared_to(to) > 0.0001:
		_looked += 1
		var found := ways.way(from, to)
		if found.found():
			return found
	var straight := XoriaWalkWays.Way.new()
	straight.add(to, XoriaWalkWays.WALK)
	return straight


## True when a villager can walk straight from one spot to another.
func clear_walk(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / (XoriaWalkMap.CELL * 0.8))
	var was := from
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		if not can_step(was, p):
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
			if not may_stand(p):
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
	var l := whereabouts(i)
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
				if is_free(l, q) and reaches(b.position, q):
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
	if _marked[mv] != 0 or mv == chosen or not may_stand(chore.aboard, false):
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
		var best := foot if is_free(l, foot) and reaches(from, foot) else Vector2.INF
		for ring in range(1, 6):
			if best != Vector2.INF:
				break
			for a in 8:
				var q := foot + Vector2.from_angle(TAU * a / 8.0) * ring * LAMP_STAND / 5.0
				if is_free(l, q) and reaches(from, q):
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


## A free spot by a lit lamp in the land someone is in, or Vector2.INF.
func _by_a_lamp(b: XoriaVillagerBrain) -> Vector2:
	var l := XoriaWalkMap.land_at(b.position)
	var lights := night_lights_of(l)
	if lights == null:
		return Vector2.INF
	var lit := []
	for k in lights.lamp_count():
		if lights.is_lamp_lit(k):
			lit.append(k)
	if lit.is_empty():
		return Vector2.INF
	var at := lights.lamp_at(lit[b.rng.randi() % lit.size()])
	var c := G.land_center(l)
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

## Decides what a villager does next and gives the first point of the way there.
func _next_spot(i: int) -> Vector2:
	var b: XoriaVillagerBrain = brains[i]
	var mind := minds[i]
	var here := whereabouts(i)
	var marks := 0
	for field in 9:
		marks += _marked[here * 9 + field]
	if _riding[i] >= 0:
		# Done aboard: back ashore, then on with their day.
		_hop_ashore(i)
	_to_meet[i] = -1
	if not _lamps_left[i].is_empty():
		# The lamps come first tonight.
		return _next_lamp(i)
	mind.away = here != b.land
	var plan := mind.decide(_is_night(), marks, b.rng)
	if XoriaLandArt.LANDS[here] == "pirate_cove" and (plan == Plan.STROLL or plan == Plan.PLAY \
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
			var site := _site_spot(i) if b.rng.randf() < AT_A_SITE else []
			if not site.is_empty():
				spot = site[0]
				toward = site[1]
			else:
				spot = _posts[i]
				if not may_stand(spot) or not reaches(b.position, spot) or _crowded(b, spot) \
						or _under_great_mark(b.land, spot):
					# Somewhere else will have to do from now on.
					spot = _roomy_spot(b)
					_posts[i] = spot
		Plan.CHAT:
			var f := _company_for(i)
			if f < 0:
				spot = _roomy_spot(b, here)
			else:
				_to_meet[i] = f
				toward = _bound_for(f)
				spot = _spot_by(b, toward)
		Plan.VISIT:
			var to := _land_to_visit(b)
			var host := _someone_in(to, i) if b.rng.randf() < CALLS_ON else -1
			if host >= 0:
				_to_meet[i] = host
				toward = _bound_for(host)
				spot = _spot_by(b, toward)
			if spot == b.position:
				spot = _roomy_spot(b, to, OUTSKIRTS)
		Plan.HOME:
			spot = _roomy_spot(b, b.land, OUTSKIRTS)
		Plan.LOOK:
			spot = spot_round(mind.to_see, b.rng, b.position)
			toward = _middle(mind.to_see)
		_:
			var lead := _lead_of(i)
			if plan == Plan.STROLL and lead >= 0:
				spot = _spot_by(b, _bound_for(lead))
			else:
				spot = _roomy_spot(b, here, OUTSKIRTS)
			if _is_night() and (plan == Plan.REST or plan == Plan.PLAY) \
					and b.rng.randf() < BY_THE_LAMPS:
				var by_lamp := _by_a_lamp(b)
				if by_lamp != Vector2.INF:
					spot = by_lamp
	b.will_do(mind.poses(b.rng), mind.spell(b.rng), toward)
	if plan == Plan.STROLL or plan == Plan.PLAY or plan == Plan.REST \
			or (plan == Plan.VISIT and _to_meet[i] < 0) or plan == Plan.HOME:
		_take_along(i, spot)
	return _set_off(b, spot)


## Where someone will be: where they stand, or where they are on their way to.
func _bound_for(i: int) -> Vector2:
	var b: XoriaVillagerBrain = brains[i]
	if b.state == BRAIN.State.PAUSE:
		return b.position
	return b.target if b.route.is_empty() else b.route[b.route.size() - 1]


## A place in their land where someone has work to do: [where to stand, what they
## face], or empty when there is none they can get to.
func _site_spot(i: int) -> Array:
	var b: XoriaVillagerBrain = brains[i]
	if ways == null:
		return []
	var sites: Array = XoriaVillagerLives.SITES.get(XoriaLandArt.LANDS[b.land], []).filter(
		func(s: Array) -> bool: return s[2].is_empty() or minds[i].person in s[2])
	if sites.is_empty():
		return []
	var site: Array = sites[b.rng.randi() % sites.size()]
	if not _site_ground.has(site[0]):
		_site_ground[site[0]] = _ground_round(site[0], site[1])
	var round_it: Array[Vector2] = _site_ground[site[0]]
	for k in 24 if not round_it.is_empty() else 0:
		var spot: Vector2 = round_it[b.rng.randi() % round_it.size()]
		if may_stand(spot) and reaches(b.position, spot) and not _crowded(b, spot):
			return [spot, site[0]]
	return []


## The middles of the cells round a spot that have ground to stand on.
func _ground_round(at: Vector2, reach: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var r := ceili(reach / XoriaWalkMap.CELL)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var p := XoriaWalkMap.middle(XoriaWalkMap.cell_of(at + Vector2(dx, dz) * XoriaWalkMap.CELL))
			if p.distance_to(at) <= reach and walk.stretch_at(p) != 0:
				out.append(p)
	return out


## The land someone goes to visit: one beside theirs, so any may be the village
## green's.
func _land_to_visit(b: XoriaVillagerBrain) -> int:
	@warning_ignore("integer_division")
	var home := Vector2i(b.land % 3, b.land / 3)
	var near := []
	for l in 9:
		@warning_ignore("integer_division")
		var d := (Vector2i(l % 3, l / 3) - home).abs()
		if l != b.land and maxi(d.x, d.y) == 1:
			near.append(l)
	return near[b.rng.randi() % near.size()]


## Someone at rest in a land for a visitor to go up to, or -1.
func _someone_in(l: int, visitor: int) -> int:
	var there := []
	for k in brains.size():
		if k != visitor and whereabouts(k) == l and brains[k].land != brains[visitor].land \
				and brains[k].state == BRAIN.State.PAUSE and _riding[k] < 0 and brains[k].act() != Act.NAP \
				and reaches(brains[visitor].position, brains[k].position):
			there.append(k)
	return -1 if there.is_empty() else there[brains[visitor].rng.randi() % there.size()]


## Who someone longing for company goes to: at home their friend, if they can get
## to them; away, whoever is there.
func _company_for(i: int) -> int:
	var f := _friend_of(i)
	if f >= 0 and _riding[f] < 0 and whereabouts(f) == whereabouts(i) \
			and reaches(brains[i].position, _bound_for(f)):
		return f
	return _someone_in(whereabouts(i), i)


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
	return b.take(_trip(b.position, spot))


## Someone setting off: the one they walk with comes too, if they are near and
## doing nothing much.
func _take_along(i: int, spot: Vector2) -> void:
	var c := companion_of(i)
	if c < 0:
		return
	var b: XoriaVillagerBrain = brains[i]
	var other: XoriaVillagerBrain = brains[c]
	if other.state != BRAIN.State.PAUSE or _riding[c] >= 0 or not seen_doing(c) in [Act.STAND, Act.SULK] \
			or not _chores[c].is_empty() or not _lamps_left[c].is_empty() \
			or other.position.distance_to(b.position) > WALKS_WITH_FROM:
		return
	var beside := _spot_by(other, spot)
	if beside == other.position:
		return
	minds[c].plan = minds[i].plan
	other.will_do(minds[c].poses(other.rng), minds[c].spell(other.rng), spot)
	other.walk_with(b, _set_off(other, beside))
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


## Someone has reached whoever they set out to see: if that one is free, they talk.
func _meet(i: int) -> void:
	var f := _to_meet[i]
	_to_meet[i] = -1
	if f < 0:
		return
	var b: XoriaVillagerBrain = brains[i]
	var other: XoriaVillagerBrain = brains[f]
	if other.state != BRAIN.State.PAUSE or other.position.distance_to(b.position) > 2.0 \
			or other.act() == Act.NAP:
		return
	_talk(i, f, b.timer)


func _talk(i: int, f: int, seconds: float) -> void:
	var b: XoriaVillagerBrain = brains[i]
	var other: XoriaVillagerBrain = brains[f]
	var from_afar := b.land != other.land
	b.busy(minds[i].chat(minds[f], true, from_afar), seconds, other.position)
	other.busy(minds[f].chat(minds[i], false, from_afar), seconds, b.position)
	minds[i].company = 0.0
	minds[f].company = 0.0
	met.emit(i, f, seconds)


## People of different lands who run into each other, at a border or on a visit,
## stop to talk if either could do with company.
func _run_into() -> void:
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if b.state != BRAIN.State.WANDER or b.is_crossing() or not _chores[i].is_empty() \
				or not _lamps_left[i].is_empty() or _to_meet[i] >= 0:
			continue
		for k in brains.size():
			var other: XoriaVillagerBrain = brains[k]
			if other.land == b.land or other.position.distance_squared_to(b.position) > RUNS_INTO * RUNS_INTO:
				continue
			if other.state == BRAIN.State.PAUSE and _riding[k] < 0 and other.act() != Act.NAP \
					and _chores[k].is_empty() and minds[k].company + minds[i].company > WANTS_COMPANY * 2.0:
				_talk(i, k, b.rng.randf_range(5.0, 8.0))
				break


## Who an animal here could come up to: someone near enough who is standing about
## awake, or -1.
func someone_free(l: int, near: Vector2, reach: float) -> int:
	var best := -1
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		var far := b.position.distance_to(near)
		if whereabouts(i) == l and far < reach and b.state == BRAIN.State.PAUSE and b.act() != Act.NAP \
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
	if borrowed >= 0:
		_greet_walker()
		return
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if b.state != BRAIN.State.PAUSE or b.act() == Act.NAP:
			continue
		var far := eye.distance_to(_shown[i])
		if far < ALL_GREET_FROM or (far < GREETS_FROM and minds[i].has(Quirk.GREETER)):
			b.busy([Act.WAVE], 1.5, Vector2(eye.x, eye.z))


## Those standing about wave as the player walks up to them.
func _greet_walker() -> void:
	var at := _shown[borrowed]
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if i == borrowed or b.state != BRAIN.State.PAUSE or b.act() == Act.NAP \
				or _shown[i].distance_to(at) > WAVES_AT_WALKER or _waved.get(i, -INF) > _clock - WAVES_AGAIN:
			continue
		_waved[i] = _clock
		b.busy([Act.WAVE], 1.5, Vector2(at.x, at.z))


# --- Someone to walk about as (Explore's Walk) ------------------------------------

## Whoever is this near is as good as right there, in metres.
const AT_HAND := 4.0


## Picks someone near a spot for the player to walk about as: of those on the
## ground, a tall one with their hands free, unless only others are near.
## Returns who, or -1.
func borrow_near(at: Vector2) -> int:
	give_back()
	var best := -INF
	for i in brains.size():
		var b: XoriaVillagerBrain = brains[i]
		if _riding[i] >= 0 or b.is_crossing() or not figures[i].visible \
				or (walk != null and walk.stretch_at(b.position) == 0):
			continue
		var off := maxf(b.position.distance_to(at) - AT_HAND, 0.0)
		var suits := figures[i].tall * 20.0 + (0.0 if figures[i].still else 4.0) - off
		if suits > best:
			best = suits
			borrowed = i
	if borrowed >= 0:
		_chores[borrowed] = {}
		_to_meet[borrowed] = -1
		_leap[borrowed] = 1.0
		brains[borrowed].busy([Act.STAND], INF)
	return borrowed


## Where someone is drawn now, in board space.
func standing_at(i: int) -> Vector3:
	return _shown[i]


## How far a cheering hop or raised arms take them over their own height, in metres.
const HOPS := 0.25


## The room someone takes up where they are drawn now, in board space.
func body(i: int) -> XoriaPassers.Body:
	var fig := figures[i]
	var box := fig.mesh.get_aabb()
	var half := maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
	return XoriaPassers.Body.new(_shown[i], half * fig.tall, _shown[i].y + box.end.y * fig.tall + HOPS)


## Where whoever the player walks about as has got to, so that the others step
## round them, wave and come up to them.
func borrowed_at(at: Vector3, heading: float) -> void:
	if borrowed < 0:
		return
	_shown[borrowed] = at
	brains[borrowed].position = Vector2(at.x, at.z)
	brains[borrowed].target = brains[borrowed].position
	brains[borrowed].heading = heading


## They go back to their own life, from the nearest ground they can stand on.
func give_back() -> void:
	if borrowed < 0:
		return
	var i := borrowed
	borrowed = -1
	for f in figures:
		f.seen = 1.0
	var b: XoriaVillagerBrain = brains[i]
	if walk and walk.stretch_at(b.position) == 0:
		b.position = _way_off(b)
	b.busy([Act.STAND], 1.0)


## Fades whoever stands between the camera and the player's person, and brings
## the others back.
func fade_between(eye: Vector3, person: Vector3, delta: float) -> void:
	for i in figures.size():
		var blocks := false
		if i != borrowed and _shown[i].distance_squared_to(person) < 40.0:
			var middle := _shown[i] + Vector3.UP * 0.5 * figures[i].tall
			var near := Geometry3D.get_closest_point_to_segment(middle, eye, person)
			var off := near - middle
			blocks = Vector2(off.x, off.z).length() < IN_VIEW and absf(off.y) < 0.75 \
				and near.distance_to(person) > IN_VIEW
		figures[i].seen = move_toward(figures[i].seen, FADED if blocks else 1.0, delta * 5.0)


## How far to move to make room for the people round a spot, in metres.
func room_push(at: Vector3, room: float) -> Vector2:
	var push := Vector2.ZERO
	for i in figures.size():
		if i == borrowed or not figures[i].visible or absf(_shown[i].y - at.y) > 0.7:
			continue
		var off := Vector2(at.x - _shown[i].x, at.z - _shown[i].z)
		var far := off.length()
		if far < room and far > 0.001:
			push += off / far * (room - far)
	return push


# --- Every frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	_looked = 0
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
		if ways:
			_run_into()
	for i in brains.size():
		if i == borrowed:
			continue
		var b: XoriaVillagerBrain = brains[i]
		minds[i].live(delta)
		if _looked > 0 and b.state == BRAIN.State.PAUSE and b.timer <= delta:
			# Someone else is looking for their way in this frame.
			b.timer = delta * 1.01
		b.step(delta, func(p: Vector2) -> bool: return can_step(b.position, p),
			_next_spot.bind(i))
		if walk and b.state == BRAIN.State.PAUSE and _riding[i] < 0 and walk.stretch_at(b.position) == 0:
			# Turned back on a raft or a bridge's end: a leap to the nearest ground.
			b.position = _way_off(b)
			b.target = b.position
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
			elif _to_meet[i] >= 0 and b.state == BRAIN.State.PAUSE:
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
## raft they are aboard as it rides the swell, or part way over a link.
func _standing(b: XoriaVillagerBrain, i: int = -1) -> Vector3:
	var raft := _riding[i] if i >= 0 else -1
	if b.is_crossing():
		if b.by < XoriaWalkWays.DECK_OF_RAFT:
			return Vector3(b.position.x, ways.height(b.by, b.position), b.position.y)
		raft = b.by - XoriaWalkWays.DECK_OF_RAFT
	if raft >= 0:
		var mv := raft
		var rest := _field_centre(mv)
		var at_rest := Vector3(b.position.x, rest.y, b.position.y)
		if world == null:
			return at_rest
		return world.fields.pose(mv) * (world.fields.rest_pose(mv).affine_inverse() * at_rest)
	var y := walk.height_at(b.position) if walk else 0.0
	return Vector3(b.position.x, y, b.position.y)


func _place_figures(delta: float) -> void:
	for i in figures.size():
		if i == borrowed:
			continue
		var b: XoriaVillagerBrain = brains[i]
		var at := _standing(b, i)
		if _shown[i].distance_squared_to(at) > LEAP_FROM * LEAP_FROM and _leap[i] >= 1.0 and not b.is_crossing():
			_leap_from[i] = _shown[i]
			_leap[i] = 0.0
		if _leap[i] < 1.0:
			_leap[i] = minf(_leap[i] + delta / LEAP_SECONDS, 1.0)
			var t := _leap[i]
			var up := LEAP_HEIGHT + absf(at.y - _leap_from[i].y) * 0.5
			at = _leap_from[i].lerp(at, t) + Vector3.UP * up * 4.0 * t * (1.0 - t)
		_shown[i] = at
		# Nowhere left to stand in a full land: they step out of the picture.
		figures[i].visible = walk == null or _riding[i] >= 0 or b.is_crossing() or walk.stretch_at(b.position) != 0
		if not figures[i].visible:
			continue
		var fig := figures[i]
		fig.walked = b.walked
		fig.pose(seen_doing(i) if _leap[i] >= 1.0 else Act.LEAP,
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
