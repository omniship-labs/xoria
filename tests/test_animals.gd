extends GutTest
## Animals and sea life (issue #537): each land has its own, they keep to their
## land and to ground or water, they never hide a mark, a mark sends the shy off
## and brings the curious, and each kind moves in its own way.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const Home = XoriaAnimalKinds.Home
const Temper = XoriaAnimalKinds.Temper
const Act = XoriaAnimalGait.Act
const Gait = XoriaAnimalKinds.Gait
const MOST_TRIANGLES := 1500

var villagers: XoriaVillagers


func before_each() -> void:
	villagers = XoriaVillagers.new()
	add_child_autofree(villagers)
	villagers.set_process(false)
	if villagers.walk == null:
		villagers.walk = XoriaWalkMap.new()
		villagers.walk.load_baked()


func _animals(per_land: int = 99) -> XoriaAnimals:
	var a := XoriaAnimals.new()
	a.villagers = villagers
	add_child_autofree(a)
	a.set_process(false)
	a.populate(per_land)
	return a


func _run(a: XoriaAnimals, seconds: float) -> void:
	for k in int(seconds / 0.1):
		a.advance(0.1)


func _roams(b: XoriaAnimalBrain) -> bool:
	return b.kind.get("home", Home.GROUND) in [Home.GROUND, Home.WATER]


func _find(a: XoriaAnimals, l: int, kind: String) -> int:
	for i in a.brains.size():
		if a.brains[i].land == l and a.brains[i].kind_name == kind:
			return i
	return -1


func test_every_kind_is_built_as_one_cheap_mesh() -> void:
	var meshes := XoriaAnimalFigure.meshes()
	for kind: String in XoriaAnimalKinds.KINDS:
		assert_true(meshes.has(kind), kind)
		if not meshes.has(kind):
			continue
		var mesh: Mesh = meshes[kind]
		assert_eq(mesh.get_surface_count(), 1, "%s is one draw" % kind)
		assert_lte(mesh.get_faces().size() / 3, MOST_TRIANGLES, "%s triangles" % kind)


## Members of a flock built in the same place once merged into a single one.
func test_a_flock_is_more_than_one() -> void:
	for kind: String in XoriaAnimalKinds.KINDS:
		if not XoriaAnimalKinds.is_flock(kind) or kind == "hawk":
			continue
		var members := {}
		for uv: Vector2 in XoriaAnimalFigure.meshes()[kind].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			members[snappedf(uv.x, 0.001)] = true
		assert_gte(members.size(), 5, "%s in the flock" % kind)


## A shader that sets POSITION at all leaves it unset wherever it doesn't, and
## the animal is not drawn.
func test_the_shaders_always_set_the_position() -> void:
	for shader: Shader in [XoriaAnimalFigure.SHADER, XoriaAnimalFigure.FLOCK]:
		assert_string_contains(shader.code, "\n\tPOSITION = ")


func test_every_land_has_its_own_who_stay_in_it() -> void:
	var a := _animals()
	var cast := 0
	for l in 9:
		cast += XoriaAnimalKinds.LANDS[XoriaLandArt.LANDS[l]].size()
	assert_eq(a.brains.size(), cast, "there is room for every one of them")
	for k in 30:
		_run(a, 2.0)
		for b in a.brains:
			if _roams(b):
				assert_true(a.is_free(b, b.position), "%s in land %d" % [b.kind_name, b.land])


## Swimmers only in open water, with room all round; walkers only on dry ground;
## those of the shore beside the water.
func test_they_are_where_they_would_really_live() -> void:
	var a := _animals()
	var by_water := 0
	var shore := 0
	for k in 20:
		_run(a, 3.0)
		for b in a.brains:
			var wet := villagers.walk.water_at(b.position) != 0
			if b.kind.get("home", Home.GROUND) == Home.WATER:
				assert_true(wet, "%s in the water" % b.kind_name)
			elif b.kind.get("home", Home.GROUND) == Home.GROUND:
				assert_false(wet, "%s on dry land" % b.kind_name)
				if b.kind.has("shore"):
					shore += 1
					by_water += int(a._suits(b, b.position))
	assert_gt(by_water, shore * 4 / 5, "shore animals by the water")


func test_two_that_meet_stand_nose_to_nose() -> void:
	var a := _animals()
	var i := _find(a, 4, "sheep")
	var k := i + 3
	assert_eq(a.brains[k].kind_name, "sheep")
	for t in 200:
		_run(a, 0.5)
		if a._at_ease(i) and a._at_ease(k) and a.greet(i, k):
			break
	var close := INF
	for t in 100:
		a.advance(0.1)
		close = minf(close, a.brains[i].position.distance_to(a.brains[k].position))
		if not a.brains[i].going:
			break
	assert_lt(close, 1.0, "they get there")


func test_a_chase_ends_and_nobody_is_caught() -> void:
	var a := _animals()
	var i := _find(a, 4, "dog")
	var k := _find(a, 4, "sheep")
	var began := false
	for t in 400:
		_run(a, 0.5)
		if a._at_ease(i) and a._at_ease(k) and a.chase(i, k):
			began = true
			break
	assert_true(began)
	for t in 80:
		a.advance(0.1)
		assert_true(a.is_free(a.brains[i], a.brains[i].position))
		assert_true(a.is_free(a.brains[k], a.brains[k].position))
		assert_gt(a.brains[i].position.distance_to(a.brains[k].position), 0.15)
	for c in a._chases:
		assert_false(c.after == i and c.runs == k and c.left > XoriaAnimals.CHASE_SECONDS.y, "it ends")


func test_an_animal_comes_up_for_a_pat() -> void:
	villagers.populate(6)
	var a := _animals()
	var patted := false
	for t in 3000:
		villagers.advance(0.1)
		a.advance(0.1)
		for v in villagers.brains:
			patted = patted or v.act() == XoriaVillagerFigure.Act.PAT
		if patted:
			break
	assert_true(patted, "within five minutes somewhere")


func test_phones_get_fewer() -> void:
	assert_lte(_animals(XoriaAnimals.PER_LAND_PHONE).brains.size(), 36)


func test_they_get_about() -> void:
	var a := _animals()
	var before: Array = a.brains.map(func(b) -> Vector2: return b.position)
	_run(a, 40.0)
	var roaming := 0
	var moved := 0
	for i in a.brains.size():
		if _roams(a.brains[i]) and a.brains[i].kind_name != "tortoise":
			roaming += 1
			moved += int(a.brains[i].position.distance_to(before[i]) > 0.2)
	assert_gt(moved, roaming * 3 / 4)


func test_nobody_hides_a_mark_or_stands_on_one() -> void:
	var a := _animals()
	var marked := [R.move_of(0, 0), R.move_of(0, 4), R.move_of(4, 4), R.move_of(7, 1), R.move_of(8, 8)]
	for mv: int in marked:
		villagers.on_mark(mv)
		a.on_mark(mv)
	for k in 200:
		a.advance(0.1)
		for b in a.brains:
			if b.kind.get("home", Home.GROUND) != Home.GROUND:
				continue
			for mv: int in marked:
				var d := b.position - Vector2(G.field_center(mv).x, G.field_center(mv).z)
				var half := G.FIELD_SIZE * 0.5
				if absf(d.x) <= half and d.y >= -half and d.y <= half:
					fail_test("%s on a marked field" % b.kind_name)
					return
	pass_test("nobody did")


func test_they_step_off_a_field_being_chosen() -> void:
	var a := _animals()
	var i := _find(a, 4, "sheep")
	var mv := R.move_of(4, 4)
	a.brains[i].position = Vector2(G.field_center(mv).x, G.field_center(mv).z)
	villagers.set_chosen(mv)
	watch_signals(a)
	a.step_off()
	assert_true(a.is_free(a.brains[i], a.brains[i].position))
	assert_signal_emitted(a, "called")


func test_a_mark_sends_the_shy_off_and_brings_the_curious() -> void:
	var a := _animals()
	var fled := 0
	var came := 0
	for l in 9:
		for f in 9:
			var mv := R.move_of(l, f)
			var c := G.field_center(mv)
			var at := Vector2(c.x, c.z)
			a.on_mark(mv)
			for b in a.brains:
				if b.land != l or not b.going or not _roams(b) or b.position.distance_to(at) > XoriaAnimals.NEAR:
					continue
				if b.kind.temper == Temper.SHY and b.hurry > 0.0:
					fled += 1
					assert_gt(b.target.distance_to(at), b.position.distance_to(at) - 0.01, "%s runs away" % b.kind_name)
				elif b.kind.temper == Temper.CURIOUS and b.hurry == 0.0:
					came += 1
	assert_gt(fled, 5, "the shy run")
	assert_gt(came, 2, "the curious come")


## Seen from outside, nothing may jump: a pose changes little from one frame to
## the next, whatever the gait, and through the end of a step into the next.
func test_gaits_never_jump() -> void:
	for kind: String in XoriaAnimalKinds.KINDS:
		var facts: Dictionary = XoriaAnimalKinds.KINDS[kind]
		if facts.has("flock") or not facts.has("pace"):
			continue
		var last: XoriaAnimalGait.Pose = null
		for k in 201:
			var p := XoriaAnimalGait.going(facts, fposmod(k / 200.0, 1.0), 0.0, 0.0, false)
			if last:
				var turn: float = (p.legs - last.legs).abs()[(p.legs - last.legs).abs().max_axis_index()]
				assert_lt(turn, 0.2, "%s legs at %d" % [kind, k])
				assert_lt(absf(p.rise - last.rise), 0.02, "%s body at %d" % [kind, k])
			last = p


func test_each_gait_is_its_own() -> void:
	var kinds := XoriaAnimalKinds.KINDS
	var off := func(kind: String) -> float:
		var most := 0.0
		for k in 50:
			most = maxf(most, XoriaAnimalGait.going(kinds[kind], k / 50.0, 0.0, 0.0, false).rise)
		return most
	assert_gt(off.call("hare"), off.call("sheep") * 4.0, "hares leap, sheep walk")
	assert_gt(off.call("frog"), 0.1, "frogs leap")
	# A walk keeps at least two feet down, moving at different times.
	var walk := XoriaAnimalGait.going(kinds.deer, 0.1, 0.0, 0.0, false).legs
	assert_ne(walk.x, walk.w, "a walk is no trot")
	var trot := XoriaAnimalGait.going(kinds.deer, 0.1, 1.0, 0.0, false).legs
	assert_almost_eq(trot.x, trot.w, 0.001, "in a hurry the diagonal pairs go together")
	# Dolphins beat up and down, lizards side to side.
	assert_gt(XoriaAnimalGait.going(kinds.dolphin, 0.1, 0.0, 0.0, false).flow.x, 0.0)
	assert_eq(XoriaAnimalGait.going(kinds.dolphin, 0.1, 0.0, 0.0, false).flow.z, 0.0)
	assert_gt(XoriaAnimalGait.going(kinds.lizard, 0.1, 0.0, 0.0, false).flow.z, 0.0)


func test_reduced_motion_is_gentler() -> void:
	var a := _animals()
	a.reduced_motion = true
	for b in a.brains:
		assert_true(b.calm)
	var hare: Dictionary = XoriaAnimalKinds.KINDS.hare
	assert_lt(XoriaAnimalGait.going(hare, 0.3, 0.0, 0.0, true).rise, XoriaAnimalGait.going(hare, 0.3, 0.0, 0.0, false).rise)


func test_the_whale_comes_up_to_blow() -> void:
	var a := _animals()
	watch_signals(a)
	var i := _find(a, 5, "whale")
	var low := INF
	var high := -INF
	var blew := 0.0
	for k in int(XoriaAnimals.WHALE_ROUND * 10.0):
		a.advance(0.1)
		low = minf(low, a.figures[i].position.y)
		high = maxf(high, a.figures[i].position.y)
		blew = maxf(blew, a.figures[i].pose.flow.w)
	assert_gt(high - low, 0.4)
	assert_gt(blew, 0.6)
	var kinds := []
	for k in get_signal_emit_count(a, "called"):
		kinds.append(get_signal_parameters(a, "called", k)[0])
	assert_has(kinds, "whale", "and is heard")
	assert_gt(kinds.size(), 20, "the others call now and then too")


func test_the_game_wires_them_up() -> void:
	var main: Node = load("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_animals.cfg"
	add_child_autofree(main)
	await wait_physics_frames(3)
	var a: XoriaAnimals = main.animals
	assert_not_null(a)
	assert_eq(a.get_parent(), main.world.board)
	assert_gt(a.brains.size(), 30)
	assert_true(a in main.still_world.resting, "they rest behind the menus")
	assert_true(a.called.is_connected(main.voices.animal), "and are heard")
	# Those the lands came with make way for the ones that move.
	for l in 9:
		var land: Node = main.world.lands.get_node_or_null("Land%d" % l)
		for pattern in XoriaAnimals.STILL_ONES:
			for node in land.find_children(pattern, "Node3D", true, false) if land else []:
				assert_false((node as Node3D).is_visible_in_tree(), node.name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_animals.cfg"))
