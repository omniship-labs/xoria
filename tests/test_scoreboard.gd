extends GutTest
## The scoreboard's data (issue #150): tallies per opponent, streaks, the order
## a list shows them in, saving and loading, and Reset.

const PATH := "user://test_scoreboard.json"
const O := XoriaScoreboard.Outcome
const L := XoriaComputerLevels.Level


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_all() -> void:
	before_each()


func _board() -> XoriaScoreboard:
	return XoriaScoreboard.load_from(PATH)


func test_starts_empty() -> void:
	var s := _board()
	assert_false(s.has_games())
	assert_eq(s.entries().size(), 0)
	var t := s.tally(XoriaScoreboard.LOCAL)
	assert_eq([t.wins, t.losses, t.ties], [0, 0, 0])


func test_counts_wins_losses_and_draws_per_opponent() -> void:
	var s := _board()
	var casual := XoriaScoreboard.computer_key(L.CASUAL)
	s.record(casual, "Casual", O.WIN)
	s.record(casual, "Casual", O.WIN)
	s.record(casual, "Casual", O.LOSS)
	s.record(casual, "Casual", O.TIE)
	s.record(XoriaScoreboard.computer_key(L.EXPERT), "Expert", O.LOSS)
	var t := s.tally(casual)
	assert_eq([t.wins, t.losses, t.ties], [2, 1, 1])
	var e := s.tally(XoriaScoreboard.computer_key(L.EXPERT))
	assert_eq([e.wins, e.losses, e.ties], [0, 1, 0], "each level keeps its own tally")
	assert_eq(s.games, 5)


func test_streak_is_wins_in_a_row_and_best_is_kept() -> void:
	var s := _board()
	var k := XoriaScoreboard.computer_key(L.STRONG)
	for o in [O.WIN, O.WIN, O.WIN, O.TIE, O.WIN, O.LOSS, O.WIN]:
		s.record(k, "Strong", o)
	var t := s.tally(k)
	assert_eq(t.streak, 1)
	assert_eq(t.best, 3, "a draw or a loss ends a run, the best run stays")


func test_record_saves_and_load_brings_it_back() -> void:
	var s := _board()
	watch_signals(s)
	s.record(XoriaScoreboard.LOCAL, "Player 1 and Player 2", O.WIN)
	assert_signal_emitted(s, "changed")
	s.record(XoriaScoreboard.friend_key("0123abcd0123abcd"), "Misty Fern", O.TIE)
	var again := _board()
	assert_eq(again.tally(XoriaScoreboard.LOCAL).wins, 1)
	var f := again.tally(XoriaScoreboard.friend_key("0123abcd0123abcd"))
	assert_eq([f.name, f.ties], ["Misty Fern", 1])
	assert_eq(again.games, 2)


func test_saved_level_names_give_way_to_the_names_now() -> void:
	var s := _board()
	s.record(XoriaScoreboard.computer_key(L.CASUAL), "Casual", O.WIN)
	s.record(XoriaScoreboard.computer_key(L.STRONG), "Strong", O.TIE)
	var names := []
	for e in _board().entries():
		names.append(e.name)
	assert_eq(names, ["Mist", "Nimbus"])


func test_list_order_levels_then_this_device_then_recent_friends() -> void:
	var s := _board()
	s.record(XoriaScoreboard.friend_key("aaaa0000aaaa0000"), "Sunny Cloud", O.WIN)
	s.record(XoriaScoreboard.computer_key(L.MIRROW), "Mirrow", O.LOSS)
	s.record(XoriaScoreboard.LOCAL, "Player 1 and Player 2", O.TIE)
	s.record(XoriaScoreboard.friend_key("bbbb1111bbbb1111"), "Rosy Kite", O.WIN)
	s.record(XoriaScoreboard.computer_key(L.BEGINNER), "Beginner", O.WIN)
	var keys := []
	for e in s.entries():
		keys.append(e.key)
	assert_eq(keys, ["computer:beginner", "computer:mirrow", "local",
		"friend:bbbb1111bbbb1111", "friend:aaaa0000aaaa0000"])


func test_a_friend_keeps_their_latest_name() -> void:
	var s := _board()
	var k := XoriaScoreboard.friend_key("cccc2222cccc2222")
	s.record(k, "Misty Fern", O.WIN)
	s.record(k, "Fern", O.LOSS)
	var t := s.tally(k)
	assert_eq([t.name, t.wins, t.losses], ["Fern", 1, 1])


func test_reset_clears_everything_and_deletes_the_file() -> void:
	var s := _board()
	s.record(XoriaScoreboard.LOCAL, "Player 1 and Player 2", O.WIN)
	assert_true(FileAccess.file_exists(PATH))
	s.reset()
	assert_false(s.has_games())
	assert_eq(s.games, 0)
	assert_false(FileAccess.file_exists(PATH), "nothing left on the device")
	assert_false(_board().has_games())


func test_a_broken_file_gives_an_empty_scoreboard() -> void:
	for text in ["not json", "[]", "{\"format\":\"other\",\"version\":1}",
			"{\"format\":\"xoria-scoreboard\",\"version\":99,\"tallies\":{}}"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		assert_false(_board().has_games(), text)


func test_bad_tallies_are_left_out_and_numbers_kept_sane() -> void:
	var data := {"format": "xoria-scoreboard", "version": 1, "games": 3, "tallies": {
		"local": {"name": "Player 1 and Player 2", "wins": 2, "losses": -4, "ties": "x", "streak": 5, "best": 1},
		"computer:nobody": {"name": "?", "wins": 1},
		"friend:": {"name": "?", "wins": 1},
		"computer:expert": "nonsense",
	}}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	var s := _board()
	assert_eq(s.tallies.keys(), ["local"])
	var t := s.tally("local")
	assert_eq([t.wins, t.losses, t.ties, t.streak, t.best], [2, 0, 0, 5, 5])


func test_unknown_level_has_no_key() -> void:
	assert_eq(XoriaScoreboard.computer_key(-1), "")
	assert_eq(XoriaScoreboard.computer_key(99), "")
	var s := _board()
	s.record("", "nobody", O.WIN)
	assert_false(s.has_games())
