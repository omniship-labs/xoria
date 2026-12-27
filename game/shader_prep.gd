class_name XoriaShaderPrep
extends RefCounted
## Has the graphics driver prepare the looks of a world a few at a time, so no
## one frame stands still for long.
##
## The engine starts preparing every look in its background threads on the
## first frame the world is part of, whether or not anything in it is seen, but
## a frame that draws a look waits until it is ready. So everything is hidden
## for that frame (hide_all), the threads get to finish, and then the world is
## shown again a few new looks a frame (step): some can only be prepared as
## they are drawn.

## The most looks one step shows, and what the first one does.
const MOST := 64
const FIRST := 4
## A step that took less than this shows twice as many next time, and one that
## took longer than the second shows half as many, in milliseconds.
const QUICK := 100
const SLOW := 300
## The threads get this long before the world is shown anyway, in milliseconds.
const LONGEST_WAIT := 20_000

## Stand-in clock for the tests.
var clock := Time.get_ticks_msec
## Whether the threads have finished what they were asked (tests stand in).
var threads_done := _threads_done
## What is hidden: the nodes whose look comes up for the first time, and the
## render layers of every node.
var _firsts: Array[VisualInstance3D] = []
var _layers := {}
var _count := FIRST
var _last := -1
var _since := -1
var _waiting := true
var _task := -1


## Hides everything the world draws. Nodes and their scripts don't notice:
## only the layers they are drawn on change.
func hide_all(world: Node) -> void:
	var seen := {}
	for node: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if node.layers == 0:
			continue
		_layers[node] = node.layers
		node.layers = 0
		var is_new := false
		for look in _looks(node):
			if not seen.has(look):
				seen[look] = true
				is_new = true
		if is_new:
			_firsts.append(node)
	_since = clock.call()


## Call once a frame. False when there is nothing more to wait for, and
## show_all() can follow.
func step() -> bool:
	var now: int = clock.call()
	if _waiting:
		_waiting = not threads_done.call() and now - _since < LONGEST_WAIT
		return true
	if _last >= 0:
		if now - _last < QUICK:
			_count = mini(_count * 2, MOST)
		elif now - _last > SLOW:
			_count = maxi(_count / 2, 1)
	_last = now
	for i in mini(_count, _firsts.size()):
		_show(_firsts.pop_back())
	return not _firsts.is_empty()


func show_all() -> void:
	for node: Variant in _layers.keys():
		_show(node)
	_firsts.clear()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _show(node: Variant) -> void:
	if is_instance_valid(node) and _layers.has(node):
		(node as VisualInstance3D).layers = _layers[node]
	_layers.erase(node)


## The engine's threads take their work in turn, so once they come to this
## empty job they have taken all that was asked before it.
func _threads_done() -> bool:
	if _task < 0:
		_task = WorkerThreadPool.add_task(func() -> void: pass, true, "XoriaShaderPrep")
	return WorkerThreadPool.is_task_completed(_task)


## What decides how a node is drawn: its kind and its materials.
static func _looks(node: GeometryInstance3D) -> Array:
	var materials: Array[Material] = []
	if node.material_override:
		materials.append(node.material_override)
	elif node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			materials.append(node.get_active_material(i))
	else:
		var mesh: Mesh = null
		if node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
		elif node is GPUParticles3D:
			mesh = node.draw_pass_1
		elif node is CPUParticles3D:
			mesh = node.mesh
		if mesh:
			for i in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(i))
	return materials.map(func(m: Material) -> Array:
		return [node.get_class(), m, node.cast_shadow])
