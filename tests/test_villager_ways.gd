extends GutTest
## Villagers beyond their own fields: the walk map's links (bridges, jumps,
## ladders, rafts) join the whole island, ways over them stay on it, and people
## go out to the edges, work there, visit other lands and come home.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Act = XoriaVillagerFigure.Act
const Plan = XoriaVillagerMind.Plan
const Link = XoriaWalkMap.Link

var world: XoriaWorld


func before_all() -> void:
	world = preload("res://game/world/world.tscn").instantiate()
	add_child(world)


func after_all() -> void:
	world.free()


func _villagers(per_land: int = 6) -> XoriaVillagers:
	var v := XoriaVillagers.new()
	v.world = world
	world.board.add_child(v)
	v.set_process(false)
	autofree(v)
	v.populate(per_land)
	return v


func _who(v: XoriaVillagers, land: String, person: String) -> int:
	for i in v.minds.size():
		if XoriaLandArt.LANDS[v.brains[i].land] == land and v.minds[i].person == person:
			return i
	return -1


func _field(mv: int) -> Vector2:
	var o := world.fields.rest_pose(mv).origin
	return Vector2(o.x, o.z)


func _kinds(v: XoriaVillagers, way: XoriaWalkWays.Way) -> Array:
	var out := []
	for by in way.by:
		if by >= XoriaWalkWays.DECK_OF_RAFT:
			out.append("RAFT")
		elif by >= 0:
			out.append(Link.keys()[v.walk.link_kind(by)])
	return out


func test_every_land_and_its_outskirts_can_be_reached_from_every_other() -> void:
	var v := _villagers(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var middle := v.random_spot(4, rng)
	for l in 9:
		var inside := v.random_spot(l, rng, middle)
		assert_eq(XoriaWalkMap.land_at(inside), l, "among the fields of land %d" % l)
		assert_true(v.ways.way(middle, inside).found(), "a way to land %d" % l)
		if l == 4:
			assert_eq(v.outskirts_spot(l, rng, middle), Vector2.INF, "the middle land has no outskirts")
			continue
		var out := v.outskirts_spot(l, rng, middle)
		assert_ne(out, Vector2.INF, "the outskirts of land %d" % l)
		assert_false(XoriaWalkMap.on_the_board(out))
		assert_lt(out.length(), XoriaRoundIsland.RADIUS, "short of the rim")
		assert_true(v.ways.way(middle, out).found())


func test_every_field_of_every_land_but_the_rafts_can_be_reached() -> void:
	var v := _villagers(1)
	var from := v.brains[4].position as Vector2
	for mv in 81:
		if not v.is_raft(mv):
			assert_true(v.reaches(from, _field(mv)), "move %d" % mv)


func test_the_cliffs_are_crossed_by_their_bridges() -> void:
	var v := _villagers(1)
	var way := v.ways.way(_field(R.move_of(2, 0)), _field(R.move_of(2, 8)))
	assert_eq(_kinds(v, way), ["BRIDGE", "BRIDGE", "BRIDGE", "BRIDGE"])
	# A mark on a stack closes the bridges to it, and a new game opens them.
	v.on_mark(R.move_of(2, 1))
	v.on_mark(R.move_of(2, 3))
	assert_false(v.reaches(_field(R.move_of(2, 0)), _field(R.move_of(2, 8))), "cut off by marks")
	v.clear_marks()
	assert_true(v.reaches(_field(R.move_of(2, 0)), _field(R.move_of(2, 8))))


func test_the_jungle_is_crossed_by_jumps() -> void:
	var v := _villagers(1)
	var kinds := _kinds(v, v.ways.way(_field(R.move_of(7, 3)), _field(R.move_of(7, 8))))
	assert_true("JUMP" in kinds, str(kinds))
	for i in v.walk.link_count():
		if v.walk.link_kind(i) != Link.JUMP:
			continue
		var a := v.walk.link_end(i, 0)
		var b := v.walk.link_end(i, 1)
		assert_lte(Vector2(a.x - b.x, a.z - b.z).length(), XoriaWalkMap.JUMP_FAR + 0.01)
		assert_lte(absf(a.y - b.y), XoriaWalkMap.JUMP_HIGH + 0.05)
		assert_gt(v.walk.link_height(i, 0.5), minf(a.y, b.y) + 0.3, "up and over")


func test_the_garden_stream_and_the_pier_are_crossed_by_bridges() -> void:
	var v := _villagers(1)
	assert_true("BRIDGE" in _kinds(v, v.ways.way(Vector2(-16.0, 10.0), Vector2(-12.2, 10.0))))
	var planks := v._ground_round(Vector2(21.0, 0.0), 1.5)
	assert_gt(planks.size(), 5, "ground out on the pier")
	var pier := planks[0]
	assert_true("RAFT" in _kinds(v, v.ways.way(v.random_spot(5, v.brains[5].rng, v.brains[5].position), pier)))


func test_a_link_is_walked_end_to_end_without_a_jolt() -> void:
	var v := _villagers(1)
	var i := 2
	var b: XoriaVillagerBrain = v.brains[i]
	b.position = _field(R.move_of(2, 0))
	b.will_do([Act.POINT], 100.0)
	b.state = XoriaVillagerBrain.State.WANDER
	var to := _field(R.move_of(7, 8))
	b.target = v._set_off(b, to)
	v.advance(1.0)
	var seen := {}
	var was: Vector3 = v.figures[i].position
	for t in 3000:
		v.advance(0.05)
		seen[b.act()] = true
		var now: Vector3 = v.figures[i].position
		assert_lt(Vector2(now.x - was.x, now.z - was.z).length(), 0.2)
		assert_lt(absf(now.y - was.y), 0.3)
		was = now
		if b.state == XoriaVillagerBrain.State.PAUSE:
			break
	assert_lt(b.position.distance_to(to), 0.3, "there in the end")
	assert_true(seen.has(Act.CLIMB))
	assert_true(seen.has(Act.WALK))


func test_nobody_sets_foot_on_a_raft_or_stack_being_chosen() -> void:
	var v := _villagers(1)
	for mv: int in [R.move_of(2, 4), R.move_of(5, 4)]:
		for i in v.walk.link_count():
			for end in 2:
				var at := v.walk.link_end(i, end)
				if world.fields.contains(mv, Vector3(at.x, 0.0, at.z), 0.0):
					v.set_chosen(-1)
					assert_true(v.ways.may_land(Vector2(at.x, at.z)))
					v.set_chosen(mv)
					assert_false(v.ways.may_land(Vector2(at.x, at.z)))


## A whole game goes on while they roam: the rules about fields hold all over.
func test_roaming_never_puts_anyone_on_a_marked_field_or_before_a_mark() -> void:
	var v := _villagers()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var left := range(81)
	var marked := []
	var broken := 0
	for t in 1200:
		if t % 24 == 0:
			var mv: int = left[rng.randi() % left.size()]
			left.erase(mv)
			v.set_chosen(mv)
			v.on_mark(mv, R.CROSS)
			v.set_chosen(-1)
			marked.append(mv)
		v.advance(0.1)
		for i in v.brains.size():
			var b: XoriaVillagerBrain = v.brains[i]
			if b.is_crossing():
				continue
			if not v.may_stand(b.position, not v.is_aboard(i)):
				broken += 1
			for mv: int in marked:
				var d := b.position - _field(mv)
				var reach := world.fields.reach(mv)
				if absf(d.x) <= reach and d.y >= -reach and d.y <= reach + 1.9:
					broken += 1
	assert_eq(broken, 0)
	assert_true(v.figures.all(func(f: Node3D) -> bool: return f.visible), "everyone has somewhere to be")


func test_when_their_fields_are_full_they_go_out_to_the_edges() -> void:
	var v := _villagers()
	for f in 9:
		v.on_mark(R.move_of(0, f), R.CROSS)
	for i in v.brains.size():
		if v.brains[i].land == 0:
			assert_true(v.may_stand(v.brains[i].position))
			assert_true(v.figures[i].visible)


func test_they_visit_talk_to_other_lands_people_and_come_home() -> void:
	var v := _villagers()
	var talks := [0]
	v.met.connect(func(a: int, b: int, _s: float) -> void:
		if v.brains[a].land != v.brains[b].land:
			talks[0] += 1)
	var abroad := {}
	var back := {}
	var outside := {}
	var at_home := 0
	var looks := 0
	for t in 3600:
		v.advance(0.1)
		if t % 10 != 0:
			continue
		for i in v.brains.size():
			looks += 1
			if v.whereabouts(i) == v.brains[i].land:
				at_home += 1
				if abroad.has(i):
					back[i] = true
				if not XoriaWalkMap.on_the_board(v.brains[i].position):
					outside[v.brains[i].land] = true
			else:
				abroad[i] = true
	assert_gt(abroad.size(), 15, "many have been to another land")
	assert_gt(back.size(), 10, "and home again")
	assert_gt(talks[0], 10, "lands talk to each other")
	assert_eq(outside.size(), 8, "every outer land's people use its outskirts")
	assert_gt(float(at_home) / looks, 0.65, "home is where they mostly are")


func test_every_site_has_ground_to_work_on() -> void:
	var v := _villagers()
	for i in v.brains.size():
		var b: XoriaVillagerBrain = v.brains[i]
		for site: Array in XoriaVillagerLives.SITES[XoriaLandArt.LANDS[b.land]]:
			if site[2].is_empty() or v.minds[i].person in site[2]:
				var near := v._ground_round(site[0], site[1]).filter(
					func(p: Vector2) -> bool: return v.reaches(b.position, p))
				assert_gt(near.size(), 5, "%s at %s" % [v._key(i), site[0]])


func test_the_tinkers_work_on_the_old_engine() -> void:
	var v := _villagers()
	var wexa := _who(v, "rust_wastes", "wexa")
	var engine := Vector2(-21.2, -2.4)
	var b: XoriaVillagerBrain = v.brains[wexa]
	var worked := false
	for t in 6000:
		v.minds[wexa].wanderlust = 0.0
		v.advance(0.1)
		if b.state == XoriaVillagerBrain.State.PAUSE and b.act() == Act.WORK \
				and b.position.distance_to(engine) < 3.5 and b.facing == engine:
			worked = true
			break
	assert_true(worked)


func test_away_from_home_they_miss_it() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var mind := XoriaVillagerMind.new("village_green", "bryony")
	mind.wanderlust = 1.5
	assert_eq(mind.pulls(false, 0)[Plan.VISIT], 0.0, "nowhere to go without a map")
	mind.can_roam = true
	assert_gt(mind.pulls(false, 0)[Plan.VISIT], 1.0)
	mind.away = true
	assert_eq(mind.pulls(false, 0)[Plan.VISIT], 0.0)
	assert_eq(mind.pulls(false, 0)[Plan.WORK], 0.0, "their work is at home")
	mind.live(XoriaVillagerMind.HOMESICK_GROWS * 2.0)
	mind.company = 0.0
	assert_eq(mind.decide(false, 0, rng), Plan.HOME)
	mind.away = false
	mind.live(0.1)
	assert_eq(mind.homesick, 0.0)


func test_the_ways_are_quick_to_find() -> void:
	var v := _villagers(1)
	var from := v.outskirts_spot(0, v.brains[0].rng, v.brains[0].position)
	var to := v.outskirts_spot(8, v.brains[0].rng, v.brains[0].position)
	var began := Time.get_ticks_usec()
	for k in 10:
		assert_true(v.ways.way(from, to).found())
	assert_lt((Time.get_ticks_usec() - began) / 10.0, 40000.0, "corner to corner, in microseconds")


func test_nobody_steps_off_a_mark_into_a_pocket_it_cuts_off() -> void:
	var v := _villagers(1)
	# The end of the footbridge between two of the village green's fields.
	var bridge_end := Vector2(-1.625, -0.875)
	assert_false(v.ways.in_pocket(bridge_end), "open before the mark")
	v.on_mark(R.move_of(4, 0))
	assert_true(v.ways.in_pocket(bridge_end), "cut off by the mark")
	var off := v.nearest_free(4, bridge_end)
	assert_false(v.ways.in_pocket(off))
	assert_true(v.ways.way(off, _field(R.move_of(4, 8))).found(), "and on from there")


func test_ladders_hang_where_they_climb() -> void:
	var v := _villagers(1)
	var climbs := 0
	for i in v.walk.link_count():
		climbs += int(v.walk.link_kind(i) == Link.CLIMB)
	assert_eq(climbs, 3)
	assert_not_null(v.props.ladders)
	assert_eq(v.props.ladders.mesh.get_surface_count(), 1, "one draw")
