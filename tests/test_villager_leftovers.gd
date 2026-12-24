extends GutTest
## What the villagers do beyond the basics (issue #54; Game design, Villagers):
## the lamplighter lights the lamps one by one at dusk and the others gather by
## them, the baker's loaf, the orchard keeper's petals and the ferry-keeper's
## reed boat round new marks, friends and families who walk together, a
## restless land when the game is close, and rafts in the pirate cove they hop
## aboard and off.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Act = XoriaVillagerFigure.Act
const Plan = XoriaVillagerMind.Plan
const Chore = XoriaVillagerLives.Chore
const COVE := 5
const GREEN := 4
const HILLS := 6


## Villagers with lamps and a night of their own, without a whole world.
class LitVillagers extends XoriaVillagers:
	var night := false
	var lights := {}

	func _is_night() -> bool:
		return night

	func night_lights_of(l: int) -> XoriaLandNight:
		return lights.get(l)


class FakeWorld extends Node3D:
	var night := false


func _villagers(per_land: int = 6) -> XoriaVillagers:
	var v := XoriaVillagers.new()
	add_child_autofree(v)
	v.populate(per_land)
	return v


func _who(v: XoriaVillagers, l: int, person: String) -> int:
	for i in v.minds.size():
		if v.brains[i].land == l and v.minds[i].person == person:
			return i
	return -1


func run(v: XoriaVillagers, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		v.advance(0.1)
		t += 0.1


# --- Lamps -----------------------------------------------------------------------

func _night_lights(land: String, night: bool) -> XoriaLandNight:
	var world := FakeWorld.new()
	world.night = night
	add_child_autofree(world)
	var lights := XoriaLandNight.make(land)
	world.add_child(lights)
	return lights


func test_lamps_a_hand_can_reach_light_one_by_one_by_themselves() -> void:
	var lights := _night_lights("village_green", false)
	assert_gt(lights.lamp_count(), 1, "the iron lamps and the mill's lantern")
	for k in lights.lamp_count():
		assert_lte(lights.lamp_at(k).y, XoriaLandNight.LAMP_REACH)
	lights._age = 5.0
	(lights.get_parent() as FakeWorld).night = true
	lights._process(XoriaLandNight.LAMPS_APART * 1.2)
	assert_true(lights.is_lamp_lit(0), "the first is lit")
	assert_false(lights.is_lamp_lit(1), "the next comes a moment later")
	for t in 20:
		lights._process(0.5)
	for k in lights.lamp_count():
		assert_true(lights.is_lamp_lit(k))


func test_lamps_someone_is_on_the_way_to_wait_for_them() -> void:
	var lights := _night_lights("village_green", false)
	lights._age = 5.0
	(lights.get_parent() as FakeWorld).night = true
	lights._process(0.1)
	lights.tend([0])
	for t in 20:
		lights._process(0.5)
	assert_false(lights.is_lamp_lit(0), "waits for the lamplighter")
	assert_true(lights.is_lamp_lit(1), "the others light themselves")
	lights.light_lamp(0)
	lights._process(XoriaLandNight.LAMP_RISES + 0.1)
	assert_true(lights.is_lamp_lit(0))
	assert_almost_eq(lights._lamp_up[0], 1.0, 0.01, "and comes up")
	for t in 100:
		lights._process(0.5)
	(lights.get_parent() as FakeWorld).night = false
	lights._process(0.1)
	assert_false(lights.is_lamp_lit(0), "out at dawn")


func test_a_tended_lamp_lights_itself_in_the_end() -> void:
	var lights := _night_lights("village_green", false)
	lights._age = 5.0
	(lights.get_parent() as FakeWorld).night = true
	lights._process(0.1)
	lights.tend([0])
	for t in int(XoriaLandNight.TENDED_FOR / 0.5) + 4:
		lights._process(0.5)
	assert_true(lights.is_lamp_lit(0), "nobody came, so it lit itself")


func test_a_land_made_at_night_has_its_lamps_lit() -> void:
	var lights := _night_lights("blossom_hills", true)
	for k in lights.lamp_count():
		assert_true(lights.is_lamp_lit(k))


func test_the_lamplighter_lights_the_lamps_at_dusk() -> void:
	var v := LitVillagers.new()
	add_child_autofree(v)
	var lights := _night_lights("village_green", false)
	v.lights[GREEN] = lights
	v.populate(6)
	var wick := _who(v, GREEN, "wick")
	assert_true(v.minds[wick].does(Chore.LAMPS))
	var reachable := v.lamp_spots(GREEN, v.brains[wick].position)
	assert_gt(reachable.size(), 0, "some lamps are on Wick's ground")
	lights._age = 5.0
	(lights.get_parent() as FakeWorld).night = true
	v.night = true
	v.advance(0.1)
	lights._process(0.1)
	assert_eq(v._lamps_left[wick].size(), reachable.size(), "off to light them")
	var first: int = -1
	for t in 600:
		v.advance(0.1)
		lights._process(0.1)
		if first < 0:
			for k: int in reachable:
				if lights.is_lamp_lit(k):
					first = k
		if v._lamps_left[wick].is_empty():
			break
	assert_true(v._lamps_left[wick].is_empty(), "Wick has lit them all")
	for k: int in reachable:
		assert_true(lights.is_lamp_lit(k), "lamp %d" % k)
	assert_ne(first, -1)


func test_at_night_they_gather_by_the_lit_lamps() -> void:
	var v := LitVillagers.new()
	add_child_autofree(v)
	var lights := _night_lights("village_green", true)
	v.lights[GREEN] = lights
	v.populate(6)
	v.night = true
	var c := G.land_center(GREEN)
	var lamps: Array[Vector2] = []
	for k in lights.lamp_count():
		var at := lights.lamp_at(k)
		lamps.append(Vector2(c.x + at.x, c.z + at.z))
	var by := 0
	for i in v.brains.size():
		if v.brains[i].land != GREEN:
			continue
		for t in 20:
			var spot := v._by_a_lamp(v.brains[i])
			if spot == Vector2.INF:
				continue
			for p in lamps:
				if spot.distance_to(p) < 1.5:
					by += 1
					break
	assert_gt(by, 20, "spots by the lamps")


# --- What they leave round the marks ------------------------------------------------

func test_the_baker_leaves_a_loaf_at_the_foot_of_a_new_mark() -> void:
	var v := _villagers()
	var bryony := _who(v, GREEN, "bryony")
	assert_true(v.minds[bryony].does(Chore.LOAF))
	var mv := R.move_of(GREEN, 4)
	v.on_mark(mv, R.CROSS)
	assert_eq(v.brains[bryony].state, XoriaVillagerBrain.State.GATHER, "off with a loaf")
	run(v, 15.0)
	assert_eq(v.props.loaves.size(), 1)
	var loaf := v.props.loaves[0]
	var at := Vector2(loaf.position.x, loaf.position.z)
	var m := Vector2(G.field_center(mv).x, G.field_center(mv).z)
	assert_lt(at.distance_to(m), G.FIELD_SIZE * 0.5 + 2.0, "at the foot of the mark")
	v.sync(XoriaBoard.new_game())
	await wait_process_frames(1)
	assert_eq(v.props.loaves.size(), 0, "cleared for a new game")


func test_an_orchard_keeper_shakes_petals_over_a_new_mark() -> void:
	var v := _villagers()
	var ysolde := _who(v, HILLS, "ysolde")
	assert_true(v.minds[ysolde].does(Chore.PETALS))
	v.on_mark(R.move_of(HILLS, 2), R.RING)
	run(v, 15.0)
	assert_eq(v.props.falls.size(), 1)
	run(v, 10.0)
	assert_true(v.props.falls[0].get("down", false), "the petals have settled")


func test_petals_flutter_down_and_lie_on_the_ground() -> void:
	var petal := [Vector2(0.3, -0.2), 1.8, 0.7]
	var high := XoriaVillagerProps.petal_at(petal, 0.5, 0.0)
	var mid := XoriaVillagerProps.petal_at(petal, 0.5, 2.0)
	var low := XoriaVillagerProps.petal_at(petal, 0.5, 30.0)
	assert_gt(high.origin.y, mid.origin.y, "falling")
	assert_almost_eq(low.origin.y, 0.512, 0.001, "lying on the ground")
	assert_eq(low, XoriaVillagerProps.petal_at(petal, 0.5, 60.0), "and stays there")
	assert_almost_eq(absf(low.basis.y.dot(Vector3.UP)), 0.0, 0.01, "flat")
	assert_lt(Vector2(low.origin.x, low.origin.z).distance_to(petal[0]), 0.2, "near where it fell")


func test_a_reed_boat_drifts_by_and_sinks_out_of_sight() -> void:
	var from := Vector3(0, 0.1, 0)
	var to := Vector3(3, 0.1, 0)
	var takes := XoriaVillagerProps.drift_seconds(from, to)
	assert_almost_eq(takes, 3.0 / XoriaVillagerProps.DRIFT, 0.01)
	var half: Array = XoriaVillagerProps.boat_at(from, to, takes * 0.5, true)
	assert_almost_eq((half[0] as Transform3D).origin.x, 1.5, 0.01)
	assert_eq(half[1], 0.0)
	var gone: Array = XoriaVillagerProps.boat_at(from, to, takes + XoriaVillagerProps.SINKS)
	assert_eq(gone[1], 1.0)
	var props := XoriaVillagerProps.new()
	add_child_autofree(props)
	props.launch_boat(from, to)
	props.advance(takes + XoriaVillagerProps.SINKS + 0.1)
	assert_eq(props.boats.size(), 0, "gone once it has sunk")


func test_an_undo_takes_back_what_was_left_for_the_mark() -> void:
	var props := XoriaVillagerProps.new()
	add_child_autofree(props)
	props.leave_loaf(R.move_of(GREEN, 1), Vector3.ZERO, 0.0)
	props.leave_loaf(R.move_of(GREEN, 2), Vector3.ONE, 0.0)
	props.drop_petals(R.move_of(HILLS, 3), Vector3.ZERO, 0.0)
	var marked := PackedByteArray()
	marked.resize(81)
	marked[R.move_of(GREEN, 2)] = 1
	props.keep(marked)
	assert_eq(props.loaves.size(), 1)
	assert_eq(props.falls.size(), 0)


func test_one_loaf_per_field_at_most() -> void:
	var props := XoriaVillagerProps.new()
	add_child_autofree(props)
	for k in 14:
		props.leave_loaf(R.move_of(GREEN, k % 9), Vector3.ZERO, 0.0)
	assert_eq(props.loaves.size(), XoriaVillagerProps.LOAVES_PER_LAND)


# --- Walking together ---------------------------------------------------------------

func test_friends_and_families_walk_together() -> void:
	var v := _villagers()
	var bryony := _who(v, GREEN, "bryony")
	var wick := _who(v, GREEN, "wick")
	assert_eq(v.companion_of(bryony), wick, "each other's friend")
	assert_eq(v.companion_of(_who(v, GREEN, "child")), _who(v, GREEN, "corran"), "a child and their grown-up")
	assert_eq(v.companion_of(_who(v, GREEN, "corran")), -1, "Pell is Corran's friend, not the other way")
	var a: XoriaVillagerBrain = v.brains[bryony]
	var b: XoriaVillagerBrain = v.brains[wick]
	b.position = a.position + Vector2(0.9, 0.0)
	b.busy([Act.STAND], 5.0)
	a.busy([Act.STAND], 5.0)
	v.minds[bryony].plan = Plan.STROLL
	var spot := v._roomy_spot(a)
	v._take_along(bryony, spot)
	assert_eq(b.state, XoriaVillagerBrain.State.WANDER, "Wick comes along")
	assert_eq(b.alongside, a)
	assert_lt(b.target.distance_to(spot), 1.5, "to a spot beside hers")


func test_two_walking_together_keep_to_the_slower_pace() -> void:
	var a := XoriaVillagerBrain.new()
	var b := XoriaVillagerBrain.new()
	a.pace = 1.45
	b.pace = 0.7
	a.target = Vector2(5, 0)
	b.walk_with(a, Vector2(5, 1))
	a.state = XoriaVillagerBrain.State.WANDER
	a.alongside = b
	assert_almost_eq(a.speed(), b.speed(), 0.001)
	assert_almost_eq(a.speed(), XoriaVillagerBrain.WALK * 0.7, 0.001)


# --- A close game -------------------------------------------------------------------

func test_how_close_the_game_is() -> void:
	var won := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	assert_eq(XoriaVillagers.closeness(won), 0.0)
	won[0] = R.CROSS
	won[1] = R.CROSS
	assert_eq(XoriaVillagers.closeness(won), 0.5, "crosses are a land away")
	won[3] = R.RING
	won[4] = R.RING
	assert_eq(XoriaVillagers.closeness(won), 1.0, "both are")
	won[2] = R.RING
	won[5] = R.CROSS
	won[6] = R.CROSS
	assert_eq(XoriaVillagers.closeness(won), 0.0, "every line blocked")
	won[6] = R.TIED
	assert_eq(XoriaVillagers.closeness(won), 0.0, "a tied land blocks a line too")


func test_a_close_game_makes_the_land_restless() -> void:
	var v := _villagers()
	v.on_land_won(0, R.CROSS)
	v.on_land_won(1, R.CROSS)
	v.on_land_won(3, R.RING)
	v.on_land_won(4, R.RING)
	assert_eq(v.restless, 1.0)
	var mind: XoriaVillagerMind = v.minds[_who(v, GREEN, "pell")]
	assert_eq(mind.restless, 1.0)
	var calm := XoriaVillagerMind.new("village_green", "pell")
	assert_gt(mind.pulls(false, 2)[Plan.STROLL], calm.pulls(false, 2)[Plan.STROLL], "paces about")
	mind.rest = 1.0
	calm.rest = 1.0
	assert_lt(mind.pulls(false, 2)[Plan.REST], calm.pulls(false, 2)[Plan.REST], "can't rest")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var fretted := false
	mind.plan = Plan.STROLL
	for t in 20:
		fretted = fretted or Act.WORRY in mind.poses(rng) or Act.POINT in mind.poses(rng)
	assert_true(fretted, "frets")
	v.on_game_over(XoriaBoard.new_game())
	assert_eq(mind.restless, 0.0, "calm once it is over")


# --- Rafts --------------------------------------------------------------------------

func test_they_hop_aboard_a_free_raft_and_off_when_it_is_chosen() -> void:
	var v := _villagers()
	var rue := _who(v, COVE, "rue")
	var landing := v.raft_landing(rue)
	assert_false(landing.is_empty(), "a raft to go aboard")
	var raft: int = landing[0]
	assert_true(v.is_raft(raft))
	v.brains[rue].position = landing[1]
	v._hop_aboard(rue, {"move": raft, "spot": landing[1], "aboard": landing[2],
		"acts": [Act.SIT], "seconds": 6.0})
	assert_true(v.is_aboard(rue))
	assert_eq(v.brains[rue].position, landing[2] as Vector2)
	v.set_chosen(raft)
	assert_false(v.is_aboard(rue), "off before it is played")
	assert_eq(v.brains[rue].position, landing[1] as Vector2, "back on the shore")


func test_nobody_goes_aboard_a_marked_raft() -> void:
	var v := _villagers()
	for f in 9:
		v.on_mark(R.move_of(COVE, f), R.CROSS)
	for i in v.brains.size():
		if v.brains[i].land == COVE:
			assert_true(v.raft_landing(i).is_empty())


func test_rafts_only_in_the_cove() -> void:
	var v := _villagers()
	for mv in 81:
		assert_eq(v.is_raft(mv), XoriaLandArt.LANDS[R.land_of(mv)] == "pirate_cove")
	assert_true(v.raft_landing(_who(v, GREEN, "pell")).is_empty())


func test_cove_folk_spend_time_aboard() -> void:
	var v := _villagers()
	var aboard := false
	for t in 1200:
		v.advance(0.1)
		for i in v.brains.size():
			aboard = aboard or v.is_aboard(i)
	assert_true(aboard)


# --- Finding the way --------------------------------------------------------------

func test_the_baker_finds_her_way_round_the_canals() -> void:
	var main: Node = load("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_villager_leftovers.cfg"
	add_child_autofree(main)
	await wait_process_frames(2)
	var v: XoriaVillagers = main.villagers
	v.set_process(false)
	assert_not_null(v.walk, "the painted lands have a walk map")
	var bryony := _who(v, GREEN, "bryony")
	var left := 0
	for field: int in [4, 0, 2, 6, 8, 1]:
		v.clear_marks()
		v.on_mark(R.move_of(GREEN, field), R.CROSS)
		var way: PackedVector2Array = PackedVector2Array([v.brains[bryony].target]) + v.brains[bryony].route
		assert_eq(way[way.size() - 1], v._chores[bryony].spot as Vector2, "the way ends at her spot")
		for t in 150:
			v.advance(0.1)
			if v._chores[bryony].is_empty():
				break
		left += v.props.loaves.size()
	assert_eq(left, 6, "a loaf by every mark")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_villager_leftovers.cfg"))
