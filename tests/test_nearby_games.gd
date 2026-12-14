extends GutTest
## Saved nearby games (issue #158): several in progress at once, kept across a
## restart, and picked up from the same move when the friend is back, even if
## one side moved just before the link dropped.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")
const PATH_A := "user://test_nearby_a.json"
const PATH_B := "user://test_nearby_b.json"

var air: XoriaFakeTransport.Air
var a: XoriaFakeTransport
var b: XoriaFakeTransport


func before_each() -> void:
	for p in [PATH_A, PATH_B]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	air = XoriaFakeTransport.Air.new()
	a = XoriaFakeTransport.new(air)
	b = XoriaFakeTransport.new(air)
	a.advertise("alex", {"name": "Alex"})
	b.advertise("sam", {"name": "Sam"})


func after_each() -> void:
	before_each()


func pump() -> void:
	for i in 3:
		a.poll()
		b.poll()


func rec_of(moves: Array) -> XoriaRecord:
	var r := XoriaRecord.new_game()
	for mv in moves:
		assert_true(r.play(mv))
	return r


func test_several_games_are_kept_and_survive_a_restart() -> void:
	var g := XoriaNearbyGames.load_from(PATH_A)
	g.keep("g1", "sam", "Sam", R.CROSS, rec_of([40]))
	g.keep("g2", "jo", "Jo", R.RING, rec_of([40, 36]))
	var again := XoriaNearbyGames.load_from(PATH_A)
	assert_eq(again.size(), 2)
	assert_eq(again.friend_name("g1"), "Sam")
	assert_eq(again.record("g2").moves(), PackedInt32Array([40, 36]))
	assert_false(again.is_my_turn("g1"), "cross moved; ring is next")
	assert_false(again.is_my_turn("g2"), "ring moved; cross is next")
	assert_eq(again.ids_with("jo"), PackedStringArray(["g2"]))


func test_most_recent_game_comes_first() -> void:
	var g := XoriaNearbyGames.load_from(PATH_A)
	g.keep("old", "sam", "Sam", R.CROSS, rec_of([40]))
	g._games["old"]["updated"] = 1.0
	g.keep("new", "jo", "Jo", R.CROSS, rec_of([40]))
	assert_eq(g.ids(), PackedStringArray(["new", "old"]))


func test_a_finished_game_is_dropped() -> void:
	var g := XoriaNearbyGames.load_from(PATH_A)
	g.keep("g1", "sam", "Sam", R.CROSS, rec_of([40]))
	var done := XoriaRecord.new_game()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while not done.board().is_over():
		var legal := done.board().legal_moves()
		done.play(legal[rng.randi_range(0, legal.size() - 1)])
	g.keep("g1", "sam", "Sam", R.CROSS, done)
	assert_false(g.has("g1"))


func test_a_broken_file_or_entry_is_skipped() -> void:
	var f := FileAccess.open(PATH_A, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": XoriaNearbyGames.FORMAT, "version": 1, "games": {
		"good": {"friend": "sam", "name": "Sam", "mark": 1, "record": rec_of([40]).to_dict(), "updated": 1},
		"bad": {"friend": "sam", "name": "Sam", "mark": 7, "record": {}, "updated": 1}}}))
	f.close()
	var g := XoriaNearbyGames.load_from(PATH_A)
	assert_true(g.has("good"))
	assert_false(g.has("bad"))
	f = FileAccess.open(PATH_A, FileAccess.WRITE)
	f.store_string("[[[ not json")
	f.close()
	assert_eq(XoriaNearbyGames.load_from(PATH_A).size(), 0)


func test_renamed_friend_shows_the_new_name() -> void:
	var g := XoriaNearbyGames.load_from(PATH_A)
	g.keep("g1", "sam", "Sam", R.CROSS, rec_of([40]))
	g.rename_friend("sam", "Sammy")
	assert_eq(XoriaNearbyGames.load_from(PATH_A).friend_name("g1"), "Sammy")


## Plays until the friend goes away, then picks the game up again later.
func test_friend_goes_away_and_the_game_resumes() -> void:
	var ga := XoriaNearbyGames.load_from(PATH_A)
	var gb := XoriaNearbyGames.load_from(PATH_B)
	var box := []
	b.message_received.connect(func(peer: String, msg: Dictionary) -> void:
		if msg["t"] == M.INVITE:
			box.append(XoriaNearbyMatch.from_invite(b, peer, msg, gb.record(msg["game"]))))
	var host := XoriaNearbyMatch.invite(a, "sam", R.CROSS)
	pump()
	var guest: XoriaNearbyMatch = box[0]
	guest.accept()
	pump()
	host.play(40)
	pump()
	guest.play(36)
	pump()
	ga.keep_match(host, "Sam")
	gb.keep_match(guest, "Alex")
	# Sam walks away; both close the game and play something else.
	b.set_reachable(false)
	host.close()
	guest.close()
	assert_false(a.send("sam", M.ping(host.game_id)))
	# Later, Sam is back and Alex picks the game up.
	b.set_reachable(true)
	box.clear()
	var again := XoriaNearbyMatch.resume(a, XoriaNearbyGames.load_from(PATH_A), host.game_id)
	pump()
	assert_eq(box.size(), 1)
	var guest2: XoriaNearbyMatch = box[0]
	assert_eq(guest2.game_id, host.game_id)
	guest2.accept()
	pump()
	assert_eq(again.record.moves(), PackedInt32Array([40, 36]))
	assert_eq(guest2.record.moves(), again.record.moves())
	assert_true(again.is_my_turn())
	assert_true(again.play(4))
	pump()
	assert_eq(guest2.record.moves(), PackedInt32Array([40, 36, 4]))


func test_a_move_the_inviter_missed_is_sent_again() -> void:
	# Alex saved the game before Sam's last move arrived.
	var ga := XoriaNearbyGames.load_from(PATH_A)
	ga.keep("g1", "sam", "Sam", R.CROSS, rec_of([40]))
	var gb := XoriaNearbyGames.load_from(PATH_B)
	gb.keep("g1", "alex", "Alex", R.RING, rec_of([40, 36]))
	var box := []
	b.message_received.connect(func(peer: String, msg: Dictionary) -> void:
		if msg["t"] == M.INVITE:
			box.append(XoriaNearbyMatch.from_invite(b, peer, msg, gb.record(msg["game"]))))
	var host := XoriaNearbyMatch.resume(a, ga, "g1")
	pump()
	var guest: XoriaNearbyMatch = box[0]
	assert_eq(guest.record.moves(), PackedInt32Array([40, 36]), "Sam keeps the longer game")
	guest.accept()
	pump()
	assert_eq(host.record.moves(), PackedInt32Array([40, 36]), "Alex gets the missed move")
	assert_true(host.is_my_turn())


func test_a_record_that_went_another_way_follows_the_inviter() -> void:
	var gb := XoriaNearbyGames.load_from(PATH_B)
	gb.keep("g1", "alex", "Alex", R.RING, rec_of([40, 36]))
	var msg := M.invite("g1", {}, R.CROSS, rec_of([40, 37]).to_dict())
	var guest := XoriaNearbyMatch.from_invite(b, "alex", msg, gb.record("g1"))
	assert_eq(guest.record.moves(), PackedInt32Array([40, 37]))
