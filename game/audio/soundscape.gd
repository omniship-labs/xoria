class_name XoriaSoundscape
extends Node
## Plays the game's sound (issue #44): each land's ambience and music, blended
## by where the camera is, and the sounds of play. The Audio brief says what
## plays where; XoriaSoundMap holds the maths.
##
## Music goes to the Music bus, everything else to the Sound bus, so the two
## sliders in Settings work on all of it. Only loops that can be heard are
## playing. All music shares one clock, so a piece that joins is in step.

const S = preload("res://game/audio/sound_map.gd")
const R = preload("res://core/rules.gd")

enum Scene { PLAY, TITLE, MENUS }

## How loud music and ambience are in each scene, before the sliders.
const MUSIC_LEVEL := {Scene.PLAY: 1.0, Scene.TITLE: 1.5, Scene.MENUS: 0.9}
const AMBIENCE_LEVEL := {Scene.PLAY: 0.85, Scene.TITLE: 0.35, Scene.MENUS: 0.25}
## Ambience with the whole world in view, under its music.
const WORLD_AMBIENCE := 0.5
## The music that ends a game.
const FINALE_LEVEL := 1.6
## Seconds a loop takes to get most of the way to a new level.
const SMOOTH := 0.4
## Quieter than this, a loop that is fading out stops.
const SILENT := 0.003
## Music under a land's sting, and for how long.
const DUCK := 0.35
const DUCK_SECONDS := 2.5
## A land's sting waits for the mark that won it to be heard.
const STING_DELAY := 0.5
## Ambient loops and land music heard at once: fewer on phones and the web.
const LAYERS := 9
const LAYERS_LIGHT := 4
const MUSIC_LAYERS := 4
const MUSIC_LAYERS_LIGHT := 2
const SHOTS := 6

var rig: XoriaCameraRig
var session: XoriaGameSession
## Says which Scene it is now.
var scene_now := func() -> Scene: return Scene.TITLE
var light := XoriaPhoneTier.is_phone() or OS.has_feature("web")
## Files played as one-off sounds, newest last (tests read it).
var played: PackedStringArray = []

var _loops := {} # path -> AudioStreamPlayer
var _gain := {} # path -> level now
var _loading := {} # path -> true
var _streams := {} # path -> AudioStream, one-off sounds
var _shots: Array[AudioStreamPlayer] = []
var _next_shot := 0
var _finale: AudioStreamPlayer
var _sting := ""
var _sting_in := 0.0
var _duck_left := 0.0
var _clock := 0.0
var _last_usec := 0
var _heights := Vector2(10.0, 50.0)
var _heights_in := 0.0


func _init() -> void:
	name = "Soundscape"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	XoriaAudioLevels.ensure_buses()
	for i in SHOTS:
		_shots.append(_player(XoriaAudioLevels.SOUND_BUS))
	_finale = _player(XoriaAudioLevels.MUSIC_BUS)
	_finale.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_finale.volume_db = linear_to_db(FINALE_LEVEL)
	# Many sounds at once are held just under full instead of crackling.
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


func attach(p_rig: XoriaCameraRig, p_session: XoriaGameSession) -> void:
	rig = p_rig
	session = p_session
	session.move_played.connect(_on_move)
	session.land_closed.connect(_on_land_closed)
	session.game_ended.connect(_on_game_ended)
	session.started.connect(func(_b: XoriaBoard) -> void: hush())
	session.undone.connect(func(_m: int, _b: XoriaBoard) -> void: hush())


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


# --- The sounds of play ---------------------------------------------------------

func _on_move(move: int, player: int, b: XoriaBoard) -> void:
	_shoot(S.placing_file(R.land_of(move), player, S.note_at(_clock, b.moves.size())))


## The person hears a win as a win and a loss as a loss. Two people sharing the
## device both hear wins.
func _is_loss(owner: int) -> bool:
	var seat := session.seat_of(owner)
	return (session.is_vs_computer() and seat == session.computer_seat) \
		or (session.is_nearby() and seat == session.friend_seat)


func _result(owner: int) -> String:
	if owner == R.TIED:
		return "tie"
	return "lose" if _is_loss(owner) else "win"


func _on_land_closed(land: int, owner: int, _line: int, b: XoriaBoard) -> void:
	if b.is_over():
		return # the end of the game plays instead
	_sting = S.land_file(land, _result(owner))
	_sting_in = STING_DELAY


func _on_game_ended(winner: int, _winning_lands: int, b: XoriaBoard) -> void:
	var result := _result(winner)
	# There is no music for a tie; with music off, the last land's sting is the
	# sound of the end.
	if result == "tie" or _muted(XoriaAudioLevels.MUSIC_BUS):
		_sting = S.land_file(R.land_of(b.moves[-1]), result)
		_sting_in = STING_DELAY
		return
	var path := S.music_file(result)
	_finale.stream = load(path)
	_finale.play()
	_note(path)


func achievement(id: String) -> void:
	_shoot(S.achievement_file(id))


## Stops what is left of the last game or move.
func hush() -> void:
	_sting = ""
	_duck_left = 0.0
	if _finale:
		_finale.stop()


func _shoot(path: String) -> void:
	if not _streams.has(path):
		_streams[path] = load(path)
	var p := _shots[_next_shot]
	_next_shot = (_next_shot + 1) % _shots.size()
	p.stream = _streams[path]
	p.play()
	_note(path)


func _note(path: String) -> void:
	played.append(path)
	if played.size() > 32:
		played.remove_at(0)


# --- Ambience and music -----------------------------------------------------------

func _process(_delta: float) -> void:
	# Photo mode stops the world's time but not its sound.
	var now := Time.get_ticks_usec()
	var delta := minf((now - _last_usec) / 1e6, 0.25) if _last_usec > 0 else 0.0
	_last_usec = now
	advance(delta)


## Moves the mix on by some seconds.
func advance(delta: float) -> void:
	if rig == null or not rig.is_inside_tree():
		return
	_keep_time(delta)
	_duck_left = maxf(_duck_left - delta, 0.0)
	if not _sting.is_empty():
		_sting_in -= delta
		if _sting_in <= 0.0:
			_shoot(_sting)
			_sting = ""
			_duck_left = DUCK_SECONDS
	_heights_in -= delta
	if _heights_in <= 0.0:
		_heights_in = 0.5
		_heights = _view_heights()
	var wanted := targets(scene_now.call(), listening_weights(), far_share())
	for path: String in wanted:
		if not _gain.has(path):
			_gain[path] = 0.0
	var k := 1.0 - exp(-delta / SMOOTH)
	for path: String in _gain.keys():
		_set_loop(path, wanted.get(path, 0.0), k)


## Every loop that should be heard and how loud, by path.
func targets(scene: Scene, weights: PackedFloat32Array, far: float) -> Dictionary:
	var out := {}
	if not _muted(XoriaAudioLevels.SOUND_BUS):
		var level: float = AMBIENCE_LEVEL[scene]
		if scene == Scene.PLAY:
			level = lerpf(level, WORLD_AMBIENCE, far)
		var beds := S.loudest(weights, LAYERS_LIGHT if light else LAYERS)
		for land in 9:
			_want(out, S.land_file(land, "ambient"), level * sqrt(beds[land]))
	if _muted(XoriaAudioLevels.MUSIC_BUS):
		return out
	var music: float = MUSIC_LEVEL[scene]
	if _finale and _finale.playing:
		music = 0.0
	elif _duck_left > 0.0:
		music *= DUCK
	match scene:
		Scene.TITLE:
			_want(out, S.music_file("title"), music)
		Scene.MENUS:
			_want(out, S.music_file("menus"), music)
		Scene.PLAY:
			_want(out, S.music_file("whole_world"), music * sin(far * PI * 0.5))
			var tunes := S.loudest(weights, MUSIC_LAYERS_LIGHT if light else MUSIC_LAYERS)
			for land in 9:
				_want(out, S.land_file(land, "music"), music * cos(far * PI * 0.5) * sqrt(tunes[land]))
	return out


func _want(out: Dictionary, path: String, level: float) -> void:
	if level > SILENT:
		out[path] = level


func _muted(bus: String) -> bool:
	var i := AudioServer.get_bus_index(bus)
	return i >= 0 and AudioServer.is_bus_mute(i)


func listening_weights() -> PackedFloat32Array:
	var xf := _camera_on_board()
	return S.land_weights(S.ground_point(xf.origin, -xf.basis.z.normalized()), far_share())


## 0 with the camera down at a land, 1 with the whole world in view.
func far_share() -> float:
	return smoothstep(_heights.x * 1.2, lerpf(_heights.x * 1.2, _heights.y, 0.85), _camera_on_board().origin.y)


func _camera_on_board() -> Transform3D:
	var board := rig.world.board.global_transform if rig.world else Transform3D.IDENTITY
	return board.affine_inverse() * rig.camera.global_transform


## How high the camera is over one land and over the whole world, on this
## screen's shape.
func _view_heights() -> Vector2:
	var near := 0.0
	for land in 9: # some lands are framed from higher up than others
		near = maxf(near, _height(rig.land_pose(land)))
	return Vector2(near, maxf(_height(rig.world_pose()), near * 1.5))


static func _height(pose: Dictionary) -> float:
	return (pose.target as Vector3).y + float(pose.distance) * sin(deg_to_rad(-float(pose.pitch)))


## The music's clock follows a piece that is playing, and runs on by itself
## when none is.
func _keep_time(delta: float) -> void:
	_clock = fposmod(_clock + delta, S.LOOP_SECONDS)
	for path: String in _loops:
		var p: AudioStreamPlayer = _loops[path]
		if p.bus == XoriaAudioLevels.MUSIC_BUS and p.playing:
			_clock = fposmod(p.get_playback_position(), S.LOOP_SECONDS)
			return


func _set_loop(path: String, target: float, k: float) -> void:
	var p: AudioStreamPlayer = _loops.get(path)
	if p == null:
		if target <= 0.0:
			_gain.erase(path)
			return
		p = _load_loop(path)
		if p == null:
			return # still being read; it fades in when it is ready
	var gain := lerpf(_gain[path], target, k)
	if target <= 0.0 and gain < SILENT:
		# Let go of the file too: a phone keeps only what it plays.
		p.queue_free()
		_loops.erase(path)
		_gain.erase(path)
		return
	_gain[path] = gain
	p.volume_db = linear_to_db(maxf(gain, 0.0001))
	if not p.playing:
		p.play(_clock if p.bus == XoriaAudioLevels.MUSIC_BUS else 0.0)


## A loop's player once its file is read (on a worker thread, except on the
## web, which has none), or null until then.
func _load_loop(path: String) -> AudioStreamPlayer:
	var stream: AudioStreamOggVorbis
	if OS.has_feature("web"):
		stream = load(path)
	elif not _loading.has(path):
		if ResourceLoader.load_threaded_request(path) == OK:
			_loading[path] = true
		return null
	elif ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return null
	else:
		_loading.erase(path)
		stream = ResourceLoader.load_threaded_get(path) as AudioStreamOggVorbis
	if stream == null:
		return null
	stream.loop = true
	var bus := XoriaAudioLevels.SOUND_BUS if path.ends_with("_ambient.ogg") else XoriaAudioLevels.MUSIC_BUS
	var p := _player(bus)
	p.stream = stream
	# The web would otherwise unpack a whole loop into memory.
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_loops[path] = p
	return p


## The loops playing now and their levels, by path (tests and checks).
func playing_loops() -> Dictionary:
	var out := {}
	for path: String in _loops:
		if _loops[path].playing:
			out[path] = _gain[path]
	return out


func _exit_tree() -> void:
	# A read still under way must be collected, or the engine reports a leak.
	for path: String in _loading:
		ResourceLoader.load_threaded_get(path)
	_loading.clear()
