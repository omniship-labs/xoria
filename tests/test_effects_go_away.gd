extends GutTest
## What a landing mark throws up (petals, butterflies, fireflies, dust) leaves
## with the effect, so a long evening of games does not fill the memory.

const WORLD := preload("res://game/world/world.tscn")


func after_each() -> void:
	Engine.time_scale = 1.0


func test_every_burst_frees_itself() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	await wait_process_frames(2)
	var bursts: Array[Node] = []
	for land in 9:
		for node in world.rehearse_reactions(land, Vector3.ZERO):
			if node is GPUParticles3D:
				bursts.append(node)
	assert_gt(bursts.size(), 3, "several lands throw something up")
	Engine.time_scale = 10.0
	await wait_until(func() -> bool:
		return not bursts.any(func(b: Variant) -> bool: return is_instance_valid(b)), 30)
	var left := bursts.filter(func(b: Variant) -> bool: return is_instance_valid(b))
	assert_eq(left.size(), 0, "left behind: %s" % [left.map(func(b: Node) -> String: return b.name)])


func test_the_dust_of_a_mark_frees_itself() -> void:
	var mark := Node3D.new()
	add_child_autofree(mark)
	XoriaMarks.throw_dust(mark)
	assert_eq(mark.get_child_count(), 1)
	Engine.time_scale = 10.0
	await wait_until(func() -> bool: return mark.get_child_count() == 0, 30)
	assert_eq(mark.get_child_count(), 0)
