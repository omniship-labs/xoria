extends Node
## The game's entry point: the world, the camera rig, input, the play view and
## the screens. Title, then Play, then New game, then the Play view (UX spec).

@onready var world: XoriaWorld = $World
@onready var rig: XoriaCameraRig = $CameraRig
@onready var ray_input: XoriaRayInput = $RayInput
@onready var play_view: XoriaPlayView = $PlayView
@onready var ui: CanvasLayer = $UI

## Height of the Game over panel and of its headline, with their margins, in
## UI pixels.
const GAME_OVER_PANEL_PX := 236.0
const GAME_OVER_HEADLINE_PX := 230.0

var session := XoriaGameSession.new()
## Plays the computer's turns when the person plays the computer.
var computer := XoriaComputerTurn.new(session)
var screens: XoriaScreens
## The player's settings, loaded from the save folder at launch.
var settings: XoriaSettings
## Where settings are kept (tests point it elsewhere before _ready).
var settings_path := XoriaSettings.DEFAULT_PATH
var in_game := false
## Ask for the player's name on first open (tests that aren't about it turn
## this off before _ready).
var ask_name := true


func _ready() -> void:
	play_view.attach(session)
	screens = XoriaScreens.new()
	ui.add_child(screens)
	settings = XoriaSettings.load_from(settings_path)
	settings.changed.connect(apply_settings)
	apply_settings()
	screens.settings.show_settings(settings)
	screens.title.settings_pressed.connect(func() -> void: open_settings(screens.title))
	screens.menu.settings_pressed.connect(func() -> void: open_settings(screens.menu))
	screens.settings.forget_pressed.connect(computer.forget_mirrow)
	screens.first_open.chosen.connect(func(n: String) -> void:
		settings.set_value("player_name", n)
		show_title())
	screens.title.play_pressed.connect(func() -> void: screens.show_screen(screens.new_game))
	screens.new_game.back_pressed.connect(show_title)
	screens.new_game.settings = settings
	screens.new_game.start_pressed.connect(func(first_seat: int) -> void:
		if screens.new_game.vs_computer:
			session.set_computer(screens.new_game.level)
		else:
			session.set_local()
		start_game(first_seat, rule_toggles()))
	screens.menu.resume_pressed.connect(close_menu)
	screens.menu.restart_pressed.connect(func() -> void:
		start_game(session.first_seat, session.toggles))
	screens.menu.rules_pressed.connect(func() -> void: screens.show_rules(screens.menu))
	screens.menu.leave_pressed.connect(show_title)
	play_view.menu_requested.connect(open_menu)
	play_view.undo_requested.connect(undo)
	play_view.game_over_ready.connect(show_game_over)
	screens.game_over.rematch_pressed.connect(rematch)
	screens.game_over.menu_pressed.connect(show_title)
	screens.hud.undo_pressed.connect(undo)
	screens.hud.swap_pressed.connect(func() -> void:
		if not play_view.locked:
			play_view.cancel_preview()
			session.swap())
	screens.hud.menu_pressed.connect(open_menu)
	screens.hud.place_pressed.connect(func() -> void:
		if play_view.preview_move >= 0 and not play_view.locked:
			play_view.place(play_view.preview_move))
	screens.hud.cancel_pressed.connect(play_view.cancel_preview)
	screens.hud.world_pressed.connect(func() -> void: rig.view_world())
	screens.hud.recentre_pressed.connect(func() -> void:
		if not session.board().is_over():
			play_view.show_turn_view(session.board()))
	play_view.preview_changed.connect(func(mv: int, chosen: bool) -> void:
		screens.hud.show_confirm(session, mv if chosen else -1))
	session.move_played.connect(func(_m: int, _p: int, _b: XoriaBoard) -> void: tap())
	for sig in ["started", "turn_changed", "move_played", "undone", "game_ended", "sides_swapped"]:
		session.connect(sig, func(_a = null, _b = null, _c = null) -> void: refresh_hud())
	play_view.lock_changed.connect(func(_on: bool) -> void: refresh_hud())
	computer.thinking_changed.connect(func(_on: bool) -> void: refresh_hud())
	show_title()


## The computer thinks a little every frame and moves once the flight and the
## last mark have settled and no screen is open.
func _process(_delta: float) -> void:
	play_view.picks_blocked = in_game and session.is_computer_turn()
	if not in_game:
		return
	computer.update(screens.current == null and not play_view.locked and not rig.is_flying())


## Applies the settings to the camera, the world and the sound.
func apply_settings() -> void:
	rig.flights_enabled = settings.camera_flight
	rig.reduced_motion = settings.reduced_motion
	world.set_reduced_motion(settings.reduced_motion)
	XoriaAudioLevels.apply(settings)


func open_settings(return_to: Control) -> void:
	screens.settings.show_mirrow(computer.mirrow_games())
	screens.show_settings(return_to)


## How long the light tap lasts when a mark lands, in milliseconds.
const TAP_MS := 30
## Taps made, for tests (a desktop has nothing to vibrate).
var taps := 0


## A light tap when a mark lands, on phones, if vibration is on (feature 13).
func tap() -> void:
	if not settings.vibration:
		return
	taps += 1
	Input.vibrate_handheld(TAP_MS, 0.4)


func show_title() -> void:
	computer.cancel()
	in_game = false
	screens.in_game = false
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	play_view.release_hold()
	play_view.cancel_preview()
	world.reset_lands()
	play_view.marks.clear()
	play_view.land_results.sync_to(XoriaBoard.new_game())
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	rig.view_world(true)
	if ask_name and settings.needs_name():
		screens.show_screen(screens.first_open)
		return
	screens.show_screen(screens.title)


## The rule toggles for a new game: the settings' between two people; all off
## against the computer, whose search doesn't play them yet.
func rule_toggles() -> Dictionary:
	return {} if session.is_vs_computer() else settings.rule_toggles()


func start_game(first_seat: int, toggles: Dictionary = {}) -> void:
	in_game = true
	screens.in_game = true
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	computer.new_game()
	session.start(first_seat, toggles)


func open_menu() -> void:
	if not in_game:
		return
	play_view.cancel_preview()
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	screens.menu.show_game(session)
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
	screens.game_over.seat_names = [XoriaHud.seat_name(session, 0), XoriaHud.seat_name(session, 1)]
	screens.game_over.show_result(winner, seat, won, b, session.seat_of(XoriaRules.RING))
	screens.show_screen(screens.game_over)
	# Fit the whole world between the headline and the Game over panel, so the
	# winning lands and the light joining them stay in view.
	rig.extra_bottom_px = GAME_OVER_PANEL_PX
	rig.extra_top_px = GAME_OVER_HEADLINE_PX
	rig.view_world()


## A clean game with the other player first.
func rematch() -> void:
	screens.hide_all()
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	computer.new_game()
	session.rematch()


func refresh_hud() -> void:
	play_view.picks_blocked = in_game and session.is_computer_turn()
	screens.hud.refresh(session, play_view.locked, computer.is_thinking())


## Undo takes back one move in a local game. Against the computer it goes back
## to the person's last move, stopping the computer if it is thinking.
func undo() -> void:
	if play_view.locked or session.board().is_over() or not session.can_undo():
		return
	computer.cancel()
	session.undo()
