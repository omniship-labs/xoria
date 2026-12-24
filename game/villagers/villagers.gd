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
## - They never hold up play: nothing waits for them.

## Two of them have met and talk for some seconds, the first having come to the
## other.
signal met(one: int, other: int, seconds: float)

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Act = XoriaVillagerFigure.Act
const Quirk = XoriaVillagerLives.Quirk
const Plan = XoriaVillagerMind.Plan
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
	if per_land < 0:
		per_land = PER_LAND_PHONE if OS.has_feature("mobile") else PER_LAND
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
		_shown[i] = _standing(brains[i])
	_recall()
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
	_step_off_all()


func clear_marks() -> void:
	_marked.fill(0)
	_forget_ground()
	_won.fill(R.NONE)
	for mind in minds:
		mind.new_game()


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
	for b in brains:
		if l >= 0 and b.land != l:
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
	for i: int in coming.slice(0, GATHERERS):
		var b: XoriaVillagerBrain = brains[i]
		b.gather_at(spot_round(mv, b.rng, b.position), minds[i].at_mark(by, b.rng),
			b.rng.randf_range(2.2, 4.0), c)
	for i: int in coming.slice(GATHERERS):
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


## The game is over: everyone remembers how it went in their land.
func on_game_over(board: XoriaBoard) -> void:
	for i in brains.size():
		minds[i].remember(board.land_owner[brains[i].land])
	_save_memories()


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
	var plan := mind.decide(world != null and world.night, marks, b.rng)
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
	b.will_do(mind.poses(b.rng), mind.spell(b.rng), toward)
	return spot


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
		if b.land == l and far < reach and b.state == BRAIN.State.PAUSE and b.act() != Act.NAP:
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
			if minds[i].plan == Plan.CHAT and b.state == BRAIN.State.PAUSE:
				_meet(i)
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
