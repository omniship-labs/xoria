extends GutTest
## Far-away friends in the lobby (issue #324): a friend reachable only through
## the relay is listed apart from friends close by, a game with them is saved
## and goes on after they come back, and invites to an away friend wait for them.

const M = preload("res://net/messages.gd")
const SAVES := ["user://test_far_a.json", "user://test_far_b.json",
	"user://test_far_games_a.json", "user://test_far_games_b.json"]

var relay: XoriaFakeRelay
var now := 0
var alex: XoriaNearbyLobby
var sam: XoriaNearbyLobby
var a: XoriaRelayTransport
var b: XoriaRelayTransport


func _clean() -> void:
	for p in SAVES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()
	now = 0
	a = _make("aaaa0001", "Alex", SAVES[0])
	b = _make("bbbb0002", "Sam", SAVES[1])
	alex = XoriaNearbyLobby.new(a, XoriaNearbyGames.load_from(SAVES[2]), "aaaa0001", "Alex")
	sam = XoriaNearbyLobby.new(b, XoriaNearbyGames.load_from(SAVES[3]), "bbbb0002", "Sam")
	alex.open()
	sam.open()


func after_each() -> void:
	_clean()


func _make(id: String, n: String, save: String) -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new(save)
	t.make_socket = relay.socket
	t.clock = func() -> int: return now
	t.advertise(id, {"name": n, "protocol": M.PROTOCOL})
	return t


func _pump(rounds := 6) -> void:
	for i in rounds:
		alex.poll()
		sam.poll()


## Sam types Alex's code and Alex taps Play: one game is on.
func _start_game() -> void:
	assert_true(sam.join_code(alex.my_code()))
	_pump()
	assert_true(alex.accept(alex.pending.keys()[0]))
	_pump()
	assert_not_null(alex.current)
	assert_not_null(sam.current)


## Whoever won the coin toss plays the first move.
func _play_first_move() -> void:
	var m: XoriaNearbyMatch = alex.current if alex.current.is_my_turn() else sam.current
	assert_true(m.play(m.board().legal_moves()[0]))


func test_a_friend_met_by_code_is_far_not_close_by_when_away() -> void:
	assert_true(alex.far_friend_list().is_empty())
	assert_true(sam.join_code(alex.my_code()))
	_pump()
	assert_true(alex.is_near(sam.player_id) or alex.can_reach(sam.player_id))
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	assert_false(alex.is_near("bbbb0002"), "Sam is no longer online")
	assert_true(alex.can_reach("bbbb0002"), "but the code with Sam still works")
	assert_eq(alex.far_friend_list(), [["bbbb0002", "Sam"]])
	assert_eq(alex.name_of("bbbb0002"), "Sam")


func test_a_stranger_cannot_be_reached() -> void:
	assert_false(alex.can_reach("cccc0003"))
	assert_false(alex.play_with("cccc0003"))


func test_a_game_waits_while_the_friend_is_away_and_goes_on_when_they_return() -> void:
	_start_game()
	_play_first_move()
	_pump()
	var played := alex.current.record.moves().size()
	assert_gt(played, 0)
	watch_signals(alex)
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	assert_false(alex.away, "moves can wait for Sam, so the board stays open")
	assert_signal_not_emitted(alex, "friend_away")
	assert_true(alex.games.has(alex.games.ids()[0]), "the game stays saved")
	now += 5000
	_pump(10)
	assert_false(alex.away, "Sam is back and the game goes on")
	assert_eq(alex.current.record.moves(), sam.current.record.moves())


func test_a_saved_game_can_be_continued_with_a_friend_who_is_away() -> void:
	_start_game()
	_play_first_move()
	_pump()
	var game_id: String = alex.current.game_id
	alex.leave_current()
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	assert_false(alex.is_near("bbbb0002"))
	assert_true(alex.open_game(game_id))
	assert_eq(alex.current.game_id, game_id, "open at once")


func _drop_sam() -> void:
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	b.room_of("aaaa0001").retry_at = 1000000
	_pump(2)


func _bring_sam_back() -> void:
	b.room_of("aaaa0001").retry_at = 0
	_pump(10)


func _side_to_move() -> XoriaNearbyLobby:
	return alex if alex.current.is_my_turn() else sam


func test_typing_the_code_of_a_running_game_goes_back_into_it() -> void:
	_start_game()
	_play_first_move()
	_pump()
	var game_id: String = sam.current.game_id
	var code := b.room_of("aaaa0001").code
	sam.leave_current()
	assert_true(sam.join_far(code))
	assert_not_null(sam.current, "no waiting on Alex")
	assert_eq(sam.current.game_id, game_id)
	_pump()
	assert_true(alex.pending.is_empty(), "Alex isn't asked about a new game")
	assert_eq(alex.current.record.moves(), sam.current.record.moves())


func test_the_same_works_after_a_restart_with_the_friend_away() -> void:
	_start_game()
	_play_first_move()
	_pump()
	var game_id: String = sam.current.game_id
	var code := b.room_of("aaaa0001").code
	(a.room_of("bbbb0002").socket as XoriaFakeRelay.Socket)._drop()
	b.close()
	b = _make("bbbb0002", "Sam", SAVES[1])
	sam = XoriaNearbyLobby.new(b, XoriaNearbyGames.load_from(SAVES[3]), "bbbb0002", "Sam")
	assert_true(sam.join_far(code))
	assert_eq(sam.current.game_id, game_id)


func test_moves_reach_a_friend_whose_board_is_closed() -> void:
	_start_game()
	if _side_to_move() == sam:
		_play_first_move()
		_pump()
	var game_id: String = sam.current.game_id
	sam.leave_current()
	watch_signals(sam)
	_play_first_move()
	_pump()
	assert_eq(sam.games.record(game_id).moves(), alex.current.record.moves())
	assert_true(sam.games.is_my_turn(game_id))
	assert_signal_emitted_with_parameters(sam, "turn_came", [game_id, "Alex"])
	assert_false(alex.games.may_have_missed(game_id), "Sam's device said it arrived")


func test_moves_wait_for_a_friend_who_is_away() -> void:
	_start_game()
	if _side_to_move() == sam:
		_play_first_move()
		_pump()
	_drop_sam()
	_play_first_move()
	assert_eq(sam.current.record.move_count(), alex.current.record.move_count() - 1)
	_bring_sam_back()
	assert_eq(sam.current.record.moves(), alex.current.record.moves())


func test_a_move_lost_on_a_dead_link_is_sent_again() -> void:
	_start_game()
	var mover := _side_to_move()
	var other: XoriaNearbyLobby = sam if mover == alex else alex
	var link: XoriaRelayTransport = a if mover == alex else b
	(link.room_of(other.player_id).socket as XoriaFakeRelay.Socket).muted = true
	_play_first_move()
	_pump()
	var game_id := mover.current.game_id
	assert_true(mover.games.may_have_missed(game_id))
	assert_ne(other.current.record.move_count(), mover.current.record.move_count())
	(link.room_of(other.player_id).socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	now += 5000
	_pump(12)
	assert_eq(other.current.record.moves(), mover.current.record.moves())
	assert_false(mover.games.may_have_missed(game_id))


func test_a_friend_who_gives_up_while_the_board_is_closed() -> void:
	_start_game()
	var game_id: String = sam.current.game_id
	sam.leave_current()
	alex.resign_current()
	_pump()
	assert_true(sam.games.has(game_id), "kept so Sam sees how it ended")
	assert_false(sam.games.ending(game_id).is_empty())
	watch_signals(sam)
	assert_true(sam.open_game(game_id))
	assert_signal_emitted(sam, "match_started")
	assert_eq(sam.current.winner, sam.current.my_mark)
	assert_false(sam.games.has(game_id), "and then it is done")


func test_a_new_code_whose_maker_is_away_asks_them_later() -> void:
	var code := alex.my_code()
	_pump()
	(a.rooms[code].socket as XoriaFakeRelay.Socket)._drop()
	a.rooms[code].retry_at = 1000000
	assert_true(sam.join_far(code))
	_pump()
	assert_not_null(sam.outgoing, "Sam is not left waiting on Joining")
	a.rooms[code].retry_at = 0
	_pump(10)
	assert_eq(alex.pending.size(), 1)
