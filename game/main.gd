extends Node
## The game's entry point: the world, the camera rig, input, the play view and
## the screens. Title, then Play, then New game, then the Play view (UX spec).

@onready var world: XoriaWorld = $World
@onready var rig: XoriaCameraRig = $CameraRig
@onready var ray_input: XoriaRayInput = $RayInput
@onready var play_view: XoriaPlayView = $PlayView
@onready var ui: CanvasLayer = $UI

## A photo was saved at path ("" for a download), or failed.
signal photo_taken(path: String, ok: bool)

## Height of the Game over panel and of its headline, with their margins, in
## UI pixels.
const GAME_OVER_PANEL_PX := 272.0
const GAME_OVER_HEADLINE_PX := 230.0

const R = preload("res://core/rules.gd")

var session := XoriaGameSession.new()
## Plays the computer's turns when the person plays the computer.
var computer := XoriaComputerTurn.new(session)
var screens: XoriaScreens
## The player's settings, loaded from the save folder at launch.
var settings: XoriaSettings
## Where settings are kept (tests point it elsewhere before _ready).
var settings_path := XoriaSettings.DEFAULT_PATH
## Wins, losses and draws per opponent (issue #150), loaded at launch.
var scoreboard: XoriaScoreboard
## Where the scoreboard is kept (tests point it elsewhere before _ready).
var scoreboard_path := XoriaScoreboard.DEFAULT_PATH
## Achievements and win rates (issue #330), loaded at launch.
var achievements: XoriaAchievements
## Where achievements are kept (tests point it elsewhere before _ready).
var achievements_path := XoriaAchievements.DEFAULT_PATH
## The game last counted on the scoreboard, so a game counts once.
var _counted: XoriaRecord
var in_game := false
## Ask for the player's name on first open (tests that aren't about it turn
## this off before _ready).
var ask_name := true
## Show How to play once, before the player's first game (tests that aren't
## about it turn this off before _ready).
var ask_rules := true
## How this device reaches friends close by (play mode 4): the same Wi-Fi in
## the apps, nothing yet in a browser. Tests put a fake link here before _ready.
var transport: XoriaTransport
## Where nearby games in progress are kept (tests point it elsewhere).
var nearby_games_path := XoriaNearbyGames.DEFAULT_PATH
## Friends close by, invites and saved nearby games.
var lobby: XoriaNearbyLobby
## Game Center, when this build has it (iPhone and iPad): signed in quietly.
var game_center: XoriaGameCenter
## The nearby game on the board, or null.
var nearby_match: XoriaNearbyMatch
## The villagers of every land (issue #50), on stand-in figures for now.
var villagers := XoriaVillagers.new()
## Explore's drone controls (play mode 3).
var explore_controls := XoriaExploreControls.new()
## Where photos go; empty means this device's usual place (tests set it).
var photo_dir_override := ""


func _ready() -> void:
	XoriaPhoneTier.apply(get_viewport())
	get_viewport().size_changed.connect(func() -> void: XoriaPhoneTier.apply(get_viewport()))
	XoriaBootLog.mark("main")
	XoriaBootLog.mark_first_frame()
	XoriaBootLog.apply_switches(world)
	play_view.attach(session)
	_setup_villagers()
	settings = XoriaSettings.load_from(settings_path)
	# Build the screens in the chosen theme, so nothing changes colour at launch.
	XoriaUI.apply_theme(XoriaThemeSwitch.is_dark(settings.theme, sky_now()))
	screens = XoriaScreens.new()
	ui.add_child(screens)
	screens.fold_changed.connect(func() -> void:
		rig.fold_bottom_px = screens.fold_world_bottom
		rig.reframe())
	rig.fold_bottom_px = screens.fold_world_bottom
	# System follows the device when it moves between light and dark.
	DisplayServer.set_system_theme_change_callback(func() -> void:
		if settings.theme == XoriaSettings.ThemeChoice.SYSTEM:
			apply_theme())
	scoreboard = XoriaScoreboard.load_from(scoreboard_path)
	achievements = XoriaAchievements.load_from(achievements_path)
	_setup_nearby()
	settings.changed.connect(apply_settings)
	apply_settings()
	screens.settings.show_settings(settings)
	screens.title.settings_pressed.connect(func() -> void: open_settings(screens.title))
	screens.menu.settings_pressed.connect(func() -> void: open_settings(screens.menu))
	screens.settings.how_to_play_pressed.connect(func() -> void: screens.show_rules(screens.settings))
	screens.settings.forget_pressed.connect(computer.forget_mirrow)
	screens.settings.reset_scoreboard_pressed.connect(func() -> void: scoreboard.reset())
	screens.first_open.chosen.connect(func(n: String) -> void:
		settings.set_value("player_name", n)
		show_title())
	screens.title.play_pressed.connect(func() -> void: screens.show_screen(screens.new_game))
	screens.title.explore_pressed.connect(open_explore)
	screens.title.achievements_pressed.connect(open_achievements)
	screens.achievements.back_pressed.connect(func() -> void: screens.show_screen(screens.title))
	screens.explore.back_pressed.connect(show_title)
	explore_controls.name = "ExploreControls"
	explore_controls.rig = rig
	add_child(explore_controls)
	explore_controls.used.connect(screens.explore.drone_used)
	screens.explore.photo_pressed.connect(open_photo_mode)
	screens.photo.done_pressed.connect(close_photo_mode)
	screens.photo.shutter_pressed.connect(take_photo)
	screens.new_game.back_pressed.connect(show_title)
	screens.new_game.nearby_pressed.connect(open_nearby)
	screens.new_game.settings = settings
	screens.new_game.start_pressed.connect(start_from_new_game)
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
	screens.hud.world_pressed.connect(play_view.view_world)
	screens.hud.land_pressed.connect(play_view.zoom_to_land)
	play_view.view_changed.connect(func() -> void:
		screens.hud.show_view(play_view.away, play_view.looking))
	screens.hud.recentre_pressed.connect(func() -> void:
		if not session.board().is_over():
			play_view.show_turn_view(session.board()))
	session.move_played.connect(func(_m: int, _p: int, _b: XoriaBoard) -> void: tap())
	session.move_played.connect(_send_nearby_move)
	for sig in ["started", "turn_changed", "move_played", "undone", "game_ended", "sides_swapped"]:
		session.connect(sig, func(_a = null, _b = null, _c = null) -> void: refresh_hud())
	play_view.lock_changed.connect(func(_on: bool) -> void: refresh_hud())
	computer.thinking_changed.connect(func(_on: bool) -> void: refresh_hud())
	show_title()


## The Sky theme moves the sun and moon this often, in seconds.
const SKY_STEP := 1.0
## Tests and screenshots set a moment of the sky here; null follows the clock.
var fixed_sky: XoriaSkyClock
var _sky_wait := 0.0


## The computer thinks a little every frame and moves once the flight and the
## last mark have settled and no screen is open.
func _process(delta: float) -> void:
	if settings.theme == XoriaSettings.ThemeChoice.SKY:
		_sky_wait -= delta
		if _sky_wait <= 0.0:
			_sky_wait = SKY_STEP
			apply_theme()
	lobby.poll()
	_update_reconnect(delta)
	# Another screen opened over Explore (an invite, say): the drone lets go.
	if explore_controls.active and screens.current not in [screens.explore, screens.photo]:
		explore_controls.active = false
		Engine.time_scale = 1.0
	play_view.picks_blocked = in_game and (session.is_computer_turn() or session.is_friend_turn()
		or (session.is_nearby() and lobby.away))
	if not in_game:
		return
	computer.update(screens.current == null and not play_view.locked and not rig.is_flying())


## Applies the settings to the camera, the world and the sound.
func apply_settings() -> void:
	rig.flights_enabled = settings.camera_flight
	rig.reduced_motion = settings.reduced_motion
	villagers.reduced_motion = settings.reduced_motion
	screens.hud.map.reduced_motion = settings.reduced_motion
	screens.rules.set_still(settings.reduced_motion)
	world.set_reduced_motion(settings.reduced_motion)
	Engine.max_fps = XoriaPhoneTier.frame_cap(settings.battery_saver)
	XoriaAudioLevels.apply(settings)
	screens.text_scale = settings.text_scale()
	XoriaUI.apply_contrast(settings.high_contrast, screens)
	apply_theme()
	if lobby.player_name != settings.player_name:
		lobby.player_name = settings.player_name
		if _visible_nearby:
			lobby.open()


## Light is the morning and Dark the night, in the menus and in the world.
## Sky follows the real sun and moon.
func apply_theme() -> void:
	if settings.theme == XoriaSettings.ThemeChoice.SKY:
		var sky := sky_now()
		XoriaUI.apply_theme(XoriaThemeSwitch.is_dark(settings.theme, sky), screens)
		world.set_sky(sky)
		return
	var dark := XoriaThemeSwitch.is_dark(settings.theme)
	XoriaUI.apply_theme(dark, screens)
	world.set_night(dark)


## The sky now, or the fixed sky a test or screenshot asks for.
func sky_now() -> XoriaSkyClock:
	return fixed_sky if fixed_sky else XoriaSkyClock.now()


func open_settings(return_to: Control) -> void:
	screens.settings.show_mirrow(computer.mirrow_games())
	screens.settings.show_scoreboard(scoreboard)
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


## The start: a white blanket of cloud lies over the world with the studio
## card on it (OmniShip Labs presents); the card fades, the blanket parts
## from the middle to show the board, and the title and its buttons fade in
## once the clouds are nearly gone. Plays once per launch. Any key, click or
## touch finishes it at once (and still does what it does). With reduced
## motion the card shows briefly and the clouds just fade. The card is already
## up at the first frame: the boot splash is the same card, so it carries on
## from it without blinking out and back.
const OPENING_CARD_FADE := 0.5
const OPENING_CARD_HOLD := 1.0
const OPENING_HOLD := 1.0
const OPENING_PART := 2.4
const OPENING_TITLE_AT := 2.7
const OPENING_TITLE_FADE := 0.6

var _opened := false
var _opening: Tween
var studio_card: XoriaStudioCard


func play_opening() -> void:
	if _opening:
		_opening.kill()
	world.clouds.set_part(0.0)
	screens.modulate.a = 0.0
	if studio_card == null:
		studio_card = XoriaStudioCard.new()
		ui.add_child(studio_card)
	studio_card.modulate.a = 1.0
	var quick := settings.reduced_motion
	var card_out := 0.8 if quick else OPENING_CARD_HOLD
	var hold := card_out + OPENING_CARD_FADE * 0.6 if quick else OPENING_HOLD
	_opening = create_tween().set_parallel(true)
	_opening.tween_property(studio_card, "modulate:a", 0.0, OPENING_CARD_FADE).set_delay(card_out)
	_opening.tween_method(world.clouds.set_part, 0.0, 1.0, 0.6 if quick else OPENING_PART) \
		.set_delay(hold).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_opening.tween_property(screens, "modulate:a", 1.0, OPENING_TITLE_FADE) \
		.set_delay(hold + 0.3 if quick else OPENING_TITLE_AT)
	_opening.finished.connect(_end_opening)


func is_opening() -> bool:
	return _opening != null


func finish_opening() -> void:
	if _opening:
		_opening.kill()
	world.clouds.set_part(1.0)
	screens.modulate.a = 1.0
	_end_opening()


func _end_opening() -> void:
	_opening = null
	if studio_card:
		studio_card.queue_free()
		studio_card = null


func _input(event: InputEvent) -> void:
	if _opening and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch):
		finish_opening()


func show_title() -> void:
	explore_controls.active = false
	Engine.time_scale = 1.0
	computer.cancel()
	_leave_nearby()
	in_game = false
	screens.in_game = false
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	play_view.release_hold()
	play_view.cancel_preview()
	world.reset_lands()
	villagers.clear_marks()
	villagers.set_chosen(-1)
	play_view.marks.clear()
	play_view.land_results.sync_to(XoriaBoard.new_game())
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	rig.view_title()
	if not _opened:
		_opened = true
		play_opening()
	if ask_name and settings.needs_name():
		screens.show_screen(screens.first_open)
		return
	if _nearby_first:
		_nearby_first = false
		open_nearby()
		return
	screens.show_screen(screens.title)


## Explore (play mode 3): from the title, the camera glides down to the
## south edge and hands over to the drone, with only Back and the photo button
## on screen.
func open_explore() -> void:
	world.clear_prop_fade()
	screens.show_screen(screens.explore)
	explore_controls.active = true
	rig.enter_free()


func is_exploring() -> bool:
	return screens.current == screens.explore


## Photo mode (issue #48): pauses the world's time (the sky, the sea, the
## sway in every land, villagers), not the renderer, so the drone still flies
## to frame the shot.
func open_photo_mode() -> void:
	if not is_exploring() or not rig.is_free():
		return
	Engine.time_scale = 0.0
	screens.show_screen(screens.photo)


func close_photo_mode() -> void:
	Engine.time_scale = 1.0
	screens.show_screen(screens.explore)


## Waits until a frame has been drawn (without the UI), or half a second of
## frames when nothing draws (a headless run), so the UI always comes back.
func _a_frame_drawn() -> void:
	var drawn := [false]
	var mark := func() -> void: drawn[0] = true
	RenderingServer.frame_post_draw.connect(mark, CONNECT_ONE_SHOT)
	for i in 30:
		await get_tree().process_frame
		if drawn[0]:
			return
	if RenderingServer.frame_post_draw.is_connected(mark):
		RenderingServer.frame_post_draw.disconnect(mark)


func is_photo_mode() -> bool:
	return screens.current == screens.photo


## Takes the shot: hides every button and line for one frame, saves what the
## camera sees, and says where it went.
func take_photo() -> void:
	if not is_photo_mode():
		return
	ui.visible = false
	await _a_frame_drawn()
	# A headless run (the tests) draws nothing to read back.
	var image: Image = null
	if DisplayServer.get_name() != "headless":
		image = get_viewport().get_texture().get_image()
	ui.visible = true
	var dir := photo_dir_override if photo_dir_override != "" else XoriaPhotoSaver.folder()
	var result := XoriaPhotoSaver.save(image, dir)
	var ok: bool = result[1] == OK
	screens.photo.show_saved(image, XoriaPhotoSaver.saved_text() if ok else "Couldn't save the photo")
	photo_taken.emit(result[0], ok)


## Villagers follow the game: they come round each new mark and cheer, cheer
## when their land is won, and step off a field that is being chosen.
func _setup_villagers() -> void:
	villagers.world = world
	world.board.add_child(villagers)
	villagers.populate()
	world.mark_landed.connect(func(land: int, field: int, _mark: Node3D) -> void:
		villagers.on_mark(R.move_of(land, field)))
	session.land_closed.connect(func(land: int, owner: int, _line: int, _b: XoriaBoard) -> void:
		if owner == R.CROSS or owner == R.RING:
			villagers.on_land_won(land))
	for sig in ["started", "undone"]:
		session.connect(sig, func(a = null, b = null) -> void:
			villagers.sync(b if b is XoriaBoard else a))
	play_view.preview_changed.connect(villagers.set_chosen)


## The rule toggles for a new game, from the settings (the computer plays them
## too).
func rule_toggles() -> Dictionary:
	return settings.rule_toggles()


## Start on New game: against the computer or two people on this device. The
## first time, How to play comes first, and the game starts when it closes.
func start_from_new_game(first_seat: int) -> void:
	if screens.new_game.vs_computer:
		session.set_computer(screens.new_game.level)
	else:
		session.set_local()
	var toggles := rule_toggles()
	if ask_rules and not settings.rules_seen:
		screens.show_first_rules(func() -> void:
			settings.set_value("rules_seen", true)
			start_game(first_seat, toggles))
		return
	start_game(first_seat, toggles)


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


## When the phone switches to another app, a game on this device stops on the
## menu, so nothing has moved on when the player comes back. A nearby game
## carries on: the friend may still be playing.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_APPLICATION_FOCUS_OUT
			and OS.has_feature("mobile")):
		_set_background_quiet(true)
		on_left_app()
	elif what == NOTIFICATION_APPLICATION_RESUMED or (what == NOTIFICATION_APPLICATION_FOCUS_IN
			and OS.has_feature("mobile")):
		_set_background_quiet(false)


## Away from the app, nothing plays: the Master bus is muted so the audio
## output has nothing to do while the phone may be closing the app.
func _set_background_quiet(quiet: bool) -> void:
	if not OS.has_feature("mobile"):
		return
	AudioServer.set_bus_mute(0, quiet)


func on_left_app() -> void:
	if not in_game or screens.current != null or session.is_nearby():
		return
	open_menu()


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
	var key := count_game(winner)
	if key.is_empty():
		screens.game_over.show_tally({})
	else:
		screens.game_over.show_tally(scoreboard.tally(key), screens.game_over.seat_names[0],
			opponent_name())
	if session.is_nearby():
		# A rematch asks the friend again, with a new coin toss.
		screens.game_over.note_label.text = ""
	screens.show_screen(screens.game_over)
	# Fit the whole world between the headline and the Game over panel, so the
	# winning lands and the light joining them stay in view.
	rig.extra_bottom_px = GAME_OVER_PANEL_PX
	rig.extra_top_px = GAME_OVER_HEADLINE_PX
	rig.view_world()


## Achievements and win rates, from the title (issue #331).
func open_achievements() -> void:
	screens.achievements.show_achievements(achievements)
	screens.show_screen(screens.achievements)


## Counts the game that just ended on the scoreboard, once, from seat 0's
## side. Returns the opponent's key, or "" when there is nothing to count.
func count_game(winner: int) -> String:
	var key := opponent_key()
	if key.is_empty() or _counted == session.record:
		return key
	_counted = session.record
	var outcome := XoriaScoreboard.Outcome.TIE
	if winner != XoriaRules.TIED:
		outcome = XoriaScoreboard.Outcome.WIN if session.seat_of(winner) == 0 \
			else XoriaScoreboard.Outcome.LOSS
	scoreboard.record(key, opponent_name(), outcome)
	achievements.record_game(key, session.board(), session.seat_marks[0], is_far_game())
	return key


## True when the friend game on the board goes through the relay: the friend
## is not close by.
func is_far_game() -> bool:
	if not session.is_nearby() or nearby_match == null or lobby == null:
		return false
	return not lobby.is_near(nearby_match.friend_id)


## Which scoreboard tally the game on the board counts towards.
func opponent_key() -> String:
	if session.is_nearby():
		var id := nearby_match.friend_id if nearby_match else ""
		return "" if id.is_empty() else XoriaScoreboard.friend_key(id)
	if session.is_vs_computer():
		return XoriaScoreboard.computer_key(session.computer_level)
	return XoriaScoreboard.LOCAL


## The opponent as the scoreboard shows them: the computer's level, the
## friend's name, or Player 2.
func opponent_name() -> String:
	if session.is_nearby():
		return session.friend_name
	if session.is_vs_computer():
		for entry in XoriaNewGameScreen.LEVELS:
			if entry[2] == session.computer_level:
				return entry[0]
	return "Player 2"


## A clean game with the other player first. With a friend nearby, asks them
## again from the friend list.
func rematch() -> void:
	if session.is_nearby():
		var friend_id := nearby_match.friend_id if nearby_match else ""
		show_title()
		open_nearby()
		if not friend_id.is_empty():
			ask_friend(friend_id)
		return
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


# --- A friend nearby (play mode 4) ---------------------------------------------

## Friends close by can see this player: only while A friend nearby or a
## nearby game is open (Technical design, Nearby play, Presence).
var _visible_nearby := false
## The page came from a friend's app: A friend nearby opens instead of the
## title, once.
var _nearby_first := false


func _set_visible_nearby(on: bool) -> void:
	if on and settings.needs_name():
		on = false
	if on == _visible_nearby:
		return
	_visible_nearby = on
	if on:
		lobby.open()
	else:
		lobby.close()


func _setup_nearby() -> void:
	var from_app := ""
	if transport == null:
		if OS.has_feature("web"):
			# A browser can't reach UDP: it plays only with the app it came from.
			from_app = XoriaSocketTransport.url_for_page()
			var socket := XoriaSocketTransport.new()
			socket.url = from_app
			transport = socket if not from_app.is_empty() else XoriaTransport.new()
		else:
			transport = XoriaEnetTransport.new()
	lobby = XoriaNearbyLobby.new(transport, XoriaNearbyGames.load_from(nearby_games_path),
		settings.player_id, settings.player_name)
	game_center = XoriaGameCenter.create()
	game_center.start()
	if not from_app.is_empty():
		# Opened from a friend's QR code: straight to them after the name.
		lobby.ask_first_found()
		_nearby_first = true
	var scr := screens.nearby
	scr.back_pressed.connect(func() -> void:
		_set_visible_nearby(false)
		screens.show_screen(screens.new_game))
	scr.play_pressed.connect(ask_friend)
	scr.continue_pressed.connect(func(game_id: String) -> void:
		if lobby.continue_game(game_id):
			scr.asking = lobby.games.friend_of(game_id)
			scr.show_note("")
		_refresh_nearby())
	scr.cant_find_pressed.connect(func() -> void:
		screens.cant_find.show_code(lobby.my_code(), lobby.browser_link())
		screens.show_screen(screens.cant_find))
	screens.cant_find.back_pressed.connect(open_nearby)
	screens.cant_find.play_pressed.connect(func(code: String) -> void:
		if lobby.join_code(code):
			screens.cant_find.show_note("Looking for them…")
		else:
			screens.cant_find.show_note("That code doesn't work. Check it with your friend."))
	lobby.friends_changed.connect(func() -> void:
		# A code reached the friend and they were asked: wait on the list.
		if screens.current == screens.cant_find and lobby.outgoing:
			open_nearby()
			scr.asking = lobby.outgoing.friend_id
		_refresh_nearby())
	lobby.games_changed.connect(_refresh_nearby)
	lobby.invited.connect(func(game_id: String, friend_name: String) -> void:
		screens.invite.show_invite(game_id, friend_name, lobby.games.has(game_id)))
	lobby.invite_withdrawn.connect(func(game_id: String) -> void:
		if screens.invite.game_id == game_id:
			screens.invite.hide_invite())
	lobby.declined.connect(func(friend_name: String) -> void:
		if screens.current == screens.cant_find:
			open_nearby()
		scr.asking = ""
		scr.show_note("%s can't play right now." % friend_name)
		_refresh_nearby())
	lobby.match_started.connect(start_nearby)
	lobby.friend_away.connect(func(_game_id: String) -> void:
		# A short drop picks up again by itself; a quiet line says so first.
		if in_game and session.is_nearby():
			play_view.cancel_preview()
			_reconnect_left = RECONNECT_SECONDS
			screens.reconnecting.visible = true)
	lobby.friend_back.connect(func(_game_id: String) -> void: _stop_reconnecting())
	screens.invite.play_pressed.connect(func(game_id: String) -> void: lobby.accept(game_id))
	screens.invite.later_pressed.connect(func(game_id: String) -> void: lobby.later(game_id))
	screens.friend_away.play_else_pressed.connect(show_title)
	screens.friend_away.wait_pressed.connect(func() -> void: screens.hide_all())


func _exit_tree() -> void:
	# Closing the app mid-search must not leave the computer's thread running.
	if computer != null and computer.task != null:
		computer.task.shutdown()
	if transport:
		transport.close()


## How long a dropped friend gets to come back before Your friend is away
## shows, in seconds (after their device has been unheard for a few seconds).
const RECONNECT_SECONDS := 10.0
var _reconnect_left := 0.0


func _update_reconnect(delta: float) -> void:
	if _reconnect_left <= 0.0:
		return
	if not (in_game and session.is_nearby() and lobby.away):
		_stop_reconnecting()
		return
	_reconnect_left -= delta
	if _reconnect_left <= 0.0:
		_stop_reconnecting()
		if screens.current == null:
			screens.show_screen(screens.friend_away)


func _stop_reconnecting() -> void:
	_reconnect_left = 0.0
	screens.reconnecting.visible = false


## Opens A friend nearby.
func open_nearby() -> void:
	_set_visible_nearby(true)
	screens.nearby.asking = ""
	screens.nearby.show_note("")
	screens.show_screen(screens.nearby)
	_refresh_nearby()


## Play next to a friend's name: asks them to play a new game.
func ask_friend(friend_id: String) -> void:
	lobby.toggles = settings.rule_toggles()
	if lobby.play_with(friend_id):
		screens.nearby.asking = friend_id
		screens.nearby.show_note("")
	_refresh_nearby()


func _refresh_nearby() -> void:
	if screens.current == screens.nearby:
		screens.nearby.show_lobby(lobby)


## A nearby game is on: the board shows it as it stands, this player in seat 0.
func start_nearby(m: XoriaNearbyMatch, friend_name: String) -> void:
	computer.cancel()
	_set_visible_nearby(true)
	nearby_match = m
	screens.nearby.asking = ""
	screens.invite.hide_invite()
	session.set_nearby(friend_name)
	in_game = true
	screens.in_game = true
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	session.resume(m.record, m.my_mark)
	m.move_played.connect(func(mv: int, mine: bool) -> void:
		if mine or nearby_match != m:
			return
		if not session.play(mv):
			session.resume(m.record, m.my_mark))
	m.record_reset.connect(func() -> void:
		if nearby_match == m:
			session.resume(m.record, m.my_mark))
	m.ended.connect(func(w: int) -> void:
		# The friend gave up: the board isn't over, so Game over shows here.
		if nearby_match == m and not session.board().is_over() and w != XoriaRules.NONE:
			play_view.set_locked(true)
			show_game_over(w, 0))


## This player's move on a nearby board goes to the friend.
func _send_nearby_move(mv: int, player: int, _b: XoriaBoard) -> void:
	if session.is_nearby() and nearby_match and player == nearby_match.my_mark \
			and nearby_match.record.move_count() < session.record.move_count():
		nearby_match.play(mv)


## Leaving the board: a nearby game stays saved for later.
func _leave_nearby() -> void:
	if nearby_match:
		lobby.leave_current()
		nearby_match = null
	if session.is_nearby():
		session.set_local()
	_stop_reconnecting()
	_set_visible_nearby(false)
