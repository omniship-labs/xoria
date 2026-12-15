extends GutTest
## Marks that belong to their land (issue #203): a mark takes its field's pose,
## and the land hears when a mark lands.

const R = preload("res://core/rules.gd")
const WORLD := preload("res://game/world/world.tscn")


class Reactor:
	extends Node3D
	var heard: Array = []

	func mark_landed(field: int, mark: Node3D, pose: Transform3D) -> void:
		heard.append([field, mark, pose])


func test_a_mark_leans_with_its_field() -> void:
	var l := XoriaFieldLayout.new()
	var mv := R.move_of(4, 2)
	var lean := Basis(Vector3.RIGHT, deg_to_rad(25)) * Basis(Vector3.UP, deg_to_rad(40))
	l.set_field(mv, Transform3D(lean, Vector3(4, 0.8, -4)))
	var marks := XoriaMarks.new()
	marks.layout = l
	add_child_autofree(marks)
	var m := marks.place(mv, R.RING)
	assert_almost_eq(m.transform.basis.y.angle_to(lean.y), 0.0, 0.001, "stands on the tilted field")
	assert_almost_eq(m.transform.basis.x.angle_to(lean.x), 0.0, 0.001, "turned with it")
	assert_eq(m.position, Vector3(4, 0.8, -4))


func test_flat_fields_keep_flat_marks() -> void:
	var marks := XoriaMarks.new()
	marks.layout = XoriaFieldLayout.new()
	add_child_autofree(marks)
	var m := marks.place(R.move_of(0, 0), R.CROSS)
	assert_eq(m.transform.basis, Basis())


func test_the_land_hears_a_mark_land() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var land := 4
	var node := world.lands.get_node("Land%d" % land)
	var reactor := Reactor.new()
	reactor.add_to_group(XoriaWorld.MARK_REACTOR_GROUP)
	node.add_child(reactor)
	watch_signals(world)
	var mark := Node3D.new()
	add_child_autofree(mark)
	world.notify_mark_landed(R.move_of(land, 7), mark)
	assert_signal_emitted_with_parameters(world, "mark_landed", [land, 7, mark])
	assert_eq(reactor.heard.size(), 1)
	assert_eq(reactor.heard[0][0], 7)
	var pose: Transform3D = reactor.heard[0][2]
	assert_almost_eq(pose.origin, Vector3(0, 0, 4), Vector3.ONE * 0.001, "pose in the land's own space")


func test_the_push_wobbles_and_settles() -> void:
	assert_eq(XoriaWorld.push_strength(0.0), 0.0)
	assert_eq(XoriaWorld.push_strength(1.0), 0.0)
	var peak := 0.0
	for i in 100:
		peak = maxf(peak, XoriaWorld.push_strength(i / 100.0))
	assert_gt(peak, 0.5, "a clear push")
	assert_lt(absf(XoriaWorld.push_strength(0.9)), 0.05, "settled by the end")
