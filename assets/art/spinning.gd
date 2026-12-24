extends Node3D
## Turns a part of a land round its own axis forever, such as the village
## green's windmill sails. The axis is in the part's own space.

@export var axis := Vector3(0, 0, 1)
@export var speed := 0.6  # radians a second


func _process(delta: float) -> void:
	rotate_object_local(axis.normalized(), speed * delta)
