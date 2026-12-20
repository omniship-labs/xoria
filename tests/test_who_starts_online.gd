extends GutTest
## Who starts with a friend online: New game's choice goes with the games
## this player asks for, and a friend who opens this player's code starts the
## game the way this player chose. With no choice a coin decides, as before.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")
const SAVES := ["user://test_who_starts_a.json", "user://test_who_starts_b.json",
	"user://test_who_starts_games_a.json", "user://test_who_starts_games_b.json"]

var relay: XoriaFakeRelay


func _clean() -> void:
	for p in SAVES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	relay = XoriaFakeRelay.new()


func after_each() -> void:
	_clean()


func _relay(save: String) -> XoriaRelayTransport:
	var t := XoriaRelayTransport.new(save)
	t.make_socket = relay.socket
	t.clock = func() -> int: return 0
	return t


func _lobby(t: XoriaTransport, id: String, n: String, games_path: String) -> XoriaNearbyLobby:
	var l := XoriaNearbyLobby.new(t, XoriaNearbyGames.load_from(games_path), id, n)
	l.open()
	return l


func _pump(lobbies: Array, rounds := 8) -> void:
	for i in rounds:
		for l: XoriaNearbyLobby in lobbies:
			l.poll()


func test_hello_carries_who_starts_only_when_chosen() -> void:
	assert_false(M.hello("aaaa0001", "Alex").has("starts"), "a coin toss says nothing")
	assert_eq(M.hello("aaaa0001", "Alex", 1)["starts"], 1)
	assert_true(M.validate(M.hello("aaaa0001", "Alex", 0)), "older games still read it")


func test_this_players_choice_picks_the_mark() -> void:
	var l := XoriaNearbyLobby.new(XoriaFakeTransport.new(XoriaFakeTransport.Air.new()),
		XoriaNearbyGames.load_from(SAVES[2]), "aaaa0001", "Alex")
	l.first_choice = 0
	assert_eq(l.first_mark("bbbb0002"), R.CROSS, "this player starts")
	l.first_choice = 1
	assert_eq(l.first_mark("bbbb0002"), R.RING, "the friend starts")
	l.first_choice = 7
	assert_eq(l.first_choice, -1, "anything else is a coin toss")


func test_the_friend_whose_code_was_opened_chose() -> void:
	var l := XoriaNearbyLobby.new(XoriaFakeTransport.new(XoriaFakeTransport.Air.new()),
		XoriaNearbyGames.load_from(SAVES[2]), "aaaa0001", "Alex")
	l.first_choice = 0
	l.starts["bbbb0002"] = 0
	assert_eq(l.first_mark("bbbb0002"), R.RING, "they chose to start, so they play cross")
	l.starts["bbbb0002"] = 1
	assert_eq(l.first_mark("bbbb0002"), R.CROSS, "they chose this player to start")


func test_opening_a_code_starts_the_game_as_its_sender_chose() -> void:
	var alex := _lobby(_relay(SAVES[0]), "aaaa0001", "Alex", SAVES[2])
	var sam := _lobby(_relay(SAVES[1]), "bbbb0002", "Sam", SAVES[3])
	alex.first_choice = 1 # Alex lets the friend start
	var code := alex.far_code()
	_pump([alex, sam])
	assert_true(sam.join_far(code))
	_pump([alex, sam])
	assert_eq(sam.pending.size() + alex.pending.size(), 1, "one game is asked for")
	var asked: XoriaNearbyMatch = sam.outgoing if sam.outgoing else sam.current
	assert_not_null(asked, "Sam asked Alex to play")
	assert_eq(asked.my_mark, R.CROSS, "Sam, the friend, starts as Alex chose")
