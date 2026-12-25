extends GutTest
## Achievements and stats (issue #330): every achievement's rule, win rates by
## kind of opponent, leaderboard scores, saving and loading.

const PATH := "user://test_achievements.json"
const R = preload("res://core/rules.gd")
const A = preload("res://core/achievements.gd")
const L := XoriaComputerLevels.Level

const FRIEND_1 := "aaaa0000aaaa0000"


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_all() -> void:
	before_each()


func _fresh() -> XoriaAchievements:
	return XoriaAchievements.load_from(PATH)


## A finished board: winner (CROSS, RING or TIED), the lands each side won,
## and how many moves were played.
func _over(winner: int, cross_lands: Array = [], ring_lands: Array = [], n_moves: int = 40) -> XoriaBoard:
	var b := XoriaBoard.new_game()
	for land in cross_lands:
		b.land_owner[land] = R.CROSS
	for land in ring_lands:
		b.land_owner[land] = R.RING
	b.winner = winner
	b.moves.resize(n_moves)
	return b


func _win(lands: Array = [0, 4, 8], lost: Array = [1], n: int = 40) -> XoriaBoard:
	return _over(R.CROSS, lands, lost, n)


func _loss() -> XoriaBoard:
	return _over(R.RING, [1], [0, 4, 8])


func _cpu(level: int) -> String:
	return XoriaScoreboard.computer_key(level)


func test_the_list_has_unique_ids_and_humble_pie_is_hidden() -> void:
	var seen := {}
	for a in A.LIST:
		assert_false(seen.has(a.id), a.id)
		seen[a.id] = true
		assert_false(str(a.title).is_empty(), a.id)
		assert_false(str(a.text).is_empty(), a.id)
	assert_true(A.info("humble_pie").hidden)
	assert_eq(A.LIST.filter(func(a: Dictionary) -> bool: return a.hidden).size(), 1,
		"only the joke one is hidden")


func test_first_win_comes_from_any_win_once() -> void:
	var a := _fresh()
	watch_signals(a)
	assert_eq(a.record_game(XoriaScoreboard.LOCAL, _loss(), R.CROSS), PackedStringArray())
	var got := a.record_game(XoriaScoreboard.LOCAL, _win(), R.CROSS)
	assert_true("first_win" in got)
	assert_signal_emitted_with_parameters(a, "unlocked", ["first_win"])
	assert_false("first_win" in a.record_game(XoriaScoreboard.LOCAL, _win(), R.CROSS),
		"earned once, ever")


func test_my_mark_decides_who_won() -> void:
	var a := _fresh()
	a.record_game(XoriaScoreboard.LOCAL, _win(), R.RING)
	assert_false(a.is_earned("first_win"), "cross won, I was ring")
	assert_eq(a.stat(A.LOCAL).losses, 1)


func test_each_computer_level_and_mirrow_have_their_own() -> void:
	var a := _fresh()
	var want := {L.BEGINNER: "beat_beginner", L.CASUAL: "beat_casual", L.STRONG: "beat_strong",
		L.EXPERT: "beat_expert", L.MIRROW: "beat_mirrow"}
	for lv in want:
		var got := a.record_game(_cpu(lv), _win(), R.CROSS)
		assert_true(want[lv] in got, want[lv])
		for other in want.values():
			if other != want[lv]:
				assert_false(other in got, "%s not from %s" % [other, want[lv]])


func test_losing_a_level_earns_nothing_but_humble_pie_on_beginner() -> void:
	var a := _fresh()
	assert_eq(a.record_game(_cpu(L.EXPERT), _loss(), R.CROSS), PackedStringArray())
	assert_eq(a.record_game(_cpu(L.BEGINNER), _loss(), R.CROSS), PackedStringArray(["humble_pie"]))
	assert_false(a.is_earned("beat_beginner"))


func test_win_online_counts_any_online_friend_game() -> void:
	var a := _fresh()
	var k := XoriaScoreboard.friend_key(FRIEND_1)
	assert_true("win_online" in a.record_game(k, _win(), R.CROSS, false), "on the same network counts")
	DirAccess.remove_absolute(PATH)
	assert_true("win_online" in _fresh().record_game(k, _win(), R.CROSS, true), "and over the internet")
	assert_false("win_online" in _fresh().record_game(_cpu(L.CASUAL), _win(), R.CROSS, true),
		"online only means something for friends")


func test_every_land_adds_up_across_games_even_lost_ones() -> void:
	var a := _fresh()
	a.record_game(XoriaScoreboard.LOCAL, _over(R.RING, [0, 1, 2], [3, 4, 5]), R.CROSS)
	assert_eq(a.progress("every_land"), 3)
	a.record_game(XoriaScoreboard.LOCAL, _over(R.CROSS, [3, 4, 5], [0]), R.CROSS)
	assert_false(a.is_earned("every_land"))
	var got := a.record_game(XoriaScoreboard.LOCAL, _over(R.RING, [0], [6, 7, 8]), R.RING)
	assert_eq(a.progress("every_land"), 9, "lands won as ring count too")
	assert_true("every_land" in got)


func test_clean_sweep_is_a_win_without_losing_a_land() -> void:
	var a := _fresh()
	assert_false("clean_sweep" in a.record_game(XoriaScoreboard.LOCAL, _win([0, 4, 8], [2]), R.CROSS))
	assert_true("clean_sweep" in a.record_game(XoriaScoreboard.LOCAL, _win([0, 4, 8], []), R.CROSS))
	var b := _fresh()
	b.path = "user://test_achievements_b.json"
	assert_false("clean_sweep" in b.record_game(XoriaScoreboard.LOCAL, _over(R.TIED), R.CROSS),
		"a tie with no lands lost is not a win")
	DirAccess.remove_absolute(b.path)


func test_full_tie() -> void:
	var a := _fresh()
	assert_eq(a.record_game(XoriaScoreboard.LOCAL, _over(R.TIED, [0, 1], [2, 3]), R.CROSS),
		PackedStringArray(["full_tie"]))
	assert_eq(a.stat(A.LOCAL).ties, 1)


func test_tie_with_expert() -> void:
	var a := _fresh()
	assert_eq(a.record_game("computer:casual", _over(R.TIED), R.CROSS), PackedStringArray(["no_land", "full_tie"]))
	assert_eq(a.record_game("computer:expert", _over(R.TIED), R.CROSS), PackedStringArray(["tie_expert"]))


func test_weekly_wins_restart_with_the_week() -> void:
	var a := _fresh()
	a.fake_now = A.WEEK_START + 3600
	a.record_game("friend:aaaa0000aaaa0000", _win(), R.CROSS, true)
	a.record_game("friend:aaaa0000aaaa0000", _win(), R.CROSS, true)
	a.record_game("computer:expert", _win(), R.CROSS)
	var s := a.leaderboard_scores()
	assert_eq(s["online_wins.weekly"], 2)
	assert_eq(s["wins_expert.weekly"], 1)
	assert_eq(s.online_wins, 2, "the all-time board keeps counting")
	a.fake_now = A.WEEK_START + A.WEEK_SECONDS - 1
	assert_eq(a.leaderboard_scores()["online_wins.weekly"], 2, "same week until the boundary")
	a.fake_now = A.WEEK_START + A.WEEK_SECONDS
	assert_false(a.leaderboard_scores().has("online_wins.weekly"), "a new week starts empty")
	a.record_game("friend:aaaa0000aaaa0000", _win(), R.CROSS, true)
	assert_eq(a.leaderboard_scores()["online_wins.weekly"], 1)
	assert_eq(a.leaderboard_scores().online_wins, 3)


func test_weekly_wins_are_saved() -> void:
	var a := _fresh()
	a.fake_now = A.WEEK_START + 10
	a.record_game("friend:aaaa0000aaaa0000", _win(), R.CROSS, true)
	var b := _fresh()
	b.fake_now = A.WEEK_START + 20
	assert_eq(b.leaderboard_scores()["online_wins.weekly"], 1)


func test_all_lands_and_no_land() -> void:
	var a := _fresh()
	var all := range(9)
	assert_true("all_lands" in a.record_game(XoriaScoreboard.LOCAL, _over(R.CROSS, all), R.CROSS))
	var b := _fresh()
	b.path = "user://test_achievements_b.json"
	var got := b.record_game(XoriaScoreboard.LOCAL, _over(R.RING, [], [0, 1, 2]), R.CROSS)
	assert_true("no_land" in got)
	assert_false("all_lands" in got)
	DirAccess.remove_absolute(b.path)


func test_ten_different_friends_close_by_or_far() -> void:
	var a := _fresh()
	for i in 9:
		var k := XoriaScoreboard.friend_key("%016d" % i)
		a.record_game(k, _loss(), R.CROSS, i % 2 == 0)
		a.record_game(k, _loss(), R.CROSS)
	assert_eq(a.progress("ten_friends"), 9, "the same friend twice counts once")
	assert_false(a.is_earned("ten_friends"))
	a.record_game(XoriaScoreboard.LOCAL, _loss(), R.CROSS)
	assert_false(a.is_earned("ten_friends"), "two people on this device are not a friend")
	assert_true("ten_friends" in a.record_game(XoriaScoreboard.friend_key("x9"), _loss(), R.CROSS))


func test_win_rates_by_kind_of_opponent() -> void:
	var a := _fresh()
	assert_eq(a.win_rate(A.ONLINE), -1.0, "no games yet")
	var k := XoriaScoreboard.friend_key(FRIEND_1)
	a.record_game(k, _win(), R.CROSS, true)
	a.record_game(k, _loss(), R.CROSS, true)
	a.record_game(k, _over(R.TIED), R.CROSS, true)
	a.record_game(k, _win(), R.CROSS, false)
	assert_almost_eq(a.win_rate(A.ONLINE), 1.0 / 3.0, 0.0001, "a tie is a game not won")
	assert_eq(a.win_rate(A.NEARBY), 1.0)
	assert_eq(a.stat(A.FRIENDS), {"wins": 2, "losses": 1, "ties": 1})
	assert_eq(a.games_against(A.FRIENDS), 4)
	a.record_game(_cpu(L.STRONG), _win(), R.CROSS)
	assert_eq(a.win_rate("strong"), 1.0)
	assert_eq(a.win_rate("expert"), -1.0)


func test_leaderboards_wait_for_ten_games_and_keep_fewest_moves() -> void:
	var a := _fresh()
	var k := XoriaScoreboard.friend_key(FRIEND_1)
	for i in 9:
		a.record_game(k, _win() if i < 6 else _loss(), R.CROSS, true)
	var s := a.leaderboard_scores()
	assert_eq(s.online_wins, 6)
	assert_false(s.has("online_win_rate"), "9 games is not enough yet")
	a.record_game(k, _loss(), R.CROSS, true)
	assert_almost_eq(float(a.leaderboard_scores().online_win_rate), 0.6, 0.0001)
	assert_false(s.has("fewest_moves_expert"))
	a.record_game(_cpu(L.EXPERT), _win([0, 4, 8], [], 45), R.CROSS)
	a.record_game(_cpu(L.EXPERT), _win([0, 4, 8], [], 31), R.CROSS)
	a.record_game(_cpu(L.EXPERT), _win([0, 4, 8], [], 50), R.CROSS)
	a.record_game(_cpu(L.EXPERT), _loss(), R.CROSS)
	assert_eq(a.leaderboard_scores().fewest_moves_expert, 31)
	assert_false(a.leaderboard_scores().has("fewest_moves_casual"))
	for i in 10:
		a.record_game(_cpu(L.CASUAL), _win(), R.CROSS)
	assert_eq(a.leaderboard_scores().win_rate_casual, 1.0)


func test_unfinished_games_and_unknown_opponents_count_for_nothing() -> void:
	var a := _fresh()
	assert_eq(a.record_game(XoriaScoreboard.LOCAL, XoriaBoard.new_game(), R.CROSS), PackedStringArray())
	assert_eq(a.record_game("", _win(), R.CROSS), PackedStringArray())
	assert_eq(a.record_game("computer:nobody", _win(), R.CROSS), PackedStringArray())
	assert_eq(a.record_game(XoriaScoreboard.LOCAL, null, R.CROSS), PackedStringArray())
	assert_eq(a.earned.size(), 0)
	assert_eq(a.stats.size(), 0)
	assert_false(FileAccess.file_exists(PATH), "nothing to save")


func test_a_real_game_played_to_the_end() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b := XoriaBoard.new_game()
	while not b.is_over():
		var legal := b.legal_moves()
		b = b.play(legal[rng.randi_range(0, legal.size() - 1)])
	var a := _fresh()
	a.record_game(_cpu(L.CASUAL), b, R.CROSS)
	assert_eq(a.games_against("casual"), 1)
	assert_eq(a.lands_won, b.lands_won_by(R.CROSS))


func test_everything_survives_a_restart() -> void:
	var a := _fresh()
	a.record_game(XoriaScoreboard.friend_key(FRIEND_1), _win([0, 1, 2], []), R.CROSS, true)
	a.record_game(_cpu(L.EXPERT), _win([3], [], 33), R.CROSS)
	a.record_game(_cpu(L.BEGINNER), _loss(), R.CROSS)
	var again := _fresh()
	assert_eq(again.earned, a.earned)
	assert_eq(again.stats, a.stats)
	assert_eq(again.lands_won, a.lands_won)
	assert_eq(again.friends.keys(), [FRIEND_1])
	assert_eq(again.fewest_moves, {"expert": 33})
	assert_true(again.is_earned("humble_pie"))
	assert_false("humble_pie" in again.record_game(_cpu(L.BEGINNER), _loss(), R.CROSS),
		"not earned twice after a restart")


func test_a_broken_file_gives_a_fresh_start() -> void:
	for text in ["not json", "[]", "{\"format\":\"other\",\"version\":1}",
			"{\"format\":\"xoria-achievements\",\"version\":99}"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var a := _fresh()
		assert_eq(a.earned.size() + a.stats.size() + a.friends.size(), 0, text)


func test_bad_entries_are_left_out_and_numbers_kept_sane() -> void:
	var data := {"format": "xoria-achievements", "version": 1,
		"earned": {"first_win": 1797000000, "made_up": 1, "beat_casual": "soon"},
		"stats": {"online": {"wins": 3, "losses": -2, "ties": "x"}, "aliens": {"wins": 9}, "local": 5},
		"lands_won": 0xFFFF, "friends": ["abc", "", 7],
		"fewest_moves": {"expert": 30, "nobody": 2, "casual": -1}}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	var a := _fresh()
	assert_eq(a.earned.keys(), ["first_win"])
	assert_eq(a.stats, {"online": {"wins": 3, "losses": 0, "ties": 0}})
	assert_eq(a.lands_won, 0x1FF)
	assert_eq(a.friends.keys(), ["abc"])
	assert_eq(a.fewest_moves, {"expert": 30})


func test_walks_count_once_each_and_are_kept() -> void:
	var a := _fresh()
	watch_signals(a)
	a.add_walk("lands", 3)
	a.add_walk("lands", 3)
	assert_signal_emit_count(a, "changed", 1, "only what is new is saved and told")
	assert_eq(a.progress("wanderer"), 1)
	for land in 9:
		assert_false(a.is_earned("wanderer"))
		a.add_walk("lands", land)
	assert_signal_emitted_with_parameters(a, "unlocked", ["wanderer"])
	a.earn("first_steps")
	a.earn("first_steps")
	assert_signal_emit_count(a, "unlocked", 2)
	a.add_walk("lands", 9)
	a.add_walk("moons", 0)
	a.earn("made_up")
	assert_signal_emit_count(a, "unlocked", 2)
	var again := _fresh()
	assert_true(again.is_earned("wanderer") and again.is_earned("first_steps"))
	assert_eq(again.walks, a.walks)


func test_swimming_counts_the_lands_with_water() -> void:
	var a := _fresh()
	for land in A.SWIM_LANDS:
		assert_false(a.is_earned("swim_lands"))
		a.add_walk("swum", land)
	assert_true(a.is_earned("swim_lands"))


func test_the_edge_counts_in_eighths() -> void:
	var a := _fresh()
	for i in 4:
		a.add_walk("rim", i)
	assert_eq(a.progress("round_rim"), 0)
	a.add_walk("rim", 4)
	assert_eq(a.progress("round_rim"), 1)
	for i in A.WALK_SETS.rim:
		a.add_walk("rim", i)
	assert_true(a.is_earned("round_rim"))
	assert_eq(_fresh().progress("round_rim"), 8, "all of it is there after a restart")


func test_a_broken_walk_is_left_out() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": "xoria-achievements", "version": 1,
		"walks": {"lands": 0xFFFF, "trees": "all", "moons": 3}}))
	f.close()
	assert_eq(_fresh().walks, {"lands": 0x1FF})
