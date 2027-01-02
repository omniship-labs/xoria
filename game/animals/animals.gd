class_name XoriaAnimals
extends Node3D
## The animals of all nine lands (issue #537): where they are, and what the
## game's events mean to them. Lives under the world's board, beside the
## villagers, so everything is in board space.
##
## Rules, checked every frame:
## - Each land has its own animals, who stay in it.
## - Those that walk keep to the villagers' ground and rules: never on a field
##   being chosen or marked, never in front of a mark in the play view
##   (XoriaVillagers.is_free).
## - Those that swim keep to open water (XoriaWalkMap.water_at).
## - Birds in flight keep outside the board, so they never cross the play view.
## - A mark landing near sends the shy ones off and brings the curious ones.
## - Those that live by the water keep near it, where their land has any.
## - Now and then two that are near each other greet or play, or one comes up to a
##   villager for a pat.
## - They never hold up play: nothing waits for them.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Home = XoriaAnimalKinds.Home
const Temper = XoriaAnimalKinds.Temper
const Act = XoriaAnimalGait.Act
const Gait = XoriaAnimalKinds.Gait

## Animals per land on phones; elsewhere all of them.
const PER_LAND_PHONE := 4
## How near a mark has to land for an animal to mind, in metres.
const NEAR := 3.2
## How far it wanders at a time, and how far it runs from a mark.
const WANDER := 2.6
const RUNS := 2.4
## Room animals keep between them when they pick a spot (metres).
const ELBOW_ROOM := 0.55
## How fast a flock that scattered comes together again, per second.
const GATHERS := 0.35
## How big the cove's swell is where the animals swim: in the bay, and out at
## sea (sea_water.gdshader).
const BAY_SWELL := 0.08
const SEA_SWELL := 0.22
## A whale's round: seconds under, coming up, and how long it blows.
const WHALE_ROUND := 26.0
## Seconds between one's looks round for company, how near company has to be, and
## how long a chase goes on.
const LOOKS_ROUND := Vector2(7.0, 18.0)
const COMPANY := 4.5
## How far to each side of its way the drone needs the water to itself under
## it (metres, and the swimmer's own berth on top), and for how long (seconds).
const DIVE_WIDE := 0.35
const KEEPS_CLEAR := 9.0
const CHASE_SECONDS := Vector2(3.5, 6.0)
## How near a villager an animal comes, on top of its own length.
const PAT_REACH := 0.34
## How far over its own height a lifted head or a small hop takes an animal.
const LIFTS := 0.1
## The still animals the lands' own art came with, which these take over from.
const STILL_ONES: Array[String] = ["deer_*", "fox", "squirrel", "jay_*", "sheep*"]

## An animal did something it would make a sound for: it called, took fright,
## flew up, splashed back in or blew. at is in world space. The sound picks by kind.
signal called(kind: String, at: Vector3)

var world: XoriaWorld
var villagers: XoriaVillagers
var brains: Array[XoriaAnimalBrain] = []
var figures: Array[XoriaAnimalFigure] = []
## Each one's place in the cast (XoriaAnimalKinds.LANDS).
var parts: Array[Dictionary] = []
var _scattered := PackedFloat32Array()
var _heights := PackedFloat32Array()
var _next_call := PackedFloat32Array()
var _next_company := PackedFloat32Array()
## Chases going on: who is after whom, and for how much longer.
var _chases: Array[Dictionary] = []
## Birds sent off flutter over: where from and how far through (1 when not).
var _from := PackedVector3Array()
var _over := PackedFloat32Array()
var _clock := 0.0
## The way the drone dives along, and until when nothing swims there.
var _kept_clear := PackedVector2Array()
var _clear_until := -1.0
var reduced_motion := false:
	set(v):
		reduced_motion = v
		for b in brains:
			b.calm = v


func _init() -> void:
	name = "Animals"


func populate(per_land: int = -1) -> void:
	for f in figures:
		f.queue_free()
	brains.clear()
	figures.clear()
	parts.clear()
	_chases.clear()
	if per_land < 0:
		per_land = PER_LAND_PHONE if XoriaPhoneTier.is_phone() else 99
	for l in 9:
		var cast: Array = XoriaAnimalKinds.LANDS[XoriaLandArt.LANDS[l]]
		for i in mini(per_land, cast.size()):
			var part: Dictionary = cast[i].duplicate()
			part["place"] = i
			var b := XoriaAnimalBrain.new(l, part.kind, 6007 * (l + 1) + 7901 * i)
			b.calm = reduced_motion
			if part.has("stays"):
				b.kind = b.kind.duplicate()
				b.kind["home"] = Home.PERCH
			if part.has("at"):
				b.position = Vector2(part.at.x, part.at.z)
			else:
				b.position = _anywhere(b)
				if b.position == Vector2.INF:
					continue  # no room for its kind in this world
			var fig := XoriaAnimalFigure.new()
			fig.become(part.kind)
			add_child(fig)
			brains.append(b)
			figures.append(fig)
			parts.append(part)
	var n := brains.size()
	_scattered.resize(n)
	_scattered.fill(0.0)
	_over.resize(n)
	_over.fill(1.0)
	_from.resize(n)
	_heights.resize(n)
	_next_call.resize(n)
	_next_company.resize(n)
	for i in n:
		_heights[i] = _ground(i)
		_next_call[i] = brains[i].rng.randf_range(4.0, 40.0)
		_next_company[i] = brains[i].rng.randf_range(3.0, LOOKS_ROUND.y)
	_take_over()
	_show(0.0)


## Hides the still animals modelled into the lands.
func _take_over() -> void:
	if world == null or world.lands == null:
		return
	for l in 9:
		var land := world.lands.get_node_or_null("Land%d" % l)
		if land == null:
			continue
		for pattern in STILL_ONES:
			for node in land.find_children(pattern, "Node3D", true, false):
				(node as Node3D).visible = false
				world.detail.forget(node)
				for part in node.find_children("*", "GeometryInstance3D", true, false):
					world.detail.forget(part)


# --- Where they may be ----------------------------------------------------------

func _swims(b: XoriaAnimalBrain) -> bool:
	return b.kind.get("home", 0) == Home.WATER


func _walk() -> XoriaWalkMap:
	return villagers.walk if villagers else null


## Swimmers leave the way the drone is about to take under the water, and stay
## off it for a while (XoriaCameraRig.dives).
func make_way(way: PackedVector2Array) -> void:
	_kept_clear = way
	_clear_until = _clock + KEEPS_CLEAR
	for i in brains.size():
		var b := brains[i]
		if _swims(b) and _on_the_way(b, b.position):
			var near := way[0]
			for p in way:
				if p.distance_squared_to(b.position) < near.distance_squared_to(b.position):
					near = p
			_run(i, near)


func _on_the_way(b: XoriaAnimalBrain, p: Vector2) -> bool:
	if _clock > _clear_until:
		return false
	for at in _kept_clear:
		if at.distance_to(p) < DIVE_WIDE + _berth(b):
			return true
	return false


## True when an animal may be at a spot in its land.
func is_free(b: XoriaAnimalBrain, p: Vector2) -> bool:
	if _swims(b):
		var walk := _walk()
		if walk == null or walk.water_at(p) == 0 or XoriaWalkMap.land_at(p) != b.land:
			return false
		# Room for all of it, so nothing swims through a raft or a bank.
		var berth := _berth(b)
		for k in 8:
			if walk.water_at(p + Vector2.from_angle(TAU * k / 8.0) * berth) == 0:
				return false
		return true
	return villagers != null and villagers.is_free(b.land, p)


func _berth(b: XoriaAnimalBrain) -> float:
	return b.kind.get("berth", 0.0)


## True when it can go on from where it is to a spot beside it.
func can_step(b: XoriaAnimalBrain, to: Vector2) -> bool:
	if not is_free(b, to):
		return false
	var walk := _walk()
	if walk == null:
		return true
	return walk.water_at(b.position) == walk.water_at(to) if _swims(b) \
		else walk.stretch_at(b.position) == walk.stretch_at(to)


## True when a spot suits it: near water for those that live beside it.
func _suits(b: XoriaAnimalBrain, p: Vector2) -> bool:
	var walk := _walk()
	if walk == null or not b.kind.has("shore"):
		return true
	var reach: float = b.kind.shore
	for ring in range(1, ceili(reach / XoriaWalkMap.CELL) + 1):
		for k in 12:
			if walk.water_at(p + Vector2.from_angle(TAU * k / 12.0) * minf(ring * XoriaWalkMap.CELL, reach)) != 0:
				return true
	return false


func _anywhere(b: XoriaAnimalBrain) -> Vector2:
	var c := G.land_center(b.land)
	var half := G.LAND_SIZE * 0.5 - XoriaVillagers.MARGIN
	var second := Vector2.INF
	for k in 600:
		var p := Vector2(c.x + b.rng.randf_range(-half, half), c.z + b.rng.randf_range(-half, half))
		if is_free(b, p) and not _crowded(b, p):
			if _suits(b, p):
				return p
			second = p
	return second


func _crowded(who: XoriaAnimalBrain, p: Vector2) -> bool:
	for b in brains:
		if b != who and b.land == who.land \
				and b.position.distance_to(p) < ELBOW_ROOM + _berth(b) + _berth(who):
			return true
	return false


## True when nothing stands between it and a spot.
func _clear_way(b: XoriaAnimalBrain, to: Vector2) -> bool:
	var steps := ceili(b.position.distance_to(to) / XoriaWalkMap.CELL)
	for k in range(1, steps + 1):
		if not can_step(b, b.position.lerp(to, float(k) / steps)):
			return false
	return true


## Where it goes next: near its friend when it has strayed, or somewhere it can
## see from here.
func _next_spot(i: int) -> Vector2:
	var b := brains[i]
	var middle := b.position
	var friend := _friend_at(i)
	if friend != Vector2.INF and friend.distance_to(b.position) > 1.6:
		middle = b.position.lerp(friend, minf(2.5 / friend.distance_to(b.position), 0.85))
	var best := b.position
	var second := Vector2.INF
	for k in 14:
		var p := middle + Vector2.from_angle(b.rng.randf() * TAU) * b.rng.randf_range(0.5, WANDER)
		if not is_free(b, p) or _crowded(b, p) or (_swims(b) and _on_the_way(b, p)):
			continue
		if _clear_way(b, p):
			if _suits(b, p):
				return p
			second = p
		if best == b.position and can_step(b, p):
			best = p
	# One that has been scared away from its water strolls until it is back.
	return second if second != Vector2.INF and not _suits(b, b.position) else best


func _friend_at(i: int) -> Vector2:
	var friend: Variant = parts[i].get("friend")
	if friend == null:
		return Vector2.INF
	if friend is String:
		for v in villagers.brains if villagers else []:
			if v.land == brains[i].land:
				return v.position  # the lead villager is the first of a land
		return Vector2.INF
	for k in brains.size():
		if brains[k].land == brains[i].land and parts[k].place == friend:
			return brains[k].position
	return Vector2.INF


# --- Game events ------------------------------------------------------------------

## A field is about to be chosen (-1 for none), or the board changed: whoever is
## in the way moves off.
func step_off() -> void:
	for i in brains.size():
		var b := brains[i]
		if b.kind.get("home", 0) != Home.GROUND or is_free(b, b.position):
			continue
		var to := villagers.nearest_free(b.land, b.position) if villagers else b.position
		if to == b.position:
			continue
		_from[i] = _shown(i)
		_over[i] = 0.0
		b.position = to
		b.stay(Act.START, b.rng.randf_range(0.8, 1.6))
		if XoriaAnimalKinds.is_flock(b.kind_name):
			_scattered[i] = 1.0
		_call(b.kind_name, _shown(i))


## A mark has landed: the shy run, the curious come, the calm look up.
func on_mark(mv: int) -> void:
	_chases.clear()
	step_off()
	var l := R.land_of(mv)
	var at := _middle(mv)
	for i in brains.size():
		var b := brains[i]
		if b.land != l or b.kind.get("home", 0) == Home.PERCH or b.kind.get("home", 0) == Home.ROUND:
			continue
		var away := b.position - at
		if away.length() > NEAR:
			continue
		match b.kind.get("temper", Temper.CALM):
			Temper.SHY:
				_run(i, at)
			Temper.CURIOUS:
				if not _swims(b) and villagers:
					var spot := villagers.spot_round(mv, b.rng, b.position)
					if _clear_way(b, spot):
						b.go(spot, false, Act.WAG if Act.WAG in b.kind.idle else Act.LOOK, at)
						continue
				b.stay(b.kind.idle[0] if _swims(b) else Act.START, 2.0, at)
			_:
				b.stay(Act.FLOAT if _swims(b) else Act.START, b.rng.randf_range(1.5, 3.0), at)


## The drone rushes by: the shy run, flocks scatter and the rest look up. False if
## it takes no notice (up on its perch, asleep or busy with something else).
func startle(i: int, at: Vector2) -> bool:
	var b := brains[i]
	if not _at_ease(i):
		return false
	if b.kind.get("temper", Temper.CALM) == Temper.SHY:
		_run(i, at)
	else:
		b.stay(Act.FLOAT if _swims(b) else Act.LOOK, b.rng.randf_range(1.0, 2.0), at)
	return true


## Runs to the furthest spot it can get to in a straight line from a fright.
func _run(i: int, fright: Vector2) -> void:
	var b := brains[i]
	var best := Vector2.INF
	var far := b.position.distance_to(fright)
	for k in 20:
		var p := b.position + Vector2.from_angle(b.rng.randf() * TAU) * b.rng.randf_range(0.8, RUNS)
		if p.distance_to(fright) > far and is_free(b, p) and _clear_way(b, p) and not (_swims(b) and _on_the_way(b, p)):
			far = p.distance_to(fright)
			best = p
	if XoriaAnimalKinds.is_flock(b.kind_name):
		_scattered[i] = 1.0
	if best != Vector2.INF:
		b.go(best, true, -1 if _swims(b) else Act.START, fright)
	else:
		b.stay(Act.FLOAT if _swims(b) else Act.START, 1.5, fright)
	_call(b.kind_name, _shown(i))


func _middle(mv: int) -> Vector2:
	var c := world.fields.rest_pose(mv).origin if world else G.field_center(mv)
	return Vector2(c.x, c.z)


# --- Company --------------------------------------------------------------------

## Half its length, in metres.
func _half(i: int) -> float:
	if figures[i].is_flock:
		return 0.0
	return XoriaAnimalFigure.meshes()[brains[i].kind_name].get_aabb().size.z * 0.5


func _at_ease(i: int) -> bool:
	var b := brains[i]
	return _roams(b) and b.hurry == 0.0 and b.leap >= 1.0 and b.act != Act.SLEEP and _over[i] >= 1.0 \
		and figures[i].visible


func _roams(b: XoriaAnimalBrain) -> bool:
	var home: int = b.kind.get("home", Home.GROUND)
	return home == Home.GROUND or home == Home.WATER


## Looks round for company: another animal to greet or to chase, or a villager.
func _look_round(i: int) -> void:
	var b := brains[i]
	if not _at_ease(i):
		return
	var choices: Array[Callable] = []
	for k in brains.size():
		var o := brains[k]
		if k == i or o.land != b.land or o.position.distance_to(b.position) > COMPANY or not _at_ease(k):
			continue
		for way: Array in XoriaAnimalKinds.TOGETHER:
			if way[0] == XoriaAnimalKinds.With.CHASE:
				if way[1] == b.kind_name and way[2] == o.kind_name and not reduced_motion:
					choices.append(chase.bind(i, k))
			elif (way[1] == b.kind_name and way[2] == o.kind_name) \
					or (way[2] == b.kind_name and way[1] == o.kind_name):
				choices.append(greet.bind(i, k))
	if villagers and not _swims(b) and not figures[i].is_flock and b.kind.temper != Temper.SHY:
		var who := villagers.someone_free(b.land, b.position, COMPANY)
		if who >= 0:
			choices.append(come_up.bind(i, who))
	if not choices.is_empty():
		choices[b.rng.randi() % choices.size()].call()


## One goes up to another and they stand nose to nose for a while.
func greet(i: int, k: int) -> bool:
	var b := brains[i]
	var o := brains[k]
	var spot := o.position + (b.position - o.position).normalized() * (_half(i) + _half(k) + 0.06 + _berth(b))
	if not is_free(b, spot) or not _clear_way(b, spot):
		return false
	var there := b.position.distance_to(spot) / maxf(float(b.kind.pace), 0.05)
	if there > 9.0:
		return false
	b.go(spot, false, _friendly(b), o.position)
	o.stay(_friendly(o), there + 3.5, spot)
	_call(b.kind_name, _shown(i))
	return true


func _friendly(b: XoriaAnimalBrain) -> Act:
	for act: Act in [Act.WAG, Act.CLAP]:
		if act in b.kind.idle:
			return act
	return Act.FLOAT if _swims(b) else Act.LOOK


## One comes up to a villager, who strokes it.
func come_up(i: int, who: int) -> bool:
	var b := brains[i]
	var them: Vector2 = villagers.brains[who].position
	var spot: Vector2 = them + (b.position - them).normalized() * (_half(i) + PAT_REACH)
	if not is_free(b, spot) or not _clear_way(b, spot):
		return false
	var there := b.position.distance_to(spot) / maxf(float(b.kind.pace), 0.05)
	if there > 8.0:
		return false
	b.go(spot, false, _friendly(b), them)
	villagers.pat(who, spot, there)
	return true


## One runs after another, who always stays ahead.
func chase(i: int, k: int) -> bool:
	for c in _chases:
		if c.after in [i, k] or c.runs in [i, k]:
			return false
	if not _clear_way(brains[i], brains[k].position):
		return false
	_run(k, brains[i].position)
	brains[i].go(brains[k].position, true)
	_chases.append({"after": i, "runs": k, "left": brains[i].rng.randf_range(CHASE_SECONDS.x, CHASE_SECONDS.y)})
	return true


func _keep_chasing(delta: float) -> void:
	for n in range(_chases.size() - 1, -1, -1):
		var c := _chases[n]
		var b: XoriaAnimalBrain = brains[c.after]
		var o: XoriaAnimalBrain = brains[c.runs]
		c.left -= delta
		var gap := b.position.distance_to(o.position) - _half(c.after) - _half(c.runs)
		if c.left <= 0.0 or not is_free(b, b.position) or not is_free(o, o.position):
			# Out of breath, and still friends.
			b.stay(_friendly(b), 3.0, o.position)
			o.stay(_friendly(o), 3.0, b.position)
			_chases.remove_at(n)
		elif gap < 0.35:
			b.stay(Act.LOOK, 0.5, o.position)
			if not o.going:
				_run(c.runs, b.position)
		elif not b.going and b.timer <= 0.2 or b.going:
			# After it, but not through the water or over a field.
			if can_step(b, b.position.move_toward(o.position, XoriaWalkMap.CELL)):
				b.go(o.position, true)


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if delta <= 0.0:
		return  # photo mode has stopped the world
	_clock += delta
	var night := world != null and world.night
	_keep_chasing(delta)
	for i in brains.size():
		var b := brains[i]
		_next_company[i] -= delta
		if _next_company[i] <= 0.0:
			_next_company[i] = b.rng.randf_range(LOOKS_ROUND.x, LOOKS_ROUND.y)
			_look_round(i)
		_scattered[i] = move_toward(_scattered[i], 0.0, GATHERS * delta)
		if b.kind.get("home", 0) == Home.ROUND:
			continue
		var leapt := b.leap
		b.step(delta, night, _can.bind(b), _next_spot.bind(i))
		if leapt < 1.0 and b.leap >= 1.0:
			_call(b.kind_name, _shown(i))
		_next_call[i] -= delta
		if _next_call[i] <= 0.0:
			_next_call[i] = b.rng.randf_range(18.0, 60.0)
			if b.act != Act.SLEEP and not b.kind.has("night_only"):
				_call(b.kind_name, _shown(i))
	_show(delta)


func _can(p: Vector2, b: XoriaAnimalBrain) -> bool:
	return can_step(b, p)


func _call(kind: String, at: Vector3) -> void:
	called.emit(kind, to_global(at) if is_inside_tree() else at)


func _shown(i: int) -> Vector3:
	return figures[i].position


## The room an animal takes up where it is drawn now, in board space. One that
## jumps out of the water counts as high as it jumps, in or out of it.
func body(i: int) -> XoriaPassers.Body:
	var at := figures[i].position
	var box := figures[i].mesh.get_aabb()
	var half := maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
	var top := at.y + box.end.y + LIFTS
	if brains[i].kind.has("leaps"):
		top = maxf(top, _heights[i] + float(brains[i].kind.leaps) + box.end.y)
	return XoriaPassers.Body.new(at, half, top)


## The height an animal rests at: the ground, its perch, or the water.
func _ground(i: int) -> float:
	var b := brains[i]
	if b.kind.get("home", 0) == Home.PERCH or b.kind.get("home", 0) == Home.ROUND:
		return parts[i].at.y
	var walk := _walk()
	if walk == null:
		return 0.0
	return walk.water_height_at(b.position) if _swims(b) else walk.height_at(b.position)


func _surface(p: Vector2, rest: float, land: int) -> float:
	if world == null or land != 5:
		return rest
	var swell := lerpf(BAY_SWELL, SEA_SWELL, smoothstep(6.0, 12.0, p.x - G.land_center(land).x))
	return rest + XoriaSwell.height(p, world.fields.swell_time) * swell


func _show(delta: float) -> void:
	var night := world != null and world.night
	for i in figures.size():
		var b := brains[i]
		var fig := figures[i]
		if b.kind.has("night_only"):
			fig.visible = night
			if not night:
				continue
		var t := _clock + i * 3.7
		if fig.is_flock:
			fig.flock_at(t, _scattered[i])
		if b.kind.get("home", 0) == Home.ROUND:
			if fig.is_flock:
				fig.stand(parts[i].at, 0.0)
			else:
				_show_whale(i, delta)
			continue
		# Eased, so steps in the ground don't show as jumps.
		_heights[i] = lerpf(_heights[i], _ground(i), 1.0 - exp(-9.0 * delta)) if delta > 0.0 else _ground(i)
		var at := Vector3(b.position.x, _heights[i], b.position.y)
		if _swims(b):
			var top := _surface(b.position, at.y, b.land)
			at.y = top - float(b.kind.get("deep", 0.0))
			fig.in_water(world.board.global_position.y + top if world else top)
		elif fig.is_flock:
			at.y += float(b.kind.get("high", 0.5))
		var pose := b.pose(t)
		if _over[i] < 1.0:
			at = _hop_over(i, at, delta, pose, b)
		if b.leap < 1.0:
			# Out of the water and back in, nose first.
			var k := b.leap
			var high := float(b.kind.leaps)
			at.y += high * 4.0 * k * (1.0 - k) - 0.12 * (1.0 - absf(2.0 * k - 1.0))
			pose.pitch = 0.95 * cos(k * PI)
			pose.rise = 0.0
		fig.take(pose, delta, b.speed > 0.02 or b.leap < 1.0 or _over[i] < 1.0)
		var heading := b.heading
		if b.kind.gait == Gait.SCUTTLE:
			heading += PI * 0.5
		fig.stand(at, heading)


## On the way off a field: birds flutter over, the rest jump clear.
func _hop_over(i: int, to: Vector3, delta: float, pose: XoriaAnimalGait.Pose, b: XoriaAnimalBrain) -> Vector3:
	var bird: bool = b.kind.gait in [Gait.HOP, Gait.WADDLE, Gait.STALK]
	var far := _from[i].distance_to(to)
	_over[i] = minf(_over[i] + delta / clampf(far / 3.0, 0.45, 1.2), 1.0)
	var k := smoothstep(0.0, 1.0, _over[i])
	if bird:
		var flap := XoriaAnimalGait.staying(b.kind, Act.FLUTTER, _clock, b.calm)
		pose.legs = flap.legs
		pose.body = flap.body
		pose.pitch = flap.pitch * (1.0 - k)
	else:
		pose.legs = Vector4(0.8, 0.8, -0.8, -0.8) * sin(k * PI)
		pose.pitch = 0.35 * cos(k * PI) * sin(k * PI)
	var high := 0.2 + far * (0.3 if bird else 0.16) + absf(to.y - _from[i].y) * 0.5
	return _from[i].lerp(to, k) + Vector3.UP * high * 4.0 * k * (1.0 - k)


## A whale swims a slow loop out at sea. Most of it is a shape under the water;
## now and then its back rolls up, it blows, and it goes down again.
func _show_whale(i: int, delta: float) -> void:
	var b := brains[i]
	var part := parts[i]
	var loop: Vector2 = part.get("round", Vector2(2, 2))
	var a := _clock * float(b.kind.pace) / maxf(loop.x, loop.y)
	var at := Vector3(part.at.x + cos(a) * loop.x, 0.0, part.at.z + sin(a) * loop.y)
	var heading := atan2(sin(a) * loop.x, -cos(a) * loop.y)
	var k := fposmod(_clock, WHALE_ROUND) / WHALE_ROUND
	var up := smoothstep(0.55, 0.72, k) - smoothstep(0.82, 0.98, k)
	var blow := smoothstep(0.7, 0.73, k) - smoothstep(0.76, 0.84, k)
	if delta > 0.0 and k >= 0.7 and fposmod(_clock - delta, WHALE_ROUND) / WHALE_ROUND < 0.7:
		_call(b.kind_name, at)
	var top := _surface(Vector2(at.x, at.z), 0.06, 5)
	at.y = top - lerpf(float(b.kind.deep), 0.12, up)
	var pose := XoriaAnimalGait.Pose.new()
	pose.pitch = 0.2 * (smoothstep(0.5, 0.62, k) - smoothstep(0.62, 0.74, k)) - 0.24 * (smoothstep(0.8, 0.88, k) - smoothstep(0.9, 1.0, k))
	pose.body = Vector4(0, 0, 0.18 * sin(_clock * 0.7), 0)
	pose.flow = Vector4(0.12, _clock * 1.5, 0.0, blow)
	var fig := figures[i]
	fig.in_water(world.board.global_position.y + top if world else top)
	fig.take(pose, delta, true)
	fig.stand(at, heading)
