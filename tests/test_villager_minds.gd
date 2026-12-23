extends GutTest
## Villagers' minds (issue #54): everyone has a life of their own, does
## something about what they need, takes sides, and remembers games.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Act = XoriaVillagerFigure.Act
const Quirk = XoriaVillagerLives.Quirk
const Plan = XoriaVillagerMind.Plan
const SAVED := "user://test_villager_minds.json"


func after_each() -> void:
	if FileAccess.file_exists(SAVED):
		DirAccess.remove_absolute(SAVED)


func _villagers(per_land: int = 6, path: String = "") -> XoriaVillagers:
	var v := XoriaVillagers.new()
	v.memory_path = path
	add_child_autofree(v)
	v.populate(per_land)
	return v


func _who(v: XoriaVillagers, l: int, person: String) -> int:
	for i in v.minds.size():
		if v.brains[i].land == l and v.minds[i].person == person:
			return i
	return -1


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	return rng


func test_everyone_modelled_has_a_life_and_a_friend_in_their_land() -> void:
	for l in 9:
		var land: String = XoriaLandArt.LANDS[l]
		var lives: Dictionary = XoriaVillagerLives.LIVES[land]
		var names: Array = XoriaVillagerFigure.people(land).map(func(p) -> String: return p.name)
		assert_eq(lives.size(), names.size(), land)
		var pairs := {}
		for person: String in names:
			assert_true(lives.has(person), "%s in %s" % [person, land])
			var life: Array = lives[person]
			assert_ne(life[0], life[1], "%s has two quirks" % person)
			pairs[[life[0], life[1]]] = true
			assert_true(life[2] in names and life[2] != person, "%s's friend" % person)
		assert_eq(pairs.size(), names.size(), "no two alike in %s" % land)


func test_the_strongest_need_wins() -> void:
	var mind := XoriaVillagerMind.new("village_green", "bryony")
	mind.work = 1.5
	assert_eq(mind.decide(false, 0, _rng()), Plan.WORK)
	assert_eq(mind.work, 0.0, "and it is met")
	mind.rest = 1.5
	assert_eq(mind.decide(true, 0, _rng()), Plan.REST)
	mind.company = 1.5
	assert_eq(mind.decide(false, 0, _rng()), Plan.CHAT)


func test_the_shy_wait_for_the_crowd_to_go() -> void:
	var mind := XoriaVillagerMind.new("village_green", "wick")
	assert_true(mind.has(Quirk.SHY))
	mind.saw_mark(40, R.CROSS)
	assert_eq(mind.pulls(false, 1)[Plan.LOOK], 0.0, "not yet")
	mind.live(XoriaVillagerMind.SHY_WAITS + 1.0)
	assert_gt(mind.pulls(false, 1)[Plan.LOOK], 0.5, "now")
	var v := _villagers()
	v.on_mark(R.move_of(4, 4), R.CROSS)
	assert_ne(v.brains[_who(v, 4, "wick")].state, XoriaVillagerBrain.State.GATHER)


func test_they_take_sides() -> void:
	var v := _villagers()
	v.on_land_won(1, R.RING)
	var kit := _who(v, 1, "kit") # a fan of the crosses
	assert_lt(v.minds[kit].mood, 0.0)
	assert_eq(v.brains[kit].act(), Act.SULK)
	var brannock := _who(v, 1, "brannock")
	assert_gt(v.minds[brannock].mood, 0.0)
	assert_eq(v.minds[_who(v, 0, "ferrel")].mood, 0.0, "only in their own land")


func test_the_old_fisher_grumbles_whoever_wins() -> void:
	for owner: int in [R.CROSS, R.RING]:
		var v := _villagers(4)
		var nell := _who(v, 5, "nell")
		v.on_land_won(5, owner)
		assert_eq(v.brains[nell].act(), Act.SULK)
		for t in 20:
			v.advance(0.1)
		var c := G.land_center(5)
		var ahead := Vector2(-sin(v.brains[nell].heading), -cos(v.brains[nell].heading))
		assert_lt(ahead.dot(Vector2(c.x, c.z) - v.brains[nell].position), 0.0, "back turned")


func test_a_worrier_runs_to_the_field_being_chosen() -> void:
	var v := _villagers()
	var tilde := _who(v, 1, "tilde")
	v.set_chosen(R.move_of(1, 4))
	assert_eq(v.brains[tilde].state, XoriaVillagerBrain.State.GATHER)
	var worried := false
	for t in 150:
		v.advance(0.1)
		worried = worried or v.brains[tilde].act() == Act.WORRY
	assert_true(worried)


func test_moods_settle() -> void:
	var mind := XoriaVillagerMind.new("pine_wood", "ferrel")
	mind.saw_land_won(mind.likes)
	assert_gt(mind.mood, 0.4)
	mind.live(600.0)
	assert_almost_eq(mind.mood, 0.0, 0.01)
	mind.remember(mind.likes)
	mind.live(600.0)
	assert_gt(mind.mood, 0.2, "a good game stays with them")


func test_let_down_three_times_they_change_sides_but_a_fan_never_does() -> void:
	var ferrel := XoriaVillagerMind.new("pine_wood", "ferrel")
	var kit := XoriaVillagerMind.new("snowy_ridge", "kit")
	assert_eq(ferrel.likes, R.CROSS)
	for i in 3:
		ferrel.remember(R.RING)
		kit.remember(R.RING)
	assert_eq(ferrel.likes, R.RING)
	assert_eq(kit.likes, R.CROSS)
	for i in 9:
		kit.remember(R.RING)
	assert_eq(kit.recent.size(), XoriaVillagerMind.REMEMBERS)


func test_they_remember_after_the_game_is_closed() -> void:
	var v := _villagers(6, SAVED)
	var board := XoriaBoard.new_game()
	board.land_owner[2] = R.CROSS
	v.on_game_over(board)
	var again := _villagers(4, SAVED)
	assert_eq(again.minds[_who(again, 2, "saska")].recent, [1] as Array[int])
	assert_eq(again.minds[_who(again, 3, "wexa")].recent, [0] as Array[int])
	again.on_game_over(board)
	var all := _villagers(6, SAVED)
	assert_eq(all.minds[_who(all, 2, "helper")].recent.size(), 1, "those not shown keep theirs")


func test_a_broken_memory_file_is_forgotten() -> void:
	for text: String in ["{nope", "[1, 2]", "{\"pine_wood/ferrel\": {\"likes\": 9, \"mood\": \"x\", \"recent\": [\"a\", 7]}}"]:
		var f := FileAccess.open(SAVED, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var v := _villagers(4, SAVED)
		var ferrel := v.minds[_who(v, 0, "ferrel")]
		assert_eq(ferrel.likes, R.CROSS)
		assert_eq(ferrel.mood, 0.0)


func test_a_day_has_variety_in_it() -> void:
	var v := _villagers()
	v.on_mark(R.move_of(0, 4), R.CROSS)
	var seen := {}
	var talked := false
	for t in 1500:
		v.advance(0.1)
		for i in v.brains.size():
			seen[v.brains[i].act()] = true
			talked = talked or (v.minds[i].plan == Plan.CHAT and v.brains[i].doing.size() == 4
				and v.brains[i].facing != Vector2.INF)
	for act: Act in [Act.STAND, Act.WALK, Act.WORK, Act.SIT, Act.NAP, Act.DANCE, Act.WAVE, Act.POINT]:
		assert_true(seen.has(act), Act.keys()[act])
	assert_true(talked, "friends meet")


func test_they_keep_off_the_great_mark_when_they_choose_a_spot() -> void:
	var v := _villagers()
	v.on_land_won(4, R.CROSS)
	var c := G.land_center(4)
	assert_true(v._under_great_mark(4, Vector2(c.x, c.z)))
	v._won[4] = R.RING
	assert_false(v._under_great_mark(4, Vector2(c.x, c.z)), "the ring's middle is open")
	assert_true(v._under_great_mark(4, Vector2(c.x + 3.5, c.z)))
	v.clear_marks()
	assert_false(v._under_great_mark(4, Vector2(c.x + 3.5, c.z)))
