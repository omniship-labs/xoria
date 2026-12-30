extends "res://game/main.gd"
## The game as it is filmed: the 3D is there from the first frame. (The real
## launch prepares it behind the launch screen, which takes many minutes when
## every frame is written to a film.)


func _hold_3d_for_first_frame() -> void:
	while world.stir_next():
		pass
