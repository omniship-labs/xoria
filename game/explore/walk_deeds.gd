class_name XoriaWalkDeeds
extends RefCounted
## Notices what somebody walking about in Explore has done that earns an
## achievement: the lands they have walked and swum in, the trees they have
## climbed, the highest peak, and how much of the island's edge they have been
## along. XoriaAchievements keeps the count.

## The kinds of tree, in the order they are counted, by what the art calls them.
## The snowy ridge has the pine wood's own names for its trees.
const PINE := 0
const SNOWY_PINE := 1
const TREES := {"almond": 2, "sakura": 3, "festival": 3, "maple": 4, "kapok": 5, "jungle": 6}
const SNOWY_LAND := 1
const OLD_PINE := "old_pine"
## The mountains' mesh. Standing this near the very top of it, in metres, is
## standing on the highest peak.
const PEAKS := "crags__peaks"
const PEAK_NEAR := 0.6
## This near the island's rim counts as walking along its edge, in metres.
const RIM_NEAR := 4.0

var achievements: XoriaAchievements
var _peak := 0.0


func _init(p_achievements: XoriaAchievements) -> void:
	achievements = p_achievements


## The kind of a tree (XoriaWalkGround.trees).
static func kind_of(tree: Dictionary) -> int:
	for part: String in TREES:
		if part in tree.called:
			return TREES[part]
	return SNOWY_PINE if tree.land == SNOWY_LAND else PINE


## How high the highest peak is, in board space.
static func peak_of(world: XoriaWorld) -> float:
	var peaks := world.lands.find_child(PEAKS, true, false) as MeshInstance3D
	if peaks == null:
		return INF
	return (world.board.global_transform.affine_inverse() * peaks.global_transform * peaks.get_aabb()).end.y


## Which stretch of the island's edge a spot is by.
static func stretch_at(p: Vector3) -> int:
	var all: int = XoriaAchievements.WALK_SETS.rim
	return posmod(floori(atan2(p.z, p.x) / TAU * all), all)


## Looks at where they are and what they are doing now.
func see(walker: XoriaWalker) -> void:
	var at := walker.position
	var ground := walker.ground
	var land := XoriaWalkMap.land_at(Vector2(at.x, at.z))
	var tree := walker.treetop()
	if tree >= 0:
		achievements.add_walk("trees", kind_of(ground.trees[tree]))
		if String(ground.trees[tree].called).begins_with(OLD_PINE):
			achievements.earn("old_pine")
		return
	if walker.swimming:
		achievements.add_walk("swum", land)
	elif walker.climbing or not walker.is_on_floor():
		return
	else:
		achievements.add_walk("lands", land)
		if _peak == 0.0:
			_peak = peak_of(ground.world)
		if at.y > _peak - PEAK_NEAR:
			achievements.earn("top_of_world")
	if Vector2(at.x, at.z).length() > ground.rim_at(at) - RIM_NEAR:
		achievements.add_walk("rim", stretch_at(at))
