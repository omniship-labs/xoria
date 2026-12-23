class_name XoriaVillagers
extends Node3D
## The villagers of all nine lands (issues #50 and #54, feature 14): where they
## are, and what the game's events mean to them. Each is one of their land's own
## people (XoriaVillagerFigure). Lives under the world's board, so everything is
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
##   field (never south of it) and cheer; when a land is won, all of its
##   villagers cheer.
## - They never hold up play: nothing waits for them.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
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
## Villagers keep this far apart when they pick a spot (metres, squared).
const ELBOW_ROOM := 0.8 * 0.8
## Room kept from a field's edge and from the land's edge, in metres.
const MARGIN := 0.35
## Things standing taller than this (metres) on the height map are in the way
## (only where there is no walk map).
const OBSTACLE := 0.6
## Sent further than this at once (their field was chosen), they leap there:
## how long the leap lasts and how high it goes at least, in metres.
const LEAP_FROM := 0.45
const LEAP_SECONDS := 0.45
const LEAP_HEIGHT := 0.35

var world: XoriaWorld
var brains: Array = []
var figures: Array[XoriaVillagerFigure] = []
## Fields with a mark on them, and the one being chosen (-1 for none).
var _marked := PackedByteArray()
var chosen := -1
var reduced_motion := false:
	set(v):
		reduced_motion = v
		for b in brains:
			b.calm = v

## Where they may stand (null until a world with painted lands is there).
var walk: XoriaWalkMap
## Where each figure was last drawn, and its leap: where from and how far
## through (1 when not leaping).
var _shown := PackedVector3Array()
var _leap_from := PackedVector3Array()
var _leap := PackedFloat32Array()
## The villagers' own clock, in seconds, so photo mode's pause stops them.
var _clock := 0.0


func _init() -> void:
	name = "Villagers"
	_marked.resize(81)
	_marked.fill(0)


## Makes the villagers: a fixed seed per villager, so the same people live in
## each land every time.
func populate(per_land: int = -1) -> void:
	for f in figures:
		f.queue_free()
	figures.clear()
	brains.clear()
	if per_land < 0:
		per_land = PER_LAND_PHONE if OS.has_feature("mobile") else PER_LAND
	if world and world.walkable() and walk == null:
		var baked := XoriaWalkMap.new()
		walk = baked if baked.load_baked() else null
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
			var fig := XoriaVillagerFigure.new()
			fig.become(cast[i % cast.size()])
			add_child(fig)
			figures.append(fig)
	_shown.resize(figures.size())
	_leap_from.resize(figures.size())
	_leap.resize(figures.size())
	_leap.fill(1.0)
	for i in figures.size():
		_shown[i] = _standing(brains[i])
	_place_figures(0.0)


# --- Where villagers may stand ------------------------------------------------

## Keeps the marks in step with a board, e.g. after a move, an undo or a new
## game; anyone now standing somewhere they may not steps off at once.
func sync(board: XoriaBoard) -> void:
	for mv in 81:
		_marked[mv] = 1 if board != null \
			and board.field_owner(R.land_of(mv), R.field_of(mv)) != R.NONE else 0
	_step_off_all()


func clear_marks() -> void:
	_marked.fill(0)


## The field a player is about to choose (-1 for none). Villagers step off it.
func set_chosen(mv: int) -> void:
	chosen = mv
	if mv >= 0:
		_step_off_all(R.land_of(mv))


## True when a ground point in board space may be stood on by a villager of
## land l.
func is_free(l: int, p: Vector2) -> bool:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	if absf(p.x - c.x) > half or absf(p.y - c.z) > half:
		return false
	# The map first: one look-up, and it rules out most spots.
	if walk:
		if walk.stretch_at(p) == 0:
			return false
	elif world and world.terrain.height_at(p.x, p.y) > OBSTACLE:
		return false
	for field in 9:
		var mv := l * 9 + field
		if _marked[mv] == 0 and mv != chosen:
			continue
		var fc := _field_centre(mv)
		var reach := _field_reach(mv) + MARGIN
		var d := p - Vector2(fc.x, fc.z)
		if absf(d.x) <= reach and absf(d.y) <= reach:
			return false
		# Just south of a marked field, a villager would stand in front of
		# its mark in the play view.
		if _marked[mv] != 0 and absf(d.x) <= reach and d.y > 0.0 and d.y <= reach + SHADOW:
			return false
	return true


func _field_centre(mv: int) -> Vector3:
	# Where it rests: the swell lifts and rocks a field but never moves it across.
	return world.fields.rest_pose(mv).origin if world else G.field_center(mv)


func _field_reach(mv: int) -> float:
	return world.fields.reach(mv) if world else G.FIELD_SIZE * 0.5


## True when a villager can walk on from one spot to another beside it.
func can_step(l: int, from: Vector2, to: Vector2) -> bool:
	return is_free(l, to) and (walk == null or walk.stretch_at(from) == walk.stretch_at(to))


## A free spot in land l, picked at random. Given where a villager stands, one
## on the same stretch of ground; without, anywhere in the land.
func random_spot(l: int, rng: RandomNumberGenerator, from := Vector2.INF) -> Vector2:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	for i in 60:
		var p := Vector2(c.x + rng.randf_range(-half, half), c.z + rng.randf_range(-half, half))
		if is_free(l, p) if from == Vector2.INF else can_step(l, from, p):
			return p
	if from != Vector2.INF:
		return from
	return _nearest_free(l, Vector2(c.x, c.z))


## True when someone else stands at a spot or is on the way there.
func _crowded(who: XoriaVillagerBrain, p: Vector2) -> bool:
	for b: XoriaVillagerBrain in brains:
		if b != who and b.land == who.land and (b.position.distance_squared_to(p) < ELBOW_ROOM
				or b.target.distance_squared_to(p) < ELBOW_ROOM):
			return true
	return false


## A free spot a villager can walk to with nobody else at it.
func _roomy_spot(b: XoriaVillagerBrain) -> Vector2:
	var p := b.position
	for k in 6:
		p = random_spot(b.land, b.rng, b.position)
		if not _crowded(b, p):
			break
	return p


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
	var best := from
	for i in 24:
		var p := random_spot(l, rng, from)
		if p.distance_squared_to(Vector2(fc.x, fc.z)) < best.distance_squared_to(Vector2(fc.x, fc.z)):
			best = p
	return best


## Whoever stands where they may not steps off: in one land, or in all (-1).
func _step_off_all(l: int = -1) -> void:
	for b in brains:
		if l >= 0 and b.land != l:
			continue
		if not is_free(b.land, b.position):
			b.position = _nearest_free(b.land, b.position)
			b.target = b.position
			b.state = BRAIN.State.PAUSE
			b.timer = b.rng.randf_range(0.5, 1.5)


## The nearest free point, looking out in rings; the point itself when the
## land has none left (they are drawn only where they may stand).
func _nearest_free(l: int, p: Vector2) -> Vector2:
	for ring in range(1, 50):
		var r := ring * 0.25
		for k in 16:
			var a := TAU * k / 16.0
			var q := p + Vector2(cos(a), sin(a)) * r
			if is_free(l, q):
				return q
	return p


# --- Game events --------------------------------------------------------------

## A mark has landed: a few of that land's villagers come round and cheer.
func on_mark(mv: int) -> void:
	_marked[mv] = 1
	var l := R.land_of(mv)
	_step_off_all(l)
	var mine := brains.filter(func(b) -> bool: return b.land == l)
	mine.sort_custom(func(a, b) -> bool:
		var c := _field_centre(mv)
		return a.position.distance_squared_to(Vector2(c.x, c.z)) \
			< b.position.distance_squared_to(Vector2(c.x, c.z)))
	for i in mini(GATHERERS, mine.size()):
		mine[i].gather_at(spot_round(mv, mine[i].rng, mine[i].position))


## A land was won: all of its villagers cheer where they stand.
func on_land_won(l: int) -> void:
	for b in brains:
		if b.land == l:
			b.cheer()


# --- Every frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	for b in brains:
		var l: int = b.land
		b.step(delta, func(p: Vector2) -> bool: return can_step(l, b.position, p),
			func() -> Vector2: return _roomy_spot(b))
	_place_figures(delta)


## Where a villager stands, on the ground under them.
func _standing(b: XoriaVillagerBrain) -> Vector3:
	var y := walk.height_at(b.position) if walk else 0.0
	return Vector3(b.position.x, y, b.position.y)


func _place_figures(delta: float) -> void:
	for i in figures.size():
		var b: XoriaVillagerBrain = brains[i]
		var at := _standing(b)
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
		figures[i].visible = walk == null or walk.stretch_at(b.position) != 0
		if not figures[i].visible:
			continue
		var fig := figures[i]
		fig.walked = b.walked
		fig.pose(b.act() if _leap[i] >= 1.0 else XoriaVillagerFigure.Act.CHEER,
			_clock + i * 1.7, delta, reduced_motion)
		fig.stand(at + Vector3.UP * b.hop(), b.heading)
