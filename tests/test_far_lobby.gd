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
	var mover: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
	assert_true(mover.current.play(mover.current.board().legal_moves()[0]))
	_pump()
	assert_gt(alex.current.record.moves().size(), 0)
	watch_signals(alex)
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	assert_true(alex.away, "Alex sees Sam leave")
	assert_signal_emitted(alex, "friend_away")
	assert_true(alex.games.has(alex.games.ids()[0]), "the game stays saved")
	now += 5000
	_pump(10)
	assert_false(alex.away, "Sam is back and the game goes on")
	assert_eq(alex.current.record.moves(), sam.current.record.moves())


func test_a_saved_game_can_be_continued_with_a_friend_who_is_away() -> void:
	_start_game()
	var mover: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
	assert_true(mover.current.play(mover.current.board().legal_moves()[0]))
	_pump()
	var game_id: String = alex.current.game_id
	alex.leave_current()
	(b.room_of("aaaa0001").socket as XoriaFakeRelay.Socket)._drop()
	_pump(2)
	assert_false(alex.is_near("bbbb0002"))
	assert_true(alex.continue_game(game_id), "the invite goes out and waits at the relay")
	assert_not_null(alex.outgoing)
