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

## Room between Game over's headline or panel and the world, and between the
## headline and an achievement toast, in UI pixels.
const GAME_OVER_GAP_PX := 8.0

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
## A new player's first game while Wisp leads it (XoriaFirstGame), else null.
var first_game: XoriaFirstGame
## Start the guided first game for a new player (tests that aren't about it
## turn it off).
var ask_rules := true
## How this device reaches friends close by (play mode 4): the same Wi-Fi in
## the apps, nothing yet in a browser. Tests put a fake link here before _ready.
var transport: XoriaTransport
## How this device reaches friends far away: the relay. Tests put a relay with
## a fake socket here before _ready (with a fake near link in transport).
var far_transport: XoriaTransport
## True in a build that opens no port and so has no close-by play over Wi-Fi:
## the Mac App Store one, whose sandbox lets nothing connect to it (Technical
## design, Nearby play). It reaches friends through the relay, and close by over
## Bluetooth. The export preset sets the feature.
var relay_only := OS.has_feature("relay_only")
## Bluetooth on a computer. Made in _setup_nearby; tests put their own here.
var radio: XoriaBluetoothHelper
## Where nearby games in progress are kept (tests point it elsewhere).
var nearby_games_path := XoriaNearbyGames.DEFAULT_PATH
## Friends close by, invites and saved nearby games.
var lobby: XoriaNearbyLobby
## Game Center, when this build has it (iPhone and iPad): signed in quietly.
var game_center: XoriaGameCenter
var game_center_reports: XoriaGameCenterReports
## Says an achievement was earned: Apple's banner or the game's toast.
var announcer: XoriaAchievementAnnouncer
## Google Play Games, when this build has it (from Google Play): signed in
## quietly.
var play_games: XoriaPlayGames
var play_games_reports: XoriaPlayGamesReports
## The nearby game on the board, or null.
var nearby_match: XoriaNearbyMatch
## The villagers of every land (issues #50 and #54).
var villagers := XoriaVillagers.new()
## The animals of every land, on the villagers' ground and in the water (#537).
var animals := XoriaAnimals.new()
## Where the villagers' memories are kept (tests point it elsewhere before _ready).
var villagers_path := XoriaVillagers.DEFAULT_MEMORY
## Ambience, music and the sounds of play (issue #44).
var soundscape := XoriaSoundscape.new()
## The voices of the villagers and animals (issue #59).
var voices := XoriaVoices.new()
## Stands in for the world behind a menu on a phone.
var still_world := XoriaStillWorld.new()
## Explore's drone controls (play mode 3).
var explore_controls := XoriaExploreControls.new()
## Explore's Walk: going about as one of the lands' people.
var walk := XoriaExploreWalk.new()
## The waves the drone, people and animals make in the water.
var waves := XoriaWaterWaves.new()
## What the drone brushes, blows up and startles as it flies low.
var touch := XoriaDroneTouch.new()
## The dip under the cove's water, on a game's first flight across the bay.
var under_water := XoriaUnderWater.new()
var walk_controls := XoriaWalkControls.new()
## Where photos go; empty means this device's usual place (tests set it).
var photo_dir_override := ""


## Comes before the world is ready, which it is before this node.
func _enter_tree() -> void:
	(get_node("World") as XoriaWorld).stir_later = true


func _ready() -> void:
	if XoriaAppLinks.wanted() and app_links.hand_over(XoriaAppLinks.started_with()):
		# A link opened a second copy: the one already open has taken it.
		set_process(false)
		get_tree().quit()
		return
	if eases:
		easing.load_from(settings_path.get_basename() + "_ease.cfg")
	XoriaPhoneTier.eased = easing.step
	XoriaPhoneTier.apply(get_viewport())
	get_viewport().size_changed.connect(func() -> void: XoriaPhoneTier.apply(get_viewport()))
	XoriaBootLog.mark("main")
	XoriaBootLog.mark_first_frame()
	XoriaBootLog.apply_switches(world)
	play_view.attach(session)
	_setup_villagers()
	soundscape.scene_now = sound_scene
	add_child(soundscape)
	soundscape.attach(rig, session)
	voices.awake = func() -> bool: return sound_scene() == XoriaSoundscape.Scene.PLAY
	add_child(voices)
	voices.attach(villagers)
	animals.called.connect(voices.animal)
	settings = XoriaSettings.load_from(settings_path)
	# Build the screens in the chosen theme, so nothing changes colour at launch.
	XoriaUI.apply_theme(XoriaThemeSwitch.is_dark(settings.theme, sky_now()))
	screens = XoriaScreens.new()
	ui.add_child(screens)
	screens.room_changed.connect(func() -> void:
		_set_camera_room()
		rig.reframe())
	_set_camera_room()
	# System follows the device when it moves between light and dark.
	DisplayServer.set_system_theme_change_callback(func() -> void:
		if settings.theme == XoriaSettings.ThemeChoice.SYSTEM:
			apply_theme())
	scoreboard = XoriaScoreboard.load_from(scoreboard_path)
	achievements = XoriaAchievements.load_from(achievements_path)
	screens.toast.shown.connect(soundscape.achievement)
	_setup_nearby()
	_setup_still_world()
	settings.changed.connect(apply_settings)
	apply_settings()
	screens.settings.show_settings(settings)
	screens.title.settings_pressed.connect(func() -> void: open_settings(screens.title))
	screens.menu.settings_pressed.connect(func() -> void: open_settings(screens.menu))
	screens.settings.how_to_play_pressed.connect(func() -> void: screens.show_rules(screens.settings))
	screens.settings.forget_pressed.connect(computer.forget_mirrow)
	screens.settings.reset_scoreboard_pressed.connect(func() -> void: scoreboard.reset())
	screens.about.link_pressed.connect(open_link)
	screens.first_open.chosen.connect(func(n: String) -> void:
		settings.set_value("player_name", n)
		show_title())
	screens.title.play_pressed.connect(func() -> void: screens.show_screen(screens.new_game))
	screens.title.explore_pressed.connect(open_explore)
	screens.title.achievements_pressed.connect(open_achievements)
	screens.achievements.leaderboards_pressed.connect(func() -> void: play_games.show_leaderboards())
	screens.achievements.back_pressed.connect(func() -> void:
		_game_center_corner(false)
		screens.show_screen(screens.title))
	screens.explore.back_pressed.connect(show_title)
	explore_controls.name = "ExploreControls"
	explore_controls.rig = rig
	explore_controls.sticks = screens.explore.sticks
	add_child(explore_controls)
	explore_controls.used.connect(screens.explore.drone_used)
	screens.explore.photo_pressed.connect(open_photo_mode)
	_setup_walk()
	_setup_waves()
	screens.photo.done_pressed.connect(close_photo_mode)
	screens.photo.shutter_pressed.connect(take_photo)
	screens.new_game.back_pressed.connect(show_title)
	screens.new_game.online_pressed.connect(func() -> void:
		# New game's Who starts goes with the games this player asks for.
		lobby.first_choice = screens.new_game.chosen_first()
		open_nearby())
	screens.new_game.settings = settings
	screens.new_game.start_pressed.connect(start_from_new_game)
	screens.menu.resume_pressed.connect(close_menu)
	screens.menu.restart_pressed.connect(func() -> void:
		if first_game:
			close_menu()
			first_game.restart()
		else:
			start_game(session.first_seat, session.toggles))
	screens.menu.rules_pressed.connect(func() -> void: screens.show_rules(screens.menu))
	screens.menu.leave_pressed.connect(show_title)
	play_view.menu_requested.connect(open_menu)
	screens.frame_meter.can_test = can_check_performance
	screens.frame_meter.performance_check_pressed.connect(start_performance_check)
	screens.performance_check.closed.connect(close_menu)
	screens.connection_log.status = _connection_status
	screens.connection_log.share_pressed.connect(func(text: String) -> void:
		if share.send_words(text) == XoriaShare.Way.COPIED:
			screens.connection_log.share_button.text = "Copied")
	_setup_pause_log()
	play_view.undo_requested.connect(undo)
	play_view.game_over_ready.connect(show_game_over)
	screens.game_over.rematch_pressed.connect(rematch)
	screens.game_over.room_changed.connect(_frame_game_over)
	screens.game_over.menu_pressed.connect(show_title)
	screens.game_over.play_far_pressed.connect(func() -> void:
		show_title()
		open_nearby()
		send_far_invite())
	screens.menu.send_far_pressed.connect(send_game_far)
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
	session.lesson_ended.connect(func(owner: int, _b: XoriaBoard) -> void:
		if first_game:
			first_game.lesson_ended(owner))
	screens.speech.next_pressed.connect(func() -> void:
		if first_game:
			first_game.next())
	screens.speech.skip_pressed.connect(leave_first_game)
	play_view.lock_changed.connect(func(_on: bool) -> void: refresh_hud())
	computer.thinking_changed.connect(func(_on: bool) -> void: refresh_hud())
	show_title()
	_hold_3d_for_first_frame()


## The Sky theme moves the sun and moon this often, in seconds.
const SKY_STEP := 1.0
## Tests and screenshots set a moment of the sky here; null follows the clock.
var fixed_sky: XoriaSkyClock
var _sky_wait := 0.0
## The whole-picture effects this run uses (XoriaPostEffects.settings_for).
var effects := {}
## Photo mode's depth of field while it is open, and where it focuses (metres).
var _photo_dof: CameraAttributesPractical
var _photo_focus := 0.0


## Tells the camera which parts of the screen the world must keep out of: below
## a half-open fold, and under the clock and the home bar.
func _set_camera_room() -> void:
	rig.fold_bottom_px = screens.fold_world_bottom
	rig.fold_sides_px = screens.fold_world_sides
	rig.stacked_controls = int(screens.stacked_controls)
	rig.safe_top_px = screens.safe_insets.y
	rig.safe_bottom_px = screens.safe_insets.w


## The computer thinks a little every frame and moves once the flight and the
## last mark have settled and no screen is open.
func _process(delta: float) -> void:
	_keep_pace()
	if settings.theme == XoriaSettings.ThemeChoice.SKY:
		_sky_wait -= delta
		if _sky_wait <= 0.0 and not screens.performance_check.running:
			_sky_wait = SKY_STEP
			apply_theme()
	native.poll()
	app_links.poll()
	if widget_feed:
		widget_feed.poll()
	if turn_pings:
		turn_pings.poll()
	if live_feed:
		live_feed.poll()
	share.poll()
	lobby.poll()
	_update_reconnect(delta)
	_update_far_turn()
	# The open move list has its replay where a line of help would sit.
	screens.speech.allowed = not screens.far_turn.visible \
		and (screens.speech.waits() or not screens.hud.moves_panel.visible) and (screens.current == null
		or (first_game != null and first_game.is_opening() and screens.current == screens.title))
	# Another screen opened over Explore (an invite, say): the drone lets go.
	if (explore_controls.active or walk.active) and screens.current not in [screens.explore, screens.photo]:
		explore_controls.active = false
		stop_walking()
		Engine.time_scale = 1.0
	_update_photo_focus()
	play_view.picks_blocked = in_game and (session.is_computer_turn() or session.is_friend_turn()
		or (session.is_nearby() and lobby.away) or screens.speech.waits())
	if not in_game:
		return
	computer.update(screens.current == null and not play_view.locked and not rig.is_flying())


## Applies the settings to the camera, the world and the sound.
func apply_settings() -> void:
	rig.flights_enabled = settings.camera_flight
	rig.reduced_motion = settings.reduced_motion
	XoriaUI.reduced_motion = settings.reduced_motion
	villagers.reduced_motion = settings.reduced_motion
	animals.reduced_motion = settings.reduced_motion
	walk.reduced_motion = settings.reduced_motion
	waves.reduced_motion = settings.reduced_motion
	touch.reduced_motion = settings.reduced_motion
	walk.water_moves = not settings.reduced_motion
	screens.hud.map.reduced_motion = settings.reduced_motion
	screens.rules.set_still(settings.reduced_motion)
	screens.toast.reduced_motion = settings.reduced_motion
	world.set_reduced_motion(settings.reduced_motion)
	set_frame_cap()
	apply_ease()
	XoriaAudioLevels.apply(settings)
	screens.text_scale = settings.text_scale()
	XoriaUI.apply_contrast(settings.high_contrast, screens)
	apply_theme()
	if lobby.player_name != settings.player_name:
		lobby.player_name = settings.player_name
		if _visible_nearby:
			lobby.open()


## Menus hold the world still behind them (still_world.gd).
func _setup_still_world() -> void:
	still_world.may_hold = func() -> bool:
		return not holding_3d and boot_cover == null
	still_world.resting = [villagers, animals]
	still_world.changed.connect(set_frame_cap)
	screens.screen_changing.connect(func(dimmed: bool) -> void: still_world.covered = dimmed)
	world.relit.connect(func() -> void: still_world.wait(XoriaStillWorld.LIGHT_FRAMES))
	add_child(still_world)


## Whether this phone finds its own frame rate (pace.gd). Tests set it.
var paced := XoriaPhoneTier.finds_its_pace()
## One pace for the world and one for the menus over the still world
## (still_world.gd), which are far lighter to draw.
var world_pace := XoriaPace.new()
var menu_pace := XoriaPace.new()
var _last_frame_usec := 0
## Whether nobody can see the window: minimised, on another desktop, or all
## behind other windows. A phone and a browser stop a hidden game themselves.
## Tests stand in for it.
var window_hidden := func() -> bool: return DisplayServer.get_name() != "headless" \
		and not DisplayServer.window_can_draw()
var _was_hidden := false
## How often a computer looks whether its screen's rate changed, in seconds.
const SCREEN_LOOK := 2.0
var _screen_look := SCREEN_LOOK
var _screen_rate := DisplayServer.screen_get_refresh_rate()


## As many frames as the phone holds, or 30 with the battery saver. A computer
## draws about 60, however fast its screen, to stay cool and quiet. A phone's
## browser has a set rate, twice as high over the still world. Nearly none while
## the window is hidden.
func set_frame_cap() -> void:
	if screens.performance_check.running:
		return  # it draws flat out, and puts the cap back
	if _was_hidden:
		Engine.max_fps = XoriaPhoneTier.HIDDEN_FPS
		return
	Engine.max_fps = XoriaPhoneTier.frame_cap(settings.battery_saver)
	if settings.battery_saver:
		return
	if paced:
		Engine.max_fps = _pace().cap()
	elif not XoriaPhoneTier.is_phone() and DisplayServer.screen_get_refresh_rate() > 1.0:
		Engine.max_fps = XoriaPhoneTier.computer_cap(DisplayServer.screen_get_refresh_rate())
	elif still_world.holding:
		Engine.max_fps = XoriaStillWorld.MENU_FPS


func _pace() -> XoriaPace:
	return menu_pace if still_world.holding else world_pace


## Whether this device draws less when it can't keep up (ease.gd). Not where
## nothing is drawn, nor on a page opened at ?full, for screenshots of the whole
## picture in software. Tests set it.
var eases := DisplayServer.get_name() != "headless" and not XoriaBootLog.flag("full")
var easing := XoriaEase.new()


## Draws the world as this device can: its effects, its pixels and its parts.
func apply_ease() -> void:
	var look := XoriaEase.look(easing.step, XoriaPhoneTier.is_phone())
	XoriaPhoneTier.eased = easing.step
	XoriaPhoneTier.apply(get_viewport())
	world.ease(look)
	effects = XoriaPostEffects.settings_for(XoriaPostEffects.current_renderer(),
		XoriaPhoneTier.is_phone(), settings.battery_saver, XoriaPostEffects.in_headset(), not look.glow)
	XoriaPostEffects.apply_to_world(world, effects)


## The rate the world should hold before its picture has to give way: a
## computer's screen up to 60, on a phone the least of its pace.
func _smooth_rate() -> int:
	if settings.battery_saver or XoriaPhoneTier.is_phone():
		return XoriaPace.LEAST
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh <= 1.0:
		return XoriaEase.COMPUTER_RATE
	var cap := XoriaPhoneTier.computer_cap(refresh)
	return mini(XoriaEase.COMPUTER_RATE, cap if cap > 0 else roundi(refresh))


## Watches how long frames take, and draws less when they come out short.
func _keep_easing(took: float) -> void:
	if still_world.holding or is_photo_mode():
		easing.rest()
	elif easing.add_frame(took, _smooth_rate()):
		apply_ease()
		if easing.step > 0:
			XoriaBootLog.mark("picture eased to step %d" % easing.step)


## Watches how long frames take, and sets the rate they allow.
func _keep_pace() -> void:
	var now := Time.get_ticks_usec()
	var took := (now - _last_frame_usec) / 1e6
	_last_frame_usec = now
	# The launch gets ready at full speed, seen or not.
	var hidden: bool = window_hidden.call() and not holding_3d and boot_cover == null
	if hidden != _was_hidden:
		_was_hidden = hidden
		set_frame_cap()
		return
	if hidden or holding_3d or boot_cover != null or screens.performance_check.running:
		easing.rest()
		return
	if eases:
		_keep_easing(took)
	if not paced or settings.battery_saver:
		# The window may have gone to another screen, with another rate.
		_screen_look -= took
		if _screen_look <= 0.0:
			_screen_look = SCREEN_LOOK
			var refresh := DisplayServer.screen_get_refresh_rate()
			if refresh != _screen_rate:
				_screen_rate = refresh
				set_frame_cap()
		return
	var pace := _pace()
	pace.set_screen(DisplayServer.screen_get_refresh_rate())
	pace.add_frame(took)
	if Engine.max_fps != pace.cap():
		set_frame_cap()


## Light is the morning and Dark the night, in the menus and in the world.
## Sky follows the real sun and moon.
func apply_theme() -> void:
	if settings.theme == XoriaSettings.ThemeChoice.SKY:
		var sky := sky_now()
		XoriaUI.apply_theme(XoriaThemeSwitch.is_dark(settings.theme, sky), screens)
		screens.game_over.recolour()
		world.set_sky(sky)
		return
	var dark := XoriaThemeSwitch.is_dark(settings.theme)
	XoriaUI.apply_theme(dark, screens)
	screens.game_over.recolour()
	world.set_night(dark)


## The sky now, or the fixed sky a test or screenshot asks for.
func sky_now() -> XoriaSkyClock:
	return fixed_sky if fixed_sky else XoriaSkyClock.now()


## Opens a link from About in the browser. Tests and screenshots set
## link_opener to keep the browser shut.
var link_opener := func(url: String) -> void: OS.shell_open(url)


func open_link(url: String) -> void:
	link_opener.call(url)


func open_settings(return_to: Control) -> void:
	screens.settings.show_mirrow(computer.mirrow_games())
	screens.settings.show_scoreboard(scoreboard)
	screens.show_settings(return_to)


## Which music and ambience fit what is on screen: the game under play and on
## Game over, Explore and photo mode; the title; and every other screen.
func sound_scene() -> XoriaSoundscape.Scene:
	var at := screens.current
	if at in [screens.explore, screens.photo, screens.game_over] or (in_game and at == null):
		return XoriaSoundscape.Scene.PLAY
	if at == null or at in [screens.title, screens.first_open]:
		return XoriaSoundscape.Scene.TITLE
	return XoriaSoundscape.Scene.MENUS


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


## The start: the studio card (OmniShip Labs presents) over the world fades,
## and the title and its buttons fade in after it. Plays once per launch. Any
## key, click or touch finishes it at once (and still does what it does). With
## reduced motion the card shows briefly. The card is already up at the first
## frame: the boot splash is the same card, so it carries on from it without
## blinking out and back.
const OPENING_CARD_FADE := 0.5
const OPENING_CARD_HOLD := 1.0
const OPENING_HOLD := 1.0
const OPENING_TITLE_AT := 2.7
const OPENING_TITLE_FADE := 0.6

var _opened := false
## The studio card at launch. Off for now (decision, 19 Dec): the game goes
## from the launch screen straight to the title.
## Tests of the opening turn it on before _ready.
var opening_at_launch := false
var _opening: Tween
var studio_card: XoriaStudioCard


func play_opening() -> void:
	if _opening:
		_opening.kill()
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
	_opening.tween_property(screens, "modulate:a", 1.0, OPENING_TITLE_FADE) \
		.set_delay(hold + 0.3 if quick else OPENING_TITLE_AT)
	_opening.finished.connect(_end_opening)


func is_opening() -> bool:
	return _opening != null


func finish_opening() -> void:
	if _opening:
		_opening.kill()
	screens.modulate.a = 1.0
	_end_opening()


func _end_opening() -> void:
	_opening = null
	if studio_card:
		studio_card.queue_free()
		studio_card = null


func _input(event: InputEvent) -> void:
	if not (event.is_pressed() and not event.is_echo()
			and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch)):
		return
	if _opening:
		finish_opening()
	if _launch_pending:
		finish_launch_glide()


## The launch on a phone (decision, 19 Dec): the launch screen fades into the
## title view as it was (the long lens over the board), the camera holds
## there a moment, then glides down to the title's drone shot, low over the
## south edge. The logo fades in, in its usual place, as the glide slows, and
## the buttons once it has nearly settled, so the title arrives with the shot.
## Any key, click or touch lands it at once (and still does what it does).
## Wide screens, reduced motion and flights off go straight to the title.
const LAUNCH_HOLD := 0.4
const LAUNCH_LOGO_AT := 1.6
const LAUNCH_LOGO_FADE := 0.9
const LAUNCH_ACTIONS_AT := 2.4
const LAUNCH_ACTIONS_FADE := 0.5

## True from launch until the glide has landed and the title is all there.
var _launch_pending := false
var _launch: Tween


func is_launch_gliding() -> bool:
	return _launch_pending


func _start_launch_glide() -> void:
	if not _launch_pending or not is_inside_tree():
		return
	# Already somewhere else (a game, Explore): land it where it is.
	if in_game or rig.view != XoriaCameraRig.View.TITLE:
		finish_launch_glide()
		return
	rig.glide_to_title()
	var title: XoriaTitleScreen = screens.title
	_launch = create_tween().set_parallel(true)
	_launch.tween_method(func(a: float) -> void: title.set_reveal(a, title.actions_alpha()),
		0.0, 1.0, LAUNCH_LOGO_FADE).set_delay(LAUNCH_LOGO_AT).set_trans(Tween.TRANS_SINE)
	_launch.tween_method(func(a: float) -> void: title.set_reveal(title.logo_alpha(), a),
		0.0, 1.0, LAUNCH_ACTIONS_FADE).set_delay(LAUNCH_ACTIONS_AT).set_trans(Tween.TRANS_SINE)
	_launch.finished.connect(func() -> void:
		_launch = null
		_launch_pending = false)


## Lands the launch glide now: the camera eases into the title shot and the
## logo and buttons are all there.
func finish_launch_glide() -> void:
	if not _launch_pending:
		return
	_launch_pending = false
	if _launch:
		_launch.kill()
		_launch = null
	if rig.is_flying():
		rig.skip_flight()
	elif rig.view == XoriaCameraRig.View.TITLE:
		rig.view_title()
	screens.title.set_reveal(1.0, 1.0)


func show_title() -> void:
	# Leaving the first game part way counts as having had it.
	if first_game:
		first_game = null
		settings.set_value("rules_seen", true)
	# Back from Explore or a game the camera glides to the title shot.
	var glide_back := rig.is_free() or is_exploring() or is_photo_mode() or in_game
	stop_walking()
	explore_controls.active = false
	Engine.time_scale = 1.0
	computer.cancel()
	_leave_nearby()
	# Play online reached any other way tosses a coin for who starts.
	if lobby:
		lobby.first_choice = -1
	in_game = false
	screens.in_game = false
	play_view.set_process_unhandled_key_input(false)
	ray_input.set_process_unhandled_input(false)
	play_view.release_hold()
	play_view.cancel_preview()
	world.reset_lands()
	villagers.clear_marks()
	villagers.set_chosen(-1)
	animals.step_off()
	play_view.marks.clear()
	play_view.land_results.sync_to(XoriaBoard.new_game())
	screens.speech.hush()
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	var launch := not _opened
	if not _opened:
		_opened = true
		if opening_at_launch:
			play_opening()
	var first := launch and _wants_first_game()
	if launch and not first and not opening_at_launch and rig.has_title_glide():
		# The launch glide (phones): start on the title view as it was, and
		# glide once the world is drawn (see _start_launch_glide).
		rig.view_title_start()
		_launch_pending = true
	else:
		finish_launch_glide()
		if glide_back:
			rig.glide_to_title(rig.title_return_seconds)
		else:
			rig.view_title()
	if first:
		_start_first_game()
		return
	# The launch glide fades the logo and buttons in; any other way here shows
	# them at once (Wisp's opening hides the buttons, and Skip leaves it early).
	var shown := 0.0 if _launch_pending else 1.0
	screens.title.set_reveal(shown, shown)
	if ask_name and settings.needs_name():
		screens.show_screen(screens.first_open)
		return
	if _nearby_first:
		_nearby_first = false
		open_nearby()
		return
	screens.show_screen(screens.title)
	_title_shown = true
	_show_link_invite()
	_open_widget_link()


## Someone new starts playing at once, and gives their name afterwards. A
## friend's invite comes first: they give their name and join the friend.
func _wants_first_game() -> bool:
	if not (ask_name and ask_rules and settings.needs_name() and not settings.rules_seen):
		return false
	_read_link()
	return not _nearby_first and (opened_link.get("code", "") as String).is_empty()


func _start_first_game() -> void:
	first_game = XoriaFirstGame.new(self)
	screens.show_screen(screens.title)
	screens.title.set_reveal(1.0, 0.0)
	screens.speech.allowed = true
	first_game.begin()


## Skip, while Wisp talks: on to the name and the title.
func leave_first_game() -> void:
	if first_game:
		show_title()


## The one-land lesson against Wisp, straight from the title view.
func start_lesson(land: int) -> void:
	session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	_enter_play()
	session.start_lesson(land)
	computer.new_game()
	refresh_hud()


## The lesson is done: a real game against Wisp, on all nine lands.
func start_real_first_game() -> void:
	first_game = null
	settings.set_value("rules_seen", true)
	session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	start_game(0, rule_toggles())


## Explore (play mode 3): from the title, the camera glides down to the
## south edge and hands over to the drone, with only Back and the photo button
## on screen.
func open_explore() -> void:
	finish_launch_glide()
	world.clear_prop_fade()
	screens.show_screen(screens.explore)
	explore_controls.active = true
	rig.enter_free()


func _setup_walk() -> void:
	walk.world = world
	walk.rig = rig
	walk.villagers = villagers
	walk.controls = walk_controls
	walk.deeds = XoriaWalkDeeds.new(achievements)
	walk_controls.name = "WalkControls"
	walk_controls.pad = screens.explore.walk_pad
	walk_controls.used.connect(screens.explore.drone_used)
	walk_controls.zoomed.connect(walk.zoom)
	walk_controls.jump_pressed.connect(func() -> void:
		if walk.active and not walk.is_arriving():
			walk.walker.ask_jump())
	walk_controls.jump_released.connect(func() -> void:
		if walk.active:
			walk.walker.let_go_jump())
	add_child(walk_controls)
	add_child(walk)
	screens.explore.walk_pressed.connect(func() -> void:
		if walk.active:
			stop_walking()
			explore_controls.active = true
		else:
			start_walking())


func _setup_waves() -> void:
	waves.world = world
	waves.rig = rig
	waves.animals = animals
	waves.villagers = villagers
	waves.walk = walk
	add_child(waves)
	touch.world = world
	touch.rig = rig
	touch.waves = waves
	touch.animals = animals
	world.board.add_child(touch)
	under_water.world = world
	under_water.rig = rig
	world.board.add_child(under_water)
	rig.dives.connect(animals.make_way)


## Explore's Walk: the drone's camera glides down behind one of the people, and
## the player goes about as them.
func start_walking() -> void:
	if not is_exploring() or not rig.is_free():
		return
	if walk.start():
		explore_controls.active = false
		walk_controls.active = true
		screens.explore.set_walking(true)
		screens.toast.top_px = screens.explore.toast_px()
		achievements.earn("first_steps")


func stop_walking() -> void:
	if not walk.active:
		return
	walk_controls.active = false
	walk.stop()
	screens.explore.set_walking(false)


func is_exploring() -> bool:
	return screens.current == screens.explore


## Photo mode (issue #48): pauses the world's time (the sky, the sea, the
## sway in every land, villagers), not the renderer, so the drone still flies
## to frame the shot.
func open_photo_mode() -> void:
	if not is_exploring() or not rig.is_free():
		return
	Engine.time_scale = 0.0
	if walk.active:
		walk.pause()
		walk_controls.active = false
		explore_controls.active = true
	screens.show_screen(screens.photo)


func close_photo_mode() -> void:
	Engine.time_scale = 1.0
	if walk.active:
		walk.resume()
		explore_controls.active = false
		walk_controls.active = true
	screens.show_screen(screens.explore)


## Waits until a frame has been drawn (without the UI), or half a second of
## frames when nothing draws (a headless run), so the UI always comes back.
## Whether one was drawn.
func _a_frame_drawn() -> bool:
	var drawn := [false]
	var mark := func() -> void: drawn[0] = true
	RenderingServer.frame_post_draw.connect(mark, CONNECT_ONE_SHOT)
	for i in 30:
		await get_tree().process_frame
		if drawn[0]:
			return true
	if RenderingServer.frame_post_draw.is_connected(mark):
		RenderingServer.frame_post_draw.disconnect(mark)
	return false


func is_photo_mode() -> bool:
	return screens.current == screens.photo


## Photo mode's depth of field, where the renderer has it: focuses where the
## middle of the frame meets the ground, following the drone as it frames
## the shot (each frame, since the world's time is paused), and goes when
## photo mode does.
func _update_photo_focus() -> void:
	var cam := rig.camera
	if not (is_photo_mode() and effects.get("photo_dof", false)):
		if _photo_dof:
			if cam.attributes == _photo_dof:
				cam.attributes = null
			_photo_dof = null
		return
	var xf := world.board.global_transform.affine_inverse() * cam.global_transform
	var ground := world.terrain.height_at
	if rig.free.under_cover():
		# Under a tree or a bridge, what is over the camera is not the ground.
		ground = func(x: float, z: float) -> float: return world.room.at(x, z, xf.origin.y).x - XoriaDroneRoom.APART
	var focus := XoriaPostEffects.focus_distance(xf.origin, -xf.basis.z, ground)
	if _photo_dof == null:
		_photo_focus = focus
		_photo_dof = XoriaPostEffects.photo_attributes(focus)
		cam.attributes = _photo_dof
		return
	_photo_focus = lerpf(_photo_focus, focus, XoriaPostEffects.FOCUS_EASE)
	XoriaPostEffects.set_focus(_photo_dof, _photo_focus)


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
## when their land is won, and step off a field that is being chosen. So do the
## animals.
func _setup_villagers() -> void:
	villagers.world = world
	rig.passers.villagers = villagers
	rig.passers.animals = animals
	world.board.add_child(villagers)
	villagers.memory_path = villagers_path
	var crowd: bool = XoriaEase.look(easing.step, XoriaPhoneTier.is_phone()).crowd
	villagers.populate(-1 if crowd else XoriaEase.FEW)
	animals.world = world
	animals.villagers = villagers
	world.board.add_child(animals)
	animals.populate(-1 if crowd else XoriaEase.FEW)
	world.mark_landed.connect(func(land: int, field: int, _mark: Node3D) -> void:
		villagers.on_mark(R.move_of(land, field), session.board().field_owner(land, field))
		animals.on_mark(R.move_of(land, field)))
	session.land_closed.connect(func(land: int, owner: int, _line: int, _b: XoriaBoard) -> void:
		if owner == R.CROSS or owner == R.RING:
			villagers.on_land_won(land, owner))
	session.game_ended.connect(func(_w: int, _n: int, b: XoriaBoard) -> void:
		villagers.on_game_over(b))
	for sig in ["started", "undone"]:
		session.connect(sig, func(a = null, b = null) -> void:
			villagers.sync(b if b is XoriaBoard else a)
			animals.step_off())
	play_view.preview_changed.connect(func(mv: int) -> void:
		villagers.set_chosen(mv)
		animals.step_off())


## The rule toggles for a new game, from the settings (the computer plays them
## too).
func rule_toggles() -> Dictionary:
	return settings.rule_toggles()


## Start on New game: against the computer or two people on this device.
func start_from_new_game(first_seat: int) -> void:
	if screens.new_game.vs_computer:
		session.set_computer(screens.new_game.level)
	else:
		session.set_local()
	start_game(first_seat, rule_toggles())


func start_game(first_seat: int, toggles: Dictionary = {}) -> void:
	_enter_play()
	# A headset never has its view moved by itself.
	rig.dip_next = not XoriaPostEffects.in_headset()
	computer.new_game()
	session.start(first_seat, toggles)


## From any screen to the board, ready for a game to start.
func _enter_play() -> void:
	finish_launch_glide()
	# The chips take the top of the screen in play.
	announcer.clear()
	in_game = true
	screens.in_game = true
	screens.hide_all()
	play_view.set_process_unhandled_key_input(true)
	ray_input.set_process_unhandled_input(true)
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	screens.title.set_reveal(1.0, 1.0)


## When the phone switches to another app, a game on this device stops on the
## menu, so nothing has moved on when the player comes back. A nearby game
## carries on: the friend may still be playing.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_APPLICATION_FOCUS_OUT
			and OS.has_feature("mobile")):
		if widget_feed:
			widget_feed.flush()
		on_left_app()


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


## The performance check runs over a game on this device, so no friend waits for it,
## and only between turns' flights.
func can_check_performance() -> bool:
	return in_game and screens.current == null and not session.is_nearby() and not rig.is_flying()


## Times what each part of the picture costs (performance_check.gd). The game waits
## under it as it does under the menu.
func start_performance_check() -> void:
	if not can_check_performance():
		return
	open_menu()
	screens.show_screen(screens.performance_check)
	screens.performance_check.held = ("Held in play: %d frames a second, in menus: %d" % [world_pace.rate, menu_pace.rate]
		if paced and not settings.battery_saver else "Held to %d frames a second" % XoriaPhoneTier.FPS_CAP
		if Engine.max_fps > 0 else "")
	if easing.step > 0:
		screens.performance_check.held += (" · " if screens.performance_check.held else "") \
			+ "Picture eased, step %d of %d" % [easing.step, XoriaEase.LAST]
	screens.performance_check.relight = apply_theme
	screens.performance_check.run(world, rig, [villagers, animals] as Array[Node])


## Where online play stands now, for the top of the connection log.
func _connection_status() -> String:
	var out := PackedStringArray()
	out.append("Xoria %s on %s" % [ProjectSettings.get_setting("application/config/version", "?"), OS.get_name()])
	var relay := far_transport as XoriaRelayTransport
	if relay:
		for code: String in relay.rooms:
			out.append("code " + relay.describe(code))
	for id in lobby.games.ids():
		out.append("game %s with friend %s: %d moves, %s%s" % [XoriaNetLog.short(id),
			XoriaNetLog.short(lobby.games.friend_of(id)), lobby.games.record(id).move_count(),
			"your turn" if lobby.games.is_my_turn(id) else "their turn",
			", last move not confirmed" if lobby.games.may_have_missed(id) else ""])
	if lobby.current:
		out.append("open now: game %s" % XoriaNetLog.short(lobby.current.game_id))
	return "\n".join(out)


## Watches real play for pauses while the frame meter shows (pause_log.gd).
func _setup_pause_log() -> void:
	var log := screens.pause_log
	log.doing = _doing
	screens.frame_meter.visibility_changed.connect(func() -> void:
		log.recording = screens.frame_meter.visible)
	screens.performance_check.share_pressed.connect(func(text: String) -> void:
		if share.send_words(text) == XoriaShare.Way.COPIED:
			screens.performance_check.share_button.text = "Copied")
	session.started.connect(func(_b: XoriaBoard) -> void: log.note("a new game"))
	session.move_played.connect(func(mv: int, _p: int, _b: XoriaBoard) -> void:
		log.note("a mark, " + XoriaPerformanceCheck.land_name(R.land_of(mv)).to_lower()))
	session.land_closed.connect(func(land: int, _o: int, _line: int, _b: XoriaBoard) -> void:
		log.note("the end of " + XoriaPerformanceCheck.land_name(land).to_lower()))
	session.game_ended.connect(func(_w: int, _n: int, _b: XoriaBoard) -> void: log.note("the last mark"))
	play_view.preview_changed.connect(func(mv: int) -> void:
		if mv >= 0:
			log.note("choosing a field"))
	rig.flight_started.connect(func() -> void: log.note("setting off"))
	rig.arrived.connect(func() -> void: log.note("arriving"))


## What the game is doing, for the pause log. The performance check
## doesn't count, and nor does the launch.
func _doing() -> String:
	if holding_3d or boot_cover != null or screens.current == screens.performance_check:
		return ""
	if screens.current == screens.title:
		return "Title"
	if screens.current == screens.explore or screens.current == screens.photo:
		return "Walking" if walk.active else "Exploring"
	if screens.current != null:
		return "Menus"
	if play_view.is_holding():
		return "A mark landing"
	return "Flying" if rig.is_flying() else "Between marks"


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
	screens.game_over.computer_seat = session.computer_seat if session.is_vs_computer() else -1
	screens.game_over.seat_names = [XoriaHud.seat_name(session, 0), XoriaHud.seat_name(session, 1)]
	screens.game_over.show_result(winner, seat, won, b, session.seat_of(XoriaRules.RING))
	var key := count_game(winner)
	if settings.helped_games < XoriaSettings.HELPED_GAMES:
		settings.set_value("helped_games", settings.helped_games + 1)
	if key.is_empty():
		screens.game_over.show_tally({})
	else:
		screens.game_over.show_tally(scoreboard.tally(key), screens.game_over.seat_names[0],
			opponent_name())
	screens.game_over.play_far_button.visible = far_transport != null \
		and not session.is_nearby() and not session.is_vs_computer()
	if session.is_nearby():
		# A rematch asks the friend again (who starts as chosen, or a new coin
		# toss).
		screens.game_over.note_label.text = ""
	screens.show_screen(screens.game_over)
	# Fit the whole world between the headline and the Game over panel, so the
	# winning lands and the light joining them stay in view.
	_set_game_over_room()
	rig.view_world()


## Tells the camera how much of the screen Game over's headline and panel
## take, notch and home bar included, and puts a toast under the headline.
## Returns whether that changed.
func _set_game_over_room() -> bool:
	var top := screens.safe_insets.y + screens.game_over.header_px() + GAME_OVER_GAP_PX
	var bottom := screens.safe_insets.w + screens.game_over.panel_px() + GAME_OVER_GAP_PX
	screens.toast.top_px = screens.game_over.header_px() + GAME_OVER_GAP_PX
	if is_equal_approx(top, rig.extra_top_px) and is_equal_approx(bottom, rig.extra_bottom_px):
		return false
	rig.extra_top_px = top
	rig.extra_bottom_px = bottom
	return true


## The headline or the panel settled at another size, or the phone turned:
## the world fits the new room, carrying on a flight that is under way.
func _frame_game_over() -> void:
	if screens.current == screens.game_over and _set_game_over_room():
		rig.refit_world()


## Apple's Game Center badge shows only on the Achievements screen.
func _game_center_corner(on: bool) -> void:
	if game_center != null:
		game_center.set_access_point(on)


## Google Play Games has no badge like Apple's, so the Achievements screen has a
## button of its own for its leaderboards once the player is signed in.
func _offer_leaderboards() -> void:
	screens.achievements.show_leaderboards_button(play_games != null and play_games.is_signed_in())


## Achievements and win rates, from the title (issue #331).
func open_achievements() -> void:
	_game_center_corner(true)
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
	return is_far(nearby_match.friend_id)


## The score against this opponent so far, for the HUD; "" where games
## against them aren't counted.
func score_line() -> String:
	var key := opponent_key()
	if key.is_empty():
		return ""
	var t := scoreboard.tally(key)
	var draws := "1 draw" if t.ties == 1 else "%d draws" % t.ties
	return "%s\u2003%d – %d\u2003%s\n%s" % [XoriaHud.seat_name(session, 0), t.wins, t.losses,
		opponent_name(), draws]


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
	announcer.clear()
	rig.extra_bottom_px = 0.0
	rig.extra_top_px = 0.0
	computer.new_game()
	session.rematch()


func refresh_hud() -> void:
	play_view.picks_blocked = in_game and (session.is_computer_turn() or screens.speech.waits())
	screens.hud.refresh(session, play_view.locked, computer.is_thinking())
	screens.hud.set_score(score_line())
	_refresh_help()


## A line each turn that says where to play and why, in the first few games.
func _refresh_help() -> void:
	if first_game:
		first_game.refresh()
		return
	var line := ""
	if in_game and settings.helped_games < XoriaSettings.HELPED_GAMES:
		line = XoriaTurnHelp.line(session)
	# Swap sides sits in the same place.
	if line.is_empty() or screens.hud.swap_button.visible:
		screens.speech.hush()
	else:
		screens.speech.say(XoriaTurnHelp.speaker(session), line)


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


## True when link is far itself or already carries it.
static func _reaches(link: XoriaTransport, far: XoriaTransport) -> bool:
	if link == far:
		return true
	if link is XoriaMultiTransport:
		var multi := link as XoriaMultiTransport
		return _reaches(multi.near, far) or _reaches(multi.far, far)
	return false


func _setup_nearby() -> void:
	var from_app := ""
	if transport == null:
		if radio == null and not OS.has_feature("web") and not native.available():
			radio = XoriaBluetoothHelper.new()
		if OS.has_feature("web"):
			# A browser can't reach UDP: it plays only with the app it came from.
			from_app = XoriaSocketTransport.url_for_page()
			var socket := XoriaSocketTransport.new()
			socket.url = from_app
			transport = socket if not from_app.is_empty() else XoriaTransport.new()
		elif relay_only:
			transport = XoriaTransport.new()
		elif native.available():
			# Phones and tablets: the same Wi-Fi, and Bluetooth for two with no
			# shared network (or none at all).
			var wifi := XoriaEnetTransport.new()
			if OS.has_feature("ios"):
				wifi.finder = XoriaNativeLanFinder.new(native)
			transport = XoriaMultiTransport.new(wifi, XoriaBleTransport.new(native))
		else:
			transport = XoriaEnetTransport.new()
		# Computers: Bluetooth too, through the program beside the game.
		if radio != null and radio.available():
			var ble := XoriaBleTransport.new(radio)
			transport = ble if relay_only else XoriaMultiTransport.new(transport, ble)
		if far_transport == null:
			far_transport = XoriaRelayTransport.new()
	# Friends far away come through the relay; close by first when both work.
	# The phone's own close-by links (Wi-Fi and Bluetooth) are a pair already,
	# so the relay goes round that pair rather than being left out.
	if far_transport != null and not _reaches(transport, far_transport):
		transport = XoriaMultiTransport.new(transport, far_transport)
	lobby = XoriaNearbyLobby.new(transport, XoriaNearbyGames.load_from(nearby_games_path),
		settings.player_id, settings.player_name)
	game_center = XoriaGameCenter.create()
	game_center.signed_in.connect(screens.first_open.suggest)
	game_center.start()
	game_center_reports = XoriaGameCenterReports.new(game_center, achievements)
	announcer = XoriaAchievementAnnouncer.new(screens.toast, game_center)
	achievements.unlocked.connect(announcer.announce)
	play_games = XoriaPlayGames.create()
	play_games.signed_in.connect(_offer_leaderboards)
	play_games.start()
	play_games_reports = XoriaPlayGamesReports.new(play_games, achievements)
	widget_feed = XoriaWidgetFeed.new(native, achievements, lobby.games)
	native.opened.connect(func(_features: PackedStringArray) -> void: widget_feed.resend())
	if not from_app.is_empty():
		# Opened from a friend's QR code: straight to them after the name.
		lobby.ask_first_found()
		_nearby_first = true
	var scr := screens.nearby
	if relay_only and not (radio != null and radio.available()):
		scr.empty_label.text = scr.NOBODY_ONLINE
	scr.back_pressed.connect(func() -> void:
		_set_visible_nearby(false)
		screens.show_screen(screens.new_game))
	scr.play_pressed.connect(ask_friend)
	scr.remove_pressed.connect(func(game_id: String) -> void:
		lobby.games.remove(game_id)
		_refresh_nearby())
	scr.continue_pressed.connect(func(game_id: String) -> void:
		lobby.open_game(game_id)
		_refresh_nearby())
	screens.cant_find.back_pressed.connect(open_nearby)
	screens.cant_find.play_pressed.connect(join_with_code)
	lobby.friends_changed.connect(func() -> void:
		# A code reached the friend and they were asked: wait on the list.
		if screens.current == screens.cant_find and lobby.outgoing:
			open_nearby()
			scr.asking = lobby.outgoing.friend_id
		_refresh_nearby())
	lobby.games_changed.connect(_refresh_nearby)
	lobby.invited.connect(func(game_id: String, friend_name: String) -> void:
		var from: String = lobby.pending.get(game_id, [""])[0]
		screens.invite.show_invite(game_id, friend_name, lobby.games.has(game_id), is_far(from)))
	lobby.turn_came.connect(func(game_id: String, friend_name: String) -> void:
		# Play online shows it on the game's row already.
		if screens.current != screens.nearby:
			screens.invite.show_turn(game_id, friend_name, not lobby.games.ending(game_id).is_empty()))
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
	screens.invite.play_pressed.connect(func(game_id: String) -> void:
		if game_id.begins_with(LINK_INVITE):
			_join_from_link(game_id.trim_prefix(LINK_INVITE))
		elif lobby.games.has(game_id) and not lobby.pending.has(game_id):
			lobby.open_game(game_id)
		else:
			lobby.accept(game_id))
	screens.invite.later_pressed.connect(func(game_id: String) -> void:
		if not game_id.begins_with(LINK_INVITE):
			lobby.later(game_id))
	_setup_far()
	if not settings.needs_name():
		lobby.wake() # so a friend's move shows from the start
	screens.friend_away.play_else_pressed.connect(show_title)
	screens.friend_away.wait_pressed.connect(func() -> void: screens.hide_all())


func _exit_tree() -> void:
	app_links.close()
	if transport:
		transport.close()
	# Gone before the first frame (a test, say): give the viewport its 3D back.
	if holding_3d:
		get_viewport().disable_3d = false
		holding_3d = false


## True while the launch holds the 3D back for the first frame.
var holding_3d := false
## The launch screen, kept over everything while the 3D is held back and
## until the world's first frame is drawn.
var boot_cover: Control
## How long the launch screen takes to fade into the title, in seconds.
const BOOT_COVER_FADE := 0.3


## The first frame at launch draws no 3D, only the launch screen (the boot
## splash, drawn again over everything so nothing changes on screen). The
## world's shaders (Godot's own and Xoria's) can take seconds to compile on a
## phone the first time, and iOS closes an app whose first frame takes more
## than 10 s (an iPhone build was closed that way, 19 Dec). Once that frame
## is up the 3D comes back and compiles behind the launch screen, which then
## fades into the title.
func _hold_3d_for_first_frame() -> void:
	var vp := get_viewport()
	vp.disable_3d = true
	holding_3d = true
	boot_cover = make_boot_cover()
	ui.add_child(boot_cover)
	XoriaBootLog.mark("3D held for the first frame")
	# A headless run (the tests) draws nothing, so it has nothing to prepare.
	var draws := await _a_frame_drawn()
	if not is_inside_tree():
		return
	while world.stir_next():
		if draws:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	vp.disable_3d = false
	holding_3d = false
	XoriaBootLog.mark("3D back, compiling the world")
	if draws:
		await _prepare_world()
		if not is_inside_tree() or boot_cover == null:
			return
	await _a_frame_drawn()
	if not is_inside_tree() or boot_cover == null:
		return
	XoriaBootLog.mark("world drawn")
	if not XoriaMarkRehearsal.is_done():
		var rehearsal := XoriaMarkRehearsal.new()
		rehearsal.start(world, rig.camera)
		if draws:
			await _prepare_world()
			if not is_inside_tree() or boot_cover == null:
				return
		for i in XoriaMarkRehearsal.FRAMES:
			var drawn := await _a_frame_drawn()
			if not is_inside_tree() or boot_cover == null:
				return
			if not drawn:
				break  # nothing draws here, so there is nothing to prepare
		rehearsal.free()
		XoriaBootLog.mark("marks rehearsed")
	if _launch_pending:
		get_tree().create_timer(BOOT_COVER_FADE + LAUNCH_HOLD).timeout.connect(_start_launch_glide)
	var fade := create_tween()
	fade.tween_property(boot_cover, "modulate:a", 0.0, BOOT_COVER_FADE)
	await fade.finished
	if boot_cover:
		boot_cover.queue_free()
		boot_cover = null


## Has the graphics driver prepare all the world needs while the launch screen
## is up, in steps short enough for iOS to be answered in between: a close asked
## for while the game stood still was never heard, and 5 s later iOS killed the
## app and called it a crash (an iPhone build, 26 Dec).
func _prepare_world() -> void:
	var prep := XoriaShaderPrep.new()
	prep.hide_all(world)
	await _a_frame_drawn()
	while is_inside_tree() and prep.step():
		await get_tree().process_frame
	prep.show_all()


## The boot splash as a screen: its colour, and its picture (the phone one on
## phones) scaled to fit, as the engine draws it.
static func make_boot_cover() -> Control:
	var cover := ColorRect.new()
	cover.name = "BootCover"
	cover.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := "application/boot_splash/image"
	if XoriaPhoneTier.is_phone() and ProjectSettings.has_setting(key + ".mobile"):
		key += ".mobile"
	var path: String = ProjectSettings.get_setting(key, "")
	if path != "" and ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.name = "Splash"
		pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cover.add_child(pic)
	return cover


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


## Opens Play online: friends ready to play, your games, Invite a friend and
## Have a code?.
func open_nearby() -> void:
	_set_visible_nearby(true)
	screens.nearby.asking = ""
	screens.nearby.show_note("")
	screens.nearby.show_invite_note("" if far_transport else "Invites need the app.")
	screens.nearby.invite_button.disabled = far_transport == null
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
	screens.nearby.waiting_code = far_waiting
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
		if turn_pings and not session.board().is_over():
			turn_pings.moved(nearby_match.friend_id)


## Leaving the board: a nearby game stays saved for later.
func _leave_nearby() -> void:
	if nearby_match:
		lobby.leave_current()
		nearby_match = null
	if session.is_nearby():
		session.set_local()
	_stop_reconnecting()
	_set_visible_nearby(false)


# --- A friend far away (online play) --------------------------------------------

## The code of the invite this player sent and is still waiting on, or "".
var far_waiting := ""
## Sends invite links: the share sheet, the browser's share, or a copy.
var share := XoriaShare.new():
	set(v):
		if share and share.finished.is_connected(_on_share_finished):
			share.finished.disconnect(_on_share_finished)
		share = v
		if share:
			share.finished.connect(_on_share_finished)
## An invite whose share sheet is still open: {"code", "game"}, game true when
## it carries the game on this device (Go online). Invite sent shows only once
## the sheet says the link went.
var _sharing := {}
## The app's native code on phones and tablets (addons/xoria_native): the share
## sheet, invite links that open the app, and Bluetooth. Elsewhere it has
## nothing to connect to and stays quiet.
var native := XoriaNativeBridge.new()
## Links that open the app on a computer.
var app_links := XoriaAppLinks.new()
## Notifications on iPhone and iPad (Online play, Reminders): the push
## address for the relay. Made with the relay.
var push_notes: XoriaPushNotes
## Pings a friend far away who leaves on their move.
var turn_pings: XoriaTurnPings
## What the Home and Lock Screen widgets show (iPhone and iPad).
var widget_feed: XoriaWidgetFeed
## The Live Activity for a game with a friend online (iPhone and iPad).
var live_feed: XoriaLiveFeed


func _setup_far() -> void:
	var online := screens.nearby
	online.invite_pressed.connect(send_far_invite)
	online.waiting_pressed.connect(func() -> void: _show_far_sent(far_waiting))
	online.have_code_pressed.connect(open_code_screen)
	screens.far_sent.back_pressed.connect(open_nearby)
	screens.far_sent.wait_pressed.connect(func() -> void: pass)
	screens.far_sent.send_again_pressed.connect(_share_invite)
	screens.far_sent.copy_pressed.connect(func() -> void: _copy_invite())
	if share.native == null:
		share.native = native
	# The default share is made before the setter can wire it up.
	if not share.finished.is_connected(_on_share_finished):
		share.finished.connect(_on_share_finished)
	native.link_opened.connect(_on_native_link)
	app_links.opened.connect(func(url: String) -> void:
		_on_native_link(url)
		DisplayServer.window_move_to_foreground())
	if XoriaAppLinks.wanted():
		if not relay_only:
			app_links.listen()
		XoriaAppLinks.register()
	native.message.connect(func(op: String, msg: Dictionary) -> void:
		if op == "fold":
			XoriaLayoutFit.set_native_fold(msg)
			screens.refit())
	lobby.invited.connect(_on_far_invited)
	if far_transport is XoriaRelayTransport:
		var relay := far_transport as XoriaRelayTransport
		push_notes = XoriaPushNotes.new(native, relay)
		push_notes.check()
		# Playing a friend far away for the first time: iOS's question about
		# notifications comes now, so a friend's Remind or move can reach this
		# player later.
		relay.peer_found.connect(func(id: String, _info: Dictionary) -> void:
			push_notes.ask()
			# Back again: a later Remind is a new one.
			online.reminded.erase(id))
		turn_pings = XoriaTurnPings.new(relay, lobby.games)
		live_feed = XoriaLiveFeed.new(native, relay, lobby.games)
		live_feed.current = func() -> XoriaNearbyMatch: return lobby.current
		online.remind_pressed.connect(func(friend_id: String) -> void:
			if not relay.remind(friend_id):
				online.show_note(REMIND_FAILED))
		relay.reminded.connect(_on_reminded)
		relay.code_failed.connect(func(_code: String) -> void:
			screens.cant_find.show_note(BAD_CODE))
		relay.busy.connect(func() -> void:
			far_waiting = ""
			var line := "Try again in a little while. Your games are safe."
			screens.nearby.show_invite_note(line)
			if screens.current == screens.far_sent:
				open_nearby()
				screens.nearby.show_invite_note(line))


const REMIND_FAILED := "Couldn't send a reminder right now. Try again later."


## The relay's answer to Remind.
func _on_reminded(friend_id: String, reason: String) -> void:
	var scr := screens.nearby
	var who := lobby.name_of(friend_id)
	if who.is_empty():
		who = "Your friend"
	match reason:
		"sent":
			scr.reminded[friend_id] = true
			scr.show_note("")
		"no_push":
			scr.show_note("%s hasn't turned on notifications for Xoria." % who)
		"too_soon":
			scr.reminded[friend_id] = true
			scr.show_note("You reminded %s a moment ago." % who)
		"online":
			scr.show_note("") # they just came back: their row says so
		_:
			scr.show_note(REMIND_FAILED)
	_refresh_nearby()


## Send an invite: makes (or keeps) this device's far code and shows it, and
## the friend who opens it is asked to play by their own device.
func send_far_invite() -> void:
	lobby.toggles = settings.rule_toggles()
	var code := lobby.far_code()
	if code.is_empty():
		screens.nearby.show_invite_note("No internet right now. Try again in a little while.")
		return
	_offer_invite(code, false)


## Sends a new invite's link. Where a share sheet opens, Invite sent waits
## until the sheet says the link went; closing the sheet without sending
## leaves the player where they were.
func _offer_invite(code: String, game: bool) -> void:
	var link := XoriaInviteLink.make(code, settings.player_name)
	var way := share.send(XoriaShare.invite_text(settings.player_name, code), link)
	if way == XoriaShare.Way.SHEET:
		_sharing = {"code": code, "game": game}
		return
	_sharing = {}
	_invite_out(code, way)


## The invite went (or its link was copied): Invite sent, with the code.
func _invite_out(code: String, way: XoriaShare.Way) -> void:
	far_waiting = code
	_show_far_sent(code)
	if way == XoriaShare.Way.COPIED:
		screens.far_sent.show_note("Link copied. Paste it to your friend.")


## A share sheet closed.
func _on_share_finished(way: XoriaShare.Way) -> void:
	if _sharing.is_empty():
		# Send again on Invite sent: already waiting there.
		if way == XoriaShare.Way.COPIED:
			screens.far_sent.show_note("Link copied. Paste it to your friend.")
		return
	var pending := _sharing
	_sharing = {}
	if way == XoriaShare.Way.NONE:
		if pending["game"]:
			lobby.cancel_send_far()
		return
	_invite_out(pending["code"], way)


func _show_far_sent(code: String) -> void:
	if code.is_empty():
		return
	screens.far_sent.show_code(code)
	screens.show_screen(screens.far_sent)


## Sends the waiting invite's link with the share sheet (Copy link where there
## is none).
func _share_invite() -> void:
	var link := XoriaInviteLink.make(far_waiting, settings.player_name)
	if share.send(XoriaShare.invite_text(settings.player_name, far_waiting), link) == XoriaShare.Way.COPIED:
		screens.far_sent.show_note("Link copied. Paste it to your friend.")


## The link to send for the waiting invite, onto the clipboard.
func _copy_invite() -> void:
	var link := XoriaInviteLink.make(far_waiting, settings.player_name)
	if link.is_empty():
		return
	DisplayServer.clipboard_set(link)
	screens.far_sent.show_note("Link copied. Paste it to your friend.")


## The line under their code when it reaches nobody.
const BAD_CODE := "That code didn't work. Check the letters with your friend."
## The player typed the code they were given to share.
const OWN_CODE := "That's your own code. Your friend types it on their device."


## Have a code?: this player's code to read out or scan, and a box for theirs.
## A game code (which works anywhere) when there is internet, else this
## device's code for a friend on the same network. A friend who uses it starts
## the game with no second tap, as an invite does.
func open_code_screen() -> void:
	var code := ""
	var link := ""
	if far_transport != null:
		lobby.toggles = settings.rule_toggles()
		code = lobby.far_code()
		if not code.is_empty():
			far_waiting = code
			link = XoriaInviteLink.make(code, settings.player_name)
	if code.is_empty():
		code = lobby.my_code()
		link = lobby.browser_link()
	screens.cant_find.show_code(code, link)
	screens.show_screen(screens.cant_find)


## Have a code?, then Join: a game code opens the friend's game anywhere; a
## device code reaches a friend on the same network. Either way they are asked
## to play.
func join_with_code(code: String) -> void:
	lobby.toggles = settings.rule_toggles()
	if code.length() == XoriaRelayTransport.CODE_LENGTH:
		join_far(code)
	elif lobby.join_code(code):
		screens.cant_find.show_note("Looking for them…")
	else:
		screens.cant_find.show_note(BAD_CODE)


## A game code: opens the friend's game and asks them to play.
func join_far(code: String) -> void:
	lobby.toggles = settings.rule_toggles()
	if XoriaRelayTransport.clean_code(code) == far_waiting and not far_waiting.is_empty():
		screens.cant_find.show_note(OWN_CODE)
	elif far_transport != null and lobby.join_far(code):
		if screens.current == screens.cant_find:
			if lobby.outgoing:
				# Asked again through a code used before.
				open_nearby()
				screens.nearby.asking = lobby.outgoing.friend_id
				_refresh_nearby()
			else:
				screens.cant_find.show_note("Joining…")
	else:
		screens.cant_find.show_note(BAD_CODE)


## The friend who opened this player's invite asks to play: that is the game
## the invite was for, so it starts without a second tap while this player is
## waiting for it. Anywhere else the usual banner asks.
func _on_far_invited(game_id: String, _friend_name: String) -> void:
	if far_waiting.is_empty() or lobby.games.has(game_id):
		return
	var friend_id: String = lobby.pending.get(game_id, [""])[0]
	var relay := far_transport as XoriaRelayTransport
	var room: XoriaRelayTransport.Room = relay.room_of(friend_id) if relay else null
	if room == null or room.code != far_waiting:
		return
	far_waiting = ""
	if screens.current in [screens.nearby, screens.far_sent]:
		screens.invite.hide_invite()
		lobby.accept(game_id)


## True when a friend is reached only through the relay (far away), not close by.
func is_far(friend_id: String) -> bool:
	if friend_id.is_empty() or not transport is XoriaMultiTransport:
		return false
	var multi := transport as XoriaMultiTransport
	return not multi.on_link("near", friend_id) and lobby.transport.known_peers().has(friend_id)


## Your friend's turn: one quiet line while a friend far away thinks, saying
## the player can leave and come back.
func _update_far_turn() -> void:
	var text := ""
	if in_game and screens.current == null and session.is_nearby() and session.is_friend_turn() \
			and nearby_match and not lobby.away and not screens.reconnecting.visible \
			and is_far(nearby_match.friend_id):
		text = "%s's turn." % session.friend_name
	if (screens.far_turn.get_meta("label") as Label).text != text or screens.far_turn.visible != not text.is_empty():
		screens.show_far_turn(text)


## Go online (Menu): the game on this device goes to the first
## friend who opens the code, moves and all. This device keeps the mark that
## just moved, so it is the friend's turn when they arrive.
func send_game_far() -> void:
	_set_visible_nearby(true)
	var mine := XoriaRules.RING if session.board().to_move == XoriaRules.CROSS else XoriaRules.CROSS
	var code := lobby.send_game_far(session.record, mine)
	if code.is_empty():
		screens.menu.subtitle.text = "No internet right now. Try again in a little while."
		return
	_offer_invite(code, true)


## Banner ids for an invite that came in a link rather than from the relay.
const LINK_INVITE := "link:"
## The invite link this copy was opened with, read once: {"code", "from"}.
var opened_link := {}
var _link_read := false
## The title has been shown once, so a link that arrives now shows at once.
var _title_shown := false


## Opened from a friend's invite link: once the player has a name, the title
## shows the friend's banner, and Play joins their game.
func _show_link_invite() -> void:
	_read_link()
	var code: String = opened_link.get("code", "")
	if code.is_empty() or far_transport == null:
		return
	var who: String = opened_link.get("from", "")
	opened_link = {}
	screens.invite.show_invite(LINK_INVITE + code, who if not who.is_empty() else "A friend",
		false, true)


func _read_link() -> void:
	if _link_read:
		return
	_link_read = true
	if opened_link.is_empty():
		opened_link = XoriaInviteLink.parse(XoriaInviteLink.opened_with())


## What a tapped widget asked for (XoriaWidgetFeed.parse_link), until the
## title is up to open it.
var widget_link := {}


## A widget was tapped (iPhone and iPad): its game opens as if Continue were
## pressed on it in Play online, or Achievements opens. A game in progress is
## left alone, so a tap never pulls the player out of a game.
func _open_widget_link() -> void:
	var link := widget_link
	widget_link = {}
	if link.is_empty() or in_game:
		return
	match link["open"]:
		"achievements":
			open_achievements()
		"game":
			open_nearby()
			var game_id: String = link["id"]
			if lobby.games.has(game_id):
				screens.nearby.continue_pressed.emit(game_id)


## An invite link opened the app on a phone or tablet (it was closed, or open in
## the background): the friend's banner shows as on the web, at once when the
## title has been shown, else once it is.
func _on_native_link(url: String) -> void:
	var widget := XoriaWidgetFeed.parse_link(url)
	if widget["open"] != "":
		widget_link = widget
		if _title_shown:
			_open_widget_link()
		return
	var link := XoriaInviteLink.parse(url)
	if (link["code"] as String).is_empty():
		return
	opened_link = link
	_link_read = true
	if first_game:
		# The friend is waiting: the first game gives way to the invite.
		leave_first_game()
	elif _title_shown:
		_show_link_invite()


func _join_from_link(code: String) -> void:
	_set_visible_nearby(true)
	lobby.toggles = settings.rule_toggles()
	if not lobby.join_far(code):
		open_nearby()
		screens.nearby.show_invite_note("That invite didn't work. Ask your friend for a new one.")
