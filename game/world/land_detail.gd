class_name XoriaLandDetail
extends RefCounted
## Far lands go simple. On a phone, the lands the camera is not down at stop
## drawing their small props (ferns, rocks, mushrooms, tufts), so the title
## view, the whole-board view and the flights between turns pay for the land
## in play and little else. The land in play, or the one under a low drone,
## keeps all of its detail. Big things (trees, buildings, ground, marks) are
## never touched.

## Props whose longest side is under this many metres are the ones that go.
const SMALL := 1.6
## A camera farther than this from the ground (metres) is not down at a land.
const REACH := 45.0

## Each land's small props: land -> Array[GeometryInstance3D].
var _small := {}
## The land that has full detail now (-1 none, -2 not decided yet).
var active := -2
## Switched on for phones; off, nothing is ever hidden.
var enabled := true


## Collects the small props of a land. Call it once the land is built and batched.
func add_land(land: int, land_root: Node3D) -> void:
	var found: Array[GeometryInstance3D] = []
	var scale := land_root.global_transform.basis.get_scale().x
	for node: Node in land_root.find_children("*", "GeometryInstance3D", true, false):
		var inst := node as GeometryInstance3D
		if not _is_small(inst, scale):
			continue
		found.append(inst)
	_small[land] = found


## Leaves a prop alone from now on, for one that is put away for good.
func forget(prop: Node) -> void:
	for l: int in _small:
		(_small[l] as Array).erase(prop)


func count(land: int) -> int:
	return (_small.get(land, []) as Array).size()


static func _is_small(inst: GeometryInstance3D, scale: float) -> bool:
	if not inst.visible or inst.get_script() != null:
		return false
	if inst.is_in_group(XoriaWorld.MARK_REACTOR_GROUP):
		return false
	var mesh: Mesh = null
	if inst is MeshInstance3D:
		mesh = (inst as MeshInstance3D).mesh
	elif inst is MultiMeshInstance3D:
		var multi := (inst as MultiMeshInstance3D).multimesh
		mesh = multi.mesh if multi != null else null
	if mesh == null:
		return false
	var n: Node = inst
	while n != null:
		for prefix in XoriaPropBatch.KEEP_NAMES:
			if String(n.name).begins_with(prefix):
				return false
		n = n.get_parent()
	return mesh.get_aabb().get_longest_axis_size() * scale < SMALL


## Gives one land (-1 for none) its full detail and every other land the simple one.
func set_active(land: int) -> void:
	if land == active:
		return
	active = land
	for l: int in _small:
		var near := not enabled or l == land
		for inst: GeometryInstance3D in _small[l]:
			if is_instance_valid(inst):
				inst.visible = near


## The land with full detail for a camera at eye looking along forward (both in
## board space): the land in play in the play view, else the land the camera is
## down at, else none.
static func land_for(playing: int, in_play_view: bool, eye: Vector3, forward: Vector3) -> int:
	if in_play_view:
		return playing
	return XoriaLandWeather.land_near(eye, forward, REACH)
