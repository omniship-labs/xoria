extends GutTest
## Mirrow (issue #40): profile counts, learning curve, and picking up a
## scripted habit within 5 games.

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")
const Habits = preload("res://tests/ai/habit_player.gd")
const SAVE := "user://test_mirrow_profile.json"


func after_each() -> void:
	XoriaMirrowProfile.forget(SAVE)


func record_of(board: XoriaBoard) -> XoriaRecord:
	var rec := XoriaRecord.new_game()
	for mv in board.moves:
		rec.play(mv)
	return rec


## Plays games of Mirrow against the habit player, swapping sides, learning
## from each. Returns the profile.
func learn_games(games: int, playouts: int = 300) -> XoriaMirrowProfile:
	var profile := XoriaMirrowProfile.new()
	for g in games:
		var mirrow := XoriaMirrow.new(g, profile)
		mirrow.work_limit = playouts
		var habits := Habits.new(100 + g)
		var player_side := R.CROSS if g % 2 == 0 else R.RING
		var board := Match.play_game(habits, mirrow, 100000) if player_side == R.CROSS \
			else Match.play_game(mirrow, habits, 100000)
		assert_true(profile.learn(record_of(board), player_side))
	return profile


func test_picks_up_a_scripted_habit_within_5_games() -> void:
	var profile := learn_games(5)
	assert_eq(profile.games_learned, 5)
	assert_eq(profile.stage(), "learning")
	var start := XoriaAIState.from_board(XoriaBoard.new_game())
	assert_eq(profile.usual_reply(start), 40, "the opening habit")
	assert_eq(profile.first_moves.get(40, 0), 3, "opened in the centre in all 3 games as cross")
	if not profile.free_lands.is_empty():
		assert_eq(profile.favourite_free_land(), 0, "land 0 when free")


func test_the_search_plays_against_the_habit() -> void:
	var profile := learn_games(5)
	# Mirrow as cross on the empty board: in its search, ring answers the
	# centre opening with the usual reply.
	var mirrow := XoriaMirrow.new(1, profile)
	mirrow.work_limit = 2000
	mirrow.think(XoriaBoard.new_game(), 1)
	assert_gt(mirrow.habits_used, 0, "the usual reply is used in the search")
	var fresh := XoriaMirrow.new(1)
	fresh.work_limit = 2000
	fresh.think(XoriaBoard.new_game(), 1)
	assert_eq(fresh.habits_used, 0, "a new profile expects nothing")


func test_blend_and_budget_grow_as_it_learns() -> void:
	var p := XoriaMirrowProfile.new()
	assert_eq(p.stage(), "new")
	assert_eq(p.blend(), 0.0, "never assumes a habit with a new profile")
	assert_eq(p.budget_ms(), XoriaMirrowProfile.NEW_BUDGET_MS)
	p.games_learned = 5
	assert_almost_eq(p.blend(), 0.35, 0.001)
	assert_eq(p.budget_ms(), 1000)
	p.games_learned = 10
	assert_eq(p.stage(), "settled")
	assert_almost_eq(p.blend(), 0.7, 0.001, "7 times in 10 once settled")
	assert_eq(p.budget_ms(), XoriaMirrowProfile.SETTLED_BUDGET_MS)
	p.games_learned = 40
	assert_almost_eq(p.blend(), 0.7, 0.001)


func test_keeps_games_close() -> void:
	var p := XoriaMirrowProfile.new()
	p.games_learned = 10
	for i in 10:
		p.recent_results.append(1)
	assert_eq(p.budget_ms(), 1875, "thinks longer when the player wins often")
	p.recent_results.clear()
	for i in 10:
		p.recent_results.append(-1)
	assert_eq(p.budget_ms(), 1125, "thinks less when the player loses often")


func test_an_unfinished_game_is_not_learned() -> void:
	var p := XoriaMirrowProfile.new()
	var rec := XoriaRecord.new_game()
	rec.play(40)
	rec.play(36)
	assert_false(p.learn(rec, R.CROSS))
	assert_eq(p.games_learned, 0)
	assert_true(p.replies.is_empty())


func test_learns_only_the_players_moves() -> void:
	var board := Match.play_game(Habits.new(1), XoriaBeginner.new(2))
	var p := XoriaMirrowProfile.new()
	p.learn(record_of(board), R.CROSS)
	var counted := 0
	for h in p.replies:
		for mv in p.replies[h]:
			counted += p.replies[h][mv]
	assert_eq(counted, (board.moves.size() + 1) / 2, "one count per cross move")


func test_records_results_most_recent_ten() -> void:
	var p := XoriaMirrowProfile.new()
	for g in 12:
		var board := Match.play_game(Habits.new(g), XoriaBeginner.new(50 + g))
		p.learn(record_of(board), R.CROSS)
	assert_eq(p.games_learned, 12)
	assert_eq(p.recent_results.size(), 10)


func test_save_load_and_forget() -> void:
	var p := learn_games(3, 100)
	assert_eq(p.save(SAVE), OK)
	var loaded := XoriaMirrowProfile.load_from(SAVE)
	assert_eq(loaded.games_learned, 3)
	assert_eq(loaded.first_moves, p.first_moves)
	assert_eq(loaded.free_lands, p.free_lands)
	assert_eq(loaded.replies.size(), p.replies.size())
	assert_eq(loaded.recent_results, p.recent_results)
	var start := XoriaAIState.from_board(XoriaBoard.new_game())
	assert_eq(loaded.usual_reply(start), 40)
	XoriaMirrowProfile.forget(SAVE)
	assert_false(FileAccess.file_exists(SAVE))
	assert_eq(XoriaMirrowProfile.load_from(SAVE).games_learned, 0, "forgotten: a new profile")


func test_broken_file_gives_a_new_profile() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	assert_eq(XoriaMirrowProfile.load_from(SAVE).games_learned, 0)


func test_usual_reply_must_be_legal() -> void:
	var p := XoriaMirrowProfile.new()
	var start := XoriaAIState.from_board(XoriaBoard.new_game())
	p.replies[XoriaMirrowProfile.position_hash(start)] = {40: 3}
	assert_eq(p.usual_reply(start), 40)
	var other := XoriaAIState.from_board(XoriaBoard.new_game().play(40))
	assert_eq(p.usual_reply(other), -1, "nothing seen in this position")


func test_made_by_the_levels_list_with_its_budget() -> void:
	var profile := XoriaMirrowProfile.new()
	var m := XoriaComputerLevels.make(XoriaComputerLevels.Level.MIRROW, 3, profile)
	assert_true(m is XoriaMirrow)
	assert_eq((m as XoriaMirrow).profile, profile)
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.MIRROW, false, profile), 500)
	profile.games_learned = 10
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.MIRROW, false, profile), 1500)
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.MIRROW, true, profile), 1000)


func test_plays_legal_games_and_beats_beginner() -> void:
	var r := Match.play_match(
		func(s): var m := XoriaMirrow.new(s); m.work_limit = 1500; return m,
		func(s): return XoriaBeginner.new(s), 6, 400, 100000)
	assert_gt(r.a, r.b * 2)
