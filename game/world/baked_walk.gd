class_name XoriaBakedWalk
extends Resource
## Where villagers can stand (XoriaWalkMap), worked out ahead of time by
## tools/world/bake_walk.gd.

## The ground's height at each cell's middle, in metres.
@export var heights := PackedFloat32Array()
## Which stretch of connected ground each cell belongs to, 0 for none.
@export var stretches := PackedInt32Array()
