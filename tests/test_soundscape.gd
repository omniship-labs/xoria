extends GutTest
## Sound in the game (issue #44): which land is heard where, which file each
## event plays, and the loops following the camera and the screens.

const MAIN := preload("res://game/main.tscn")
const S = preload("res://game/audio/sound_map.gd")
const G = preload("res://game/world/board_geometry.gd")
const R = preload("res://core/rules.gd")
const Scene = XoriaSoundscape.Scene
const FILES: Array[String] = ["user://test_sound.cfg", "user://test_sound_scores.json", "user://test_sound_ach.json"]


func after_each() -> void:
	for p in FILES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	XoriaAudioLevels.set_level(XoriaAudioLevels.SOUND_BUS, 0.8)
	XoriaAudioLevels.set_level(XoriaAudioLevels.MUSIC_BUS, 0.55)


func _main() -> Node:
	var m := MAIN.instantiate()
	m.ask_name = false
	m.settings_path = FILES[0]
	m.scoreboard_path = FILES[1]
	m.achievements_path = FILES[2]
	add_child_autofree(m)
	return m


func _sum(w: PackedFloat32Array) -> float:
	var total := 0.0
	for v in w:
		total += v
	return total


func test_every_file_is_there() -> void:
	for land in 9:
		for what in ["ambient", "music", "win", "tie", "lose"]:
			assert_true(ResourceLoader.exists(S.land_file(land, what)), S.land_file(land, what))
		for player in [R.CROSS, R.RING]:
			for note in "cdefgab":
				var path := S.placing_file(land, player, note)
				assert_true(ResourceLoader.exists(path), path)
	for piece in ["whole_world", "title", "menus", "win", "lose"]:
		assert_true(ResourceLoader.exists(S.music_file(piece)), piece)
	for id in XoriaAchievements.ids():
		assert_true(ResourceLoader.exists(S.achievement_file(id)), id)


func test_all_looping_music_is_the_same_length() -> void:
	var paths := [S.music_file("whole_world"), S.music_file("title"), S.music_file("menus")]
	for land in 9:
		paths.append(S.land_file(land, "music"))
	for path in paths:
		assert_almost_eq((load(path) as AudioStream).get_length(), S.LOOP_SECONDS, 0.001, path)


func test_a_land_is_alone_in_its_middle_and_blends_at_the_border() -> void:
	for land in 9:
		var w := S.land_weights(G.land_center(land), 0.0)
		assert_almost_eq(w[land], 1.0, 0.001)
		assert_almost_eq(_sum(w), 1.0, 0.001)
	var edge := S.land_weights(Vector3(-6, 0, -12), 0.0)
	assert_almost_eq(edge[0], 0.5, 0.001)
	assert_almost_eq(edge[1], 0.5, 0.001)
	assert_almost_eq(_sum(S.land_weights(Vector3(5, 0, 7), 0.4)), 1.0, 0.001)


func test_high_up_every_land_is_heard() -> void:
	var w := S.land_weights(Vector3.ZERO, 1.0)
	for land in 9:
		assert_gt(w[land], 0.05)
	var few := S.loudest(w, 4)
	assert_eq(Array(few).filter(func(v: float) -> bool: return v > 0.0).size(), 4)
	assert_gt(few[4], 0.0, "the middle land is kept")


func test_listening_point() -> void:
	var down := S.ground_point(Vector3(1, 10, 2), Vector3.DOWN)
	assert_almost_eq(down, Vector3(1, 0, 2), Vector3.ONE * 0.001)
	var level := S.ground_point(Vector3(0, 2, 0), Vector3.FORWARD)
	assert_almost_eq(level, Vector3(0, 0, -4.4), Vector3.ONE * 0.001, "a low flight hears just ahead")


func test_a_mark_plays_a_note_of_the_chord() -> void:
	var bar := S.LOOP_SECONDS / S.BARS
	assert_eq(S.note_at(0.0, 0), "c")
	assert_eq(S.note_at(bar * 1.5, 0), "f")
	assert_eq(S.note_at(bar * 14.5, 1), "f", "D minor")
	assert_eq(S.note_at(bar * 15.5, 2), "d", "G")
	assert_eq(S.note_at(bar * 16.0 + 0.01, 1), "e", "round again")


func test_achievement_sounds() -> void:
	assert_string_ends_with(S.achievement_file("humble_pie"), "achievement_humble.ogg")
	assert_string_ends_with(S.achievement_file("beat_mirrow"), "achievement_big.ogg")
	assert_string_ends_with(S.achievement_file("first_win"), "achievement_unlock.ogg")


func test_scenes_pick_the_music() -> void:
	var m := _main()
	var s: XoriaSoundscape = m.soundscape
	s.light = false
	assert_eq(m.sound_scene(), Scene.TITLE)
	var over_cove := S.land_weights(G.land_center(5), 0.0)
	var t := s.targets(Scene.PLAY, over_cove, 0.0)
	assert_eq(t.keys(), [S.land_file(5, "ambient"), S.land_file(5, "music")])
	var world := s.targets(Scene.PLAY, S.land_weights(Vector3.ZERO, 1.0), 1.0)
	assert_true(world.has(S.music_file("whole_world")))
	assert_false(world.has(S.land_file(4, "music")), "one tune for the whole world")
	assert_true(world.has(S.land_file(0, "ambient")) and world.has(S.land_file(8, "ambient")))
	assert_true(s.targets(Scene.MENUS, over_cove, 0.0).has(S.music_file("menus")))
	m.screens.show_screen(m.screens.new_game)
	assert_eq(m.sound_scene(), Scene.MENUS)
	m.start_game(0)
	assert_eq(m.sound_scene(), Scene.PLAY)
	m.open_menu()
	assert_eq(m.sound_scene(), Scene.MENUS)


func test_sliders_at_zero_play_nothing() -> void:
	var m := _main()
	m.settings.set_value("music", 0.0)
	var over := S.land_weights(G.land_center(0), 0.0)
	assert_eq(m.soundscape.targets(Scene.PLAY, over, 0.0).keys(), [S.land_file(0, "ambient")])
	m.settings.set_value("sound", 0.0)
	assert_true(m.soundscape.targets(Scene.PLAY, over, 0.0).is_empty())


func test_the_view_decides_near_or_far() -> void:
	var m := _main()
	var s: XoriaSoundscape = m.soundscape
	m.start_game(0)
	for land in 9:
		m.rig.view_land(land, true)
		s._heights = s._view_heights()
		assert_almost_eq(s.far_share(), 0.0, 0.01, "land %d is near" % land)
		assert_gt(s.listening_weights()[land], 0.7, "land %d is the one heard" % land)
	m.rig.view_world(true)
	assert_almost_eq(s.far_share(), 1.0, 0.01)


func test_title_music_plays_and_gives_way_to_the_game() -> void:
	var m := _main()
	var s: XoriaSoundscape = m.soundscape
	var title := S.music_file("title")
	await wait_until(func() -> bool: return s.playing_loops().has(title), 5.0)
	assert_true(s.playing_loops().has(title))
	m.start_game(0)
	await wait_until(func() -> bool: return not s.playing_loops().has(title), 6.0)
	assert_false(s.playing_loops().has(title), "the title's tune has faded out")
	var world := S.music_file("whole_world")
	await wait_until(func() -> bool: return s.playing_loops().has(world), 6.0)
	assert_true(s.playing_loops().has(world), "the whole world is in view")


## Plays moves on a fresh session and returns the sounds heard.
func _heard(moves: Array, computer: bool) -> PackedStringArray:
	var m := _main()
	if computer:
		m.session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	else:
		m.session.set_local()
	m.session.start(0)
	m.soundscape.played.clear()
	for mv in moves:
		assert_true(m.session.play(mv), "move %d" % mv)
	m.soundscape.advance(0.25)
	m.soundscape.advance(0.4)
	return m.soundscape.played


func test_a_mark_and_a_land_won_are_heard() -> void:
	var board := XoriaBoard.new_game()
	var moves := _moves_that_close_a_land(board)
	var heard := _heard(moves, false)
	assert_eq(heard.size(), moves.size() + 1, "one sound a mark, then the land's")
	assert_string_contains(heard[0], "_place_cross_")
	assert_string_contains(heard[1], "_place_ring_")
	assert_string_ends_with(heard[-1], "_win.ogg")


func test_a_land_lost_to_the_computer_is_a_loss() -> void:
	var board := XoriaBoard.new_game()
	var moves := _moves_that_close_a_land(board)
	var owner := R.CROSS if moves.size() % 2 == 1 else R.RING
	var heard := _heard(moves, true)
	assert_string_ends_with(heard[-1], "_win.ogg" if owner == R.CROSS else "_lose.ogg")


## The first legal moves until some land is closed.
func _moves_that_close_a_land(board: XoriaBoard) -> Array:
	var moves := []
	while Array(board.land_owner).all(func(o: int) -> bool: return o == R.NONE):
		var mv: int = board.legal_moves()[0]
		moves.append(mv)
		board = board.play(mv)
	return moves


func test_the_end_of_a_game_is_heard_and_a_new_game_hushes_it() -> void:
	var m := _main()
	m.session.set_local()
	m.session.start(0)
	while not m.session.board().is_over():
		m.session.play(m.session.board().legal_moves()[0])
	var last: String = m.soundscape.played[-1]
	if m.session.board().winner == R.TIED:
		assert_false(m.soundscape._finale.playing)
	else:
		assert_eq(last, S.music_file("win"))
		assert_true(m.soundscape._finale.playing)
	m.session.start(0)
	assert_false(m.soundscape._finale.playing)


func test_an_achievement_is_heard_as_its_toast_shows() -> void:
	var m := _main()
	m.soundscape.played.clear()
	m.screens.toast.push("humble_pie")
	m.screens.toast.push("first_win")
	assert_eq(Array(m.soundscape.played), [S.achievement_file("humble_pie")], "the second waits its turn")
