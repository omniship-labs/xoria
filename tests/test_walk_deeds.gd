extends GutTest
## What walking about in Explore earns (XoriaWalkDeeds), and that all of it can
## be done on the island as it is: a land's art may move, so this looks at the
## real one.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_walk_deeds.cfg"
const EARNED := "user://test_walk_deeds.json"
const STEP := 1.0 / 60.0
const Deeds = preload("res://game/explore/walk_deeds.gd")

var main: Node
var ground: XoriaWalkGround
var walker: XoriaWalker


func before_all() -> void:
	_clean()
	main = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	main.achievements_path = EARNED
	add_child(main)
	await wait_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false
	main.open_explore()
	main.rig.free.position = Vector3(0, 3, 4)
	main.rig.free.yaw = 0.0
	main.rig.free.pitch = -0.6
	main.walk.set_process(false)
	main.start_walking()
	walker = main.walk.walker
	walker.set_physics_process(false)
	walker.make_room = Callable()
	ground = main.walk.ground
	for land in 9:
		while not ground.is_ready(land):
			ground._make_some(land)
	await wait_physics_frames(2)


func after_all() -> void:
	main.free()
	_clean()


func before_each() -> void:
	main.achievements.earned.clear()
	main.achievements.walks.clear()
	await get_tree().physics_frame


func _clean() -> void:
	for p: String in [PATH, EARNED]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Puts them down and lets them settle, then looks at what they have done.
func _settle(at: Vector3, steps := 25) -> void:
	walker.place(at, 0.0)
	for i in steps:
		walker.step(STEP)
	main.walk.deeds.see(walker)


func _has(walk_set: String, which: int) -> bool:
	return int(main.achievements.walks.get(walk_set, 0)) & (1 << which) != 0


func test_setting_off_is_the_first() -> void:
	main.stop_walking()
	assert_false(main.achievements.is_earned("first_steps"))
	main.start_walking()
	walker.set_physics_process(false)
	assert_true(main.achievements.is_earned("first_steps"))
	assert_true("first_steps" in main.screens.toast.queue or main.screens.toast.showing == "first_steps")


func test_walking_in_a_land_counts_it() -> void:
	_settle(Vector3(0, 0.1, 0))
	assert_true(walker.is_on_floor())
	assert_true(_has("lands", 4))
	assert_eq(main.achievements.progress("wanderer"), 1)
	assert_eq(main.achievements.progress("round_rim"), 0)
	assert_false(main.achievements.walks.has("rim"), "nowhere near the edge")


func test_every_land_has_somewhere_to_walk() -> void:
	var walk: XoriaWalkMap = main.villagers.walk
	for land in 9:
		var c := XoriaWalkGround.G.land_center(land)
		for i in 60:
			var p := Vector2(c.x, c.z) + Vector2.from_angle(i * 2.4) * (0.5 + i * 0.08)
			if walk.stretch_at(p) != 0:
				_settle(Vector3(p.x, walk.height_at(p) + 0.05, p.y))
				if _has("lands", land):
					break
		assert_true(_has("lands", land), XoriaLandArt.LANDS[land])
	assert_true(main.achievements.is_earned("wanderer"))


func test_the_lands_with_water_to_swim_in_are_the_ones_listed() -> void:
	var spots := {}
	for x in range(-120, 121):
		for z in range(-120, 121):
			var p := Vector2(x, z) * 0.25
			var y := ground.water_at(p)
			var at := Vector3(p.x, y, p.y)
			if y > XoriaWalkGround.NO_WATER and ground.inside(at) == at:
				var land := XoriaWalkMap.land_at(p)
				if not spots.has(land):
					spots[land] = []
				spots[land].append(at)
	var lands := spots.keys()
	lands.sort()
	assert_eq(lands, XoriaAchievements.SWIM_LANDS)
	assert_eq(int(XoriaAchievements.info("swim_lands").goal), lands.size())
	for land: int in lands:
		var all: Array = spots[land]
		for i in 40:
			_settle(all[i * 7919 % all.size()] - Vector3.UP * 0.4)
			if _has("swum", land):
				break
		assert_true(_has("swum", land), XoriaLandArt.LANDS[land])
	assert_true(main.achievements.is_earned("swim_lands"))


func test_every_kind_of_tree_is_there_to_climb() -> void:
	var one := {}
	for i in ground.trees.size():
		one[Deeds.kind_of(ground.trees[i])] = i
	assert_eq(one.size(), XoriaAchievements.WALK_SETS.trees)
	assert_eq(int(XoriaAchievements.info("every_tree").goal), one.size())
	for kind: int in one:
		_up(one[kind])
		main.walk.deeds.see(walker)
		assert_true(_has("trees", kind), "kind %d" % kind)
	assert_true(main.achievements.is_earned("every_tree"))


## Up a tree from half way, holding on to its trunk.
func _up(tree: int) -> void:
	var line: PackedVector3Array = ground.trees[tree].line
	var trunk := ground.trunk_at(tree, lerpf(line[0].y, line[-1].y, 0.5))
	walker.place(Vector3(trunk.x, trunk.y, trunk.z + trunk.w + 0.1), 0.0)
	walker.wish = Vector2(0, -1)
	walker._onto_a_tree()
	walker._tree = tree
	assert_true(walker.climbing)
	main.walk.deeds.see(walker)
	for i in 400:
		walker.step(STEP)
		if walker.in_treetop():
			break
	assert_true(walker.in_treetop(), ground.trees[tree].called)


func test_the_old_pine_counts_from_its_top() -> void:
	var pine := -1
	for i in ground.trees.size():
		if String(ground.trees[i].called).begins_with(Deeds.OLD_PINE):
			pine = i
	assert_gte(pine, 0)
	var line: PackedVector3Array = ground.trees[pine].line
	var trunk := ground.trunk_at(pine, lerpf(line[0].y, line[-1].y, 0.5))
	walker.place(Vector3(trunk.x, trunk.y, trunk.z + trunk.w + 0.1), 0.0)
	walker.wish = Vector2(0, -1)
	assert_true(walker._onto_a_tree())
	walker.step(STEP)
	main.walk.deeds.see(walker)
	assert_false(main.achievements.is_earned("old_pine"), "not half way up")
	for i in 400:
		walker.step(STEP)
	main.walk.deeds.see(walker)
	assert_true(main.achievements.is_earned("old_pine"))


func test_the_highest_peak_can_be_stood_on() -> void:
	var top: float = Deeds.peak_of(main.world)
	assert_between(top, 5.0, 20.0)
	var peaks: MeshInstance3D = main.world.lands.find_child(Deeds.PEAKS, true, false)
	var to_board: Transform3D = main.world.board.global_transform.affine_inverse() * peaks.global_transform
	var best := Vector3.DOWN
	for s in peaks.mesh.get_surface_count():
		for p: Vector3 in peaks.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if (to_board * p).y > best.y:
				best = to_board * p
	for off: Vector2 in [Vector2.ZERO, Vector2(0.2, 0), Vector2(-0.2, 0), Vector2(0, 0.2), Vector2(0, -0.2)]:
		_settle(best + Vector3(off.x, 0.1, off.y))
		if main.achievements.is_earned("top_of_world"):
			break
	assert_true(main.achievements.is_earned("top_of_world"))


func test_there_is_a_way_along_every_stretch_of_the_edge() -> void:
	var missing := []
	for stretch: int in XoriaAchievements.WALK_SETS.rim:
		for i in 60:
			var a := (stretch + 0.1 + 0.2 * (i % 5)) / XoriaAchievements.WALK_SETS.rim * TAU
			var way := Vector3(cos(a), 0.0, sin(a))
			var p := way * (ground.rim_at(way) - 0.8 - 0.25 * (i / 5))
			p.y = _top_at(p)
			if p.y > -1.0:
				_settle(p + Vector3.UP * 0.05, 15)
			if _has("rim", stretch):
				break
		if not _has("rim", stretch):
			missing.append(stretch)
	assert_eq(missing, [])
	assert_true(main.achievements.is_earned("round_rim"))


## The highest solid thing at a spot, or -100.
func _top_at(p: Vector3) -> float:
	var xf: Transform3D = main.world.board.global_transform
	var ray := PhysicsRayQueryParameters3D.create(xf * Vector3(p.x, 14.0, p.z), xf * Vector3(p.x, -2.0, p.z))
	var hit := walker.get_world_3d().direct_space_state.intersect_ray(ray)
	return (xf.affine_inverse() * hit.position).y if not hit.is_empty() else -100.0
