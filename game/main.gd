extends Node
## The game's entry point: the world, the camera rig, input, the play view and
## the screens. Title, then Play, then New game, then the Play view (UX spec).

@onready var world: XoriaWorld = $World
@onready var rig: XoriaCameraRig = $CameraRig
@onready var ray_input: XoriaRayInput = $RayInput
@onready var play_view: XoriaPlayView = $PlayView
@onready var ui: CanvasLayer = $UI

## Height of the Game over panel and its margin, in UI pixels.
const GAME_OVER_PANEL_PX := 262.0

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
	play_view.game_over_ready.connect(show_game_over)
	screens.game_over.rematch_pressed.connect(rematch)
	screens.game_over.menu_pressed.connect(show_title)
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
	rig.extra_bottom_px = 0.0
	rig.view_world(true)
	screens.show_screen(screens.title)


func start_game(first_seat: int) -> void:
	in_game = true
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
	rig.extra_bottom_px = 0.0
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


func show_game_over(winner: int, _winning_lands: int) -> void:
	var b := session.board()
	var won: Array[int] = [
		XoriaRules.cells_of(b.lands_won_by(session.seat_marks[0])).size(),
		XoriaRules.cells_of(b.lands_won_by(session.seat_marks[1])).size(),
	]
	var seat := -1 if winner == XoriaRules.TIED else session.seat_of(winner)
	screens.game_over.show_result(winner, seat, won)
	screens.show_screen(screens.game_over)
	# Lift the whole world above the Game over panel, so the winning lands
	# and the light joining them stay in view.
	rig.extra_bottom_px = GAME_OVER_PANEL_PX
	rig.view_world()


## A clean game with the other player first.
func rematch() -> void:
	screens.hide_all()
	rig.extra_bottom_px = 0.0
	session.rematch()
