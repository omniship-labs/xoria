extends GutTest
## The Live Activity for a game with a friend online (game/live_feed.gd,
## issue #305): what it shows, when the native side and the relay hear of it,
## and that the app and its widget extension agree on its shape.

const R = preload("res://core/rules.gd")
const GAMES := "user://test_live_games.json"
const ROOMS := "user://test_live_rooms.json"
const NATIVE := "res://addons/xoria_native/ios/XoriaNative.swift"
const WIDGET := "res://addons/xoria_native/ios/XoriaWidgets/XoriaLive.swift"


class FakeNative:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []
	var offers: PackedStringArray = ["live"]

	func available() -> bool:
		return true

	func has(feature: String) -> bool:
		return offers.has(feature)

	func send(msg: Dictionary) -> bool:
		sent.append(msg)
		return true


class FakeRelay:
	extends XoriaRelayTransport
	var friends: PackedStringArray = []
	var open := true
	var states: Array = []
	var lives: Array = []

	func room_of(friend_id: String) -> Room:
		if not friends.has(friend_id):
			return null
		var room := Room.new()
		room.friend_id = friend_id
		return room

	func set_live(friend_id: String, token: String, sandbox: bool) -> bool:
		if not open:
			return false
		lives.append([friend_id, token, sandbox])
		return true

	func send_state(friend_id: String, state: Dictionary) -> bool:
		if not open:
			return false
		states.append([friend_id, state])
		return true


var native: FakeNative
var relay: FakeRelay
var games: XoriaNearbyGames
var now := 0


func before_each() -> void:
	for p in [GAMES, ROOMS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	native = FakeNative.new()
	relay = FakeRelay.new(ROOMS)
	relay.friends = ["friend-a"]
	games = XoriaNearbyGames.load_from(GAMES)
	now = 0


func after_each() -> void:
	for p in [GAMES, ROOMS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func feed() -> XoriaLiveFeed:
	var f := XoriaLiveFeed.new(native, relay, games)
	f.clock = func() -> int: return now
	return f


func step(f: XoriaLiveFeed) -> void:
	now += XoriaLiveFeed.EVERY_MS
	f.poll()


func played(moves: Array) -> XoriaRecord:
	var r := XoriaRecord.new()
	for m in moves:
		assert_true(r.play(m), "move %d is legal" % m)
	return r


func ops(op: String) -> Array:
	return native.sent.filter(func(m: Dictionary) -> bool: return m.op == op)


func test_the_state_holds_the_board_last_move_land_and_whose_move() -> void:
	var s := XoriaLiveFeed.state_of(played([40, 36]).board())
	assert_eq(s.cells.length(), 81)
	assert_eq(s.cells[40], "x")
	assert_eq(s.cells[36], "o")
	assert_eq(s.lands, ".........")
	assert_eq(s.last, 36)
	assert_eq(s.sent, 0, "field 0 of the middle land sends to the top left")
	assert_eq(s.turn, "x")
	assert_eq(s.winner, "")
	var resigned := XoriaLiveFeed.state_of(played([40]).board(), R.RING)
	assert_eq(resigned.winner, "o", "a resignation ends it with the match's winner")
	assert_eq(resigned.sent, -1)


func test_a_game_with_an_online_friend_shows_on_the_live_activity() -> void:
	games.keep("g1", "friend-a", "Sunny Cloud", R.RING, played([40]))
	var f := feed()
	step(f)
	var live := ops("live")
	assert_eq(live.size(), 1)
	assert_eq(live[0].game, "g1")
	assert_eq(live[0].friend, "Sunny Cloud")
	assert_eq(live[0].mark, "o")
	assert_eq(live[0].state.turn, "o")
	step(f)
	assert_eq(ops("live").size(), 1, "nothing new, nothing sent")


func test_games_with_friends_close_by_only_and_finished_games_show_nothing() -> void:
	games.keep("g1", "friend-b", "Near", R.RING, played([40]))
	var f := feed()
	step(f)
	assert_eq(native.sent.size(), 0)


func test_no_live_activity_without_the_native_side_but_the_friend_still_hears() -> void:
	native.offers = []
	var m := XoriaNearbyMatch.new()
	m.game_id = "g1"
	m.friend_id = "friend-a"
	m.my_mark = R.CROSS
	m.record = played([])
	var f := feed()
	f.current = func() -> XoriaNearbyMatch: return m
	step(f)
	m.record.play(40)
	step(f)
	assert_eq(native.sent.size(), 0)
	assert_eq(relay.states.size(), 1, "the friend's activity hears of the move")
	assert_eq(relay.states[0][0], "friend-a")
	assert_eq(relay.states[0][1].last, 40)
	assert_eq(relay.states[0][1].turn, "o")


func test_only_this_players_moves_go_to_the_relay_and_the_end_from_either() -> void:
	var m := XoriaNearbyMatch.new()
	m.game_id = "g1"
	m.friend_id = "friend-a"
	m.my_mark = R.RING
	m.record = played([])
	var f := feed()
	f.current = func() -> XoriaNearbyMatch: return m
	step(f)
	m.record.play(40) # the friend's
	step(f)
	assert_eq(relay.states.size(), 0)
	m.record.play(36) # this player's
	step(f)
	assert_eq(relay.states.size(), 1)
	m.winner = R.CROSS # the friend's last move ended it, or someone resigned
	step(f)
	assert_eq(relay.states.size(), 2)
	assert_eq(relay.states[1][1].winner, "x")
	var ends := ops("live_end")
	assert_eq(ends.size(), 1, "the activity ends with the result")
	assert_eq(ends[0].state.winner, "x")
	assert_false(ends[0].now, "it stays a while to show how it ended")


func test_a_move_while_the_link_is_down_goes_once_it_is_back() -> void:
	var m := XoriaNearbyMatch.new()
	m.game_id = "g1"
	m.friend_id = "friend-a"
	m.record = played([])
	var f := feed()
	f.current = func() -> XoriaNearbyMatch: return m
	step(f)
	relay.open = false
	m.record.play(40)
	step(f)
	assert_eq(relay.states.size(), 0)
	relay.open = true
	step(f)
	assert_eq(relay.states.size(), 1)


func test_the_activity_address_goes_to_the_relay() -> void:
	games.keep("g1", "friend-a", "Sunny Cloud", R.RING, played([40]))
	var f := feed()
	relay.open = false
	native.message.emit("live_token", {"game": "g1", "token": "AB".repeat(32), "sandbox": true})
	assert_eq(relay.lives.size(), 0)
	relay.open = true
	step(f)
	assert_eq(relay.lives, [["friend-a", "ab".repeat(32), true]])
	native.message.emit("live_token", {"game": "nope", "token": "ab".repeat(32)})
	native.message.emit("live_token", {"game": "g1", "token": "xyz"})
	assert_eq(relay.lives.size(), 1, "unknown games and bad addresses are dropped")


func test_a_deleted_game_takes_its_activity_away() -> void:
	games.keep("g1", "friend-a", "Sunny Cloud", R.RING, played([40]))
	var f := feed()
	step(f)
	games.remove("g1")
	step(f)
	var ends := ops("live_end")
	assert_eq(ends.size(), 1)
	assert_true(ends[0].now)


func _attributes(path: String) -> String:
	var text := FileAccess.get_file_as_string(path)
	var a := text.find("// BEGIN XoriaGameAttributes")
	var b := text.find("// END XoriaGameAttributes")
	assert_true(a >= 0 and b > a, "%s has the attributes block" % path)
	var block := text.substr(a, b - a)
	return block.substr(block.find("\n"))


func test_the_app_and_its_widgets_agree_on_the_activity() -> void:
	assert_eq(_attributes(NATIVE), _attributes(WIDGET))


func test_the_activity_holds_every_part_of_the_state() -> void:
	var block := _attributes(WIDGET)
	for key in XoriaLiveFeed.state_of(played([]).board()).keys():
		assert_true(block.contains("var %s:" % key), key)


func test_the_app_says_it_has_live_activities() -> void:
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_true(preset.contains("<key>NSSupportsLiveActivities</key><true/>"))
	assert_true(FileAccess.get_file_as_string(
		"res://addons/xoria_native/ios/XoriaWidgets/XoriaWidgets.swift").contains("XoriaLiveWidget()"))


func test_the_live_activity_never_shows_place_names() -> void:
	var text := FileAccess.get_file_as_string(WIDGET)
	for name in ["Pine", "Snowy", "Cliff", "Rust", "Village", "Pirate", "Blossom", "Jungle", "Stones"]:
		assert_false(text.contains("\"%s" % name) or text.contains(" %s " % name), name)


func test_the_live_activity_only_draws_pictures_made_at_its_size() -> void:
	var dir := "res://addons/xoria_native/ios/XoriaWidgets/"
	var swift := FileAccess.get_file_as_string(dir + "XoriaLive.swift")
	assert_false(swift.contains('Image("World")'), "the 900 px world shows as a grey box")
	assert_false(swift.contains("Image(XoriaLands.pictures"), "so do the 240 px lands")
	assert_eq(swift.count('picture: "LiveWorld"'), 2)
	var points := {"LiveWorld": 120, "LiveWorldSmall": 24, "LivePineWood": 26, "LiveStandingStones": 26}
	for name: String in points:
		for scale: int in [2, 3]:
			var path: String = dir + "Assets.xcassets/%s.imageset/%s@%dx.png" % [name, name, scale]
			var image := Image.load_from_file(ProjectSettings.globalize_path(path))
			assert_not_null(image, path)
			if image:
				assert_eq(image.get_width(), points[name] * scale, path)
