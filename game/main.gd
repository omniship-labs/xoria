extends Node
## The game's entry point: the world, the camera rig, input and the play view.

@onready var world: XoriaWorld = $World
@onready var rig: XoriaCameraRig = $CameraRig
@onready var ray_input: XoriaRayInput = $RayInput
@onready var play_view: XoriaPlayView = $PlayView

var session := XoriaGameSession.new()


func _ready() -> void:
	play_view.attach(session)
	session.start()
