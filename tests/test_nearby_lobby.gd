extends GutTest
## The A friend nearby lobby (issue #159): friends show up by name, tapping one
## sends an invite the friend accepts or puts off, several games wait at once,
## and a friend walking away mid-game leaves it saved until they're back.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")
const PATHS := ["user://test_lobby_a.json", "user://test_lobby_b.json", "user://test_lobby_c.json"]

var air: XoriaFakeTransport.Air
var ta: XoriaFakeTransport
var tb: XoriaFakeTransport
var alex: XoriaNearbyLobby
var sam: XoriaNearbyLobby


func _clean() -> void:
	for p in PATHS:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	air = XoriaFakeTransport.Air.new()
	ta = XoriaFakeTransport.new(air)
	tb = XoriaFakeTransport.new(air)
	# Alex's id sorts first, so Alex picks games up after a drop.
	alex = XoriaNearbyLobby.new(ta, XoriaNearbyGames.load_from(PATHS[0]), "aaaa0001", "Alex")
	sam = XoriaNearbyLobby.new(tb, XoriaNearbyGames.load_from(PATHS[1]), "bbbb0002", "Sam")
	alex.open()
	sam.open()
	pump()


func after_each() -> void:
	_clean()


func pump() -> void:
	for i in 4:
		alex.poll()
		sam.poll()


## Alex taps Sam, Sam taps Play. Returns the game id.
func start_game() -> String:
	assert_true(alex.play_with("bbbb0002"))
	pump()
	assert_eq(sam.pending.size(), 1)
	var game_id: String = sam.pending.keys()[0]
	assert_true(sam.accept(game_id))
	pump()
	return game_id


func play_a_few(n: int) -> void:
	for i in n:
		var side: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
		var legal := side.current.board().legal_moves()
		side.current.play(legal[0])
		pump()


func test_friends_show_up_by_name() -> void:
	assert_eq(alex.friend_list(), [["bbbb0002", "Sam"]])
	assert_eq(sam.friend_list(), [["aaaa0001", "Alex"]])


func test_a_renamed_friend_shows_the_new_name() -> void:
	sam.set_player_name("Sammy")
	pump()
	assert_eq(alex.name_of("bbbb0002"), "Sammy")


func test_tap_a_friend_they_tap_play_and_the_game_is_on() -> void:
	watch_signals(sam)
	watch_signals(alex)
	alex.play_with("bbbb0002")
	pump()
	assert_signal_emitted(sam, "invited")
	assert_eq(get_signal_parameters(sam, "invited")[1], "Alex", "the banner names Alex")
	sam.accept(sam.pending.keys()[0])
	pump()
	assert_signal_emitted(alex, "match_started")
	assert_signal_emitted(sam, "match_started")
	assert_not_null(alex.current)
	assert_eq(alex.current.game_id, sam.current.game_id)
	assert_ne(alex.current.my_mark, sam.current.my_mark)
	assert_false(alex.current.record.toggles["swap_rule"], "no swap rule over the link")


func test_later_tells_the_friend() -> void:
	watch_signals(alex)
	alex.play_with("bbbb0002")
	pump()
	sam.later(sam.pending.keys()[0])
	pump()
	assert_signal_emitted_with_parameters(alex, "declined", ["Sam"])
	assert_null(alex.current)
	assert_null(alex.outgoing)


func test_moves_are_saved_as_they_are_played() -> void:
	var game_id := start_game()
	play_a_few(3)
	var saved := XoriaNearbyGames.load_from(PATHS[1])
	assert_eq(saved.record(game_id).moves(), alex.current.record.moves())
	assert_eq(saved.friend_name(game_id), "Alex")


func test_friend_walks_away_then_comes_back_and_the_game_goes_on() -> void:
	var game_id := start_game()
	play_a_few(2)
	var moves := alex.current.record.moves()
	watch_signals(alex)
	watch_signals(sam)
	tb.set_reachable(false)
	pump()
	assert_signal_emitted_with_parameters(alex, "friend_away", [game_id])
	assert_true(alex.away)
	assert_eq(alex.games.record(game_id).moves(), moves, "saved when Sam went away")
	tb.set_reachable(true)
	ta.set_reachable(true)
	pump()
	pump()
	assert_signal_emitted_with_parameters(alex, "friend_back", [game_id])
	assert_signal_emitted_with_parameters(sam, "friend_back", [game_id])
	assert_false(alex.away)
	assert_eq(alex.current.record.moves(), moves)
	assert_eq(sam.current.record.moves(), moves)
	play_a_few(2)
	assert_eq(sam.current.record.moves(), alex.current.record.moves(), "still in step")


func test_play_something_else_then_continue_later() -> void:
	var game_id := start_game()
	play_a_few(2)
	tb.set_reachable(false)
	pump()
	alex.leave_current()
	assert_null(alex.current)
	assert_true(alex.games.has(game_id), "the game waits in Your games")
	assert_false(alex.open_game(game_id), "Sam is still away")
	tb.set_reachable(true)
	pump()
	sam.leave_current()
	assert_true(alex.open_game(game_id))
	assert_eq(alex.current.game_id, game_id, "open at once, nobody is asked")
	pump()
	assert_false(sam.pending.has(game_id))
	assert_true(sam.open_game(game_id))
	pump()
	assert_eq(alex.current.game_id, game_id)
	assert_eq(sam.current.record.moves(), alex.current.record.moves())


func test_several_games_wait_at_once() -> void:
	var tc := XoriaFakeTransport.new(air)
	var jo := XoriaNearbyLobby.new(tc, XoriaNearbyGames.load_from(PATHS[2]), "cccc0003", "Jo")
	jo.open()
	var first := start_game()
	play_a_few(1)
	alex.leave_current()
	alex.play_with("cccc0003")
	for i in 4:
		alex.poll()
		jo.poll()
	jo.accept(jo.pending.keys()[0])
	for i in 4:
		alex.poll()
		jo.poll()
	assert_eq(alex.current.friend_id, "cccc0003")
	assert_eq(alex.games.size(), 2)
	assert_true(alex.games.has(first))


func test_an_invite_goes_away_when_the_friend_does() -> void:
	watch_signals(sam)
	alex.play_with("bbbb0002")
	pump()
	ta.set_reachable(false)
	pump()
	assert_signal_emitted(sam, "invite_withdrawn")
	assert_eq(sam.pending.size(), 0)


func test_a_finished_game_leaves_the_list() -> void:
	var game_id := start_game()
	alex.resign_current()
	pump()
	assert_false(alex.games.has(game_id))
	assert_false(sam.games.has(game_id))
