extends Node
## The game's entry point: the world, the camera rig, input, the play view and
## the screens. Title, then Play, then New game, then the Play view (UX spec).

@onready var world: XoriaWorld = $World
@onready var rig: XoriaCameraRig = $CameraRig
@onready var ray_input: XoriaRayInput = $RayInput
@onready var play_view: XoriaPlayView = $PlayView
@onready var ui: CanvasLayer = $UI

var session := XoriaGameSession.new()
var screens: XoriaScreens
var in_game := false


func _ready() -> void:
	play_view.attach(session)
	screens = XoriaScreens.new()
	ui.add_child(screens)
	screens.title.play_pressed.connect(func() -> void: screens.show_screen(screens.new_game))
	screens.new_game.back_pressed.connect(show_title)
	screens.new_game.start_pressed.connect(start_game)
	screens.menu.resume_pressed.connect(close_menu)
	screens.menu.restart_pressed.connect(func() -> void: start_game(session.seat_of(XoriaRules.CROSS)))
	screens.menu.rules_pressed.connect(func() -> void: screens.show_rules(screens.menu))
	screens.menu.leave_pressed.connect(show_title)
	play_view.menu_requested.connect(open_menu)
	show_title()


func show_title() -> void:
	in_game = false
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	play_view.release_hold()
	play_view.cancel_preview()
	world.reset_lands()
	play_view.marks.clear()
	play_view.land_results.sync_to(XoriaBoard.new_game())
	rig.view_world(true)
	screens.show_screen(screens.title)


func start_game(first_seat: int) -> void:
	in_game = true
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
	session.start(first_seat)


func open_menu() -> void:
	if not in_game:
		return
	play_view.cancel_preview()
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	screens.show_screen(screens.menu)


func close_menu() -> void:
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
