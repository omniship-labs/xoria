class_name XoriaBakedWalk
extends Resource
## Where villagers can stand and animals can swim (XoriaWalkMap), worked out ahead of time by
## tools/world/bake_walk.gd.

## The ground's height at each cell's middle, in metres.
@export var heights := PackedFloat32Array()
## Which stretch of connected ground each cell belongs to, 0 for none.
@export var stretches := PackedInt32Array()
## The same for open water: its surface at rest, and its stretches.
@export var water_heights := PackedFloat32Array()
@export var waters := PackedInt32Array()
## The links between stretches (XoriaWalkMap.LINK numbers each).
@export var links := PackedFloat32Array()
