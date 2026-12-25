extends GutTest
## What the Home and Lock Screen widgets show (game/widget_feed.gd): the
## snapshot of games and stats, and that it goes to the native side only when
## the widgets can show it and something changed.

const R = preload("res://core/rules.gd")
const GAMES := "user://test_widget_games.json"
const ACH := "user://test_widget_achievements.json"


class FakeNative:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []
	var offers: PackedStringArray = ["widgets"]

	func available() -> bool:
		return true

	func has(feature: String) -> bool:
		return offers.has(feature)

	func send(msg: Dictionary) -> bool:
		sent.append(msg)
		return true


var native: FakeNative
var games: XoriaNearbyGames
var ach: XoriaAchievements
var now := 0


func before_each() -> void:
	for p in [GAMES, ACH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	native = FakeNative.new()
	games = XoriaNearbyGames.load_from(GAMES)
	ach = XoriaAchievements.load_from(ACH)
	now = 0


func after_each() -> void:
	for p in [GAMES, ACH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func feed() -> XoriaWidgetFeed:
	var f := XoriaWidgetFeed.new(native, ach, games)
	f.clock = func() -> int: return now
	f.unix_now = func() -> float: return 1_800_000_000.0
	return f


## A record after these moves (land * 9 + field).
func played(moves: Array) -> XoriaRecord:
	var r := XoriaRecord.new()
	for m in moves:
		assert_true(r.play(m), "move %d is legal" % m)
	return r


func test_an_empty_device_sends_no_games_and_zero_stats() -> void:
	var s := XoriaWidgetFeed.snapshot(games, ach, 5.0)
	assert_eq(s.format, "xoria-widgets")
	assert_eq(s.version, 1)
	assert_eq(s.updated, 5)
	assert_eq(s.games, [])
	assert_eq(s.waiting, 0)
	assert_eq(s.stats.wins, 0)
	assert_eq(s.stats.achievements, 0)
	assert_eq(s.stats.achievements_of, XoriaAchievements.LIST.size())


func test_a_game_shows_its_board_last_move_and_where_it_sends() -> void:
	# Cross plays land 4 field 0 (move 36), which sends ring to land 0.
	games.keep("g1", "friend-a", "Sunny Cloud", R.RING, played([36]))
	var s := XoriaWidgetFeed.snapshot(games, ach, 0.0)
	assert_eq(s.games.size(), 1)
	var g: Dictionary = s.games[0]
	assert_eq(g.id, "g1")
	assert_eq(g.friend, "Sunny Cloud")
	assert_eq(g.mark, R.RING)
	assert_true(g.my_turn, "ring to move")
	assert_eq(g.cells.length(), 81)
	assert_eq(g.cells[36], "x")
	assert_eq(g.cells.count("."), 80)
	assert_eq(g.lands, ".........")
	assert_eq(g.last, 36)
	assert_eq(g.sent_to, 0)
	assert_eq(s.waiting, 1)


func test_games_waiting_on_this_player_come_first() -> void:
	games.keep("theirs", "friend-a", "A", R.CROSS, played([36]))
	games.keep("mine", "friend-b", "B", R.RING, played([36]))
	var s := XoriaWidgetFeed.snapshot(games, ach, 0.0)
	assert_eq(s.games.map(func(g: Dictionary) -> String: return g.id), ["mine", "theirs"])
	assert_eq(s.waiting, 1)


func test_no_more_than_four_games_but_every_waiting_one_is_counted() -> void:
	for i in 6:
		games.keep("g%d" % i, "f%d" % i, "F%d" % i, R.RING, played([36]))
	var s := XoriaWidgetFeed.snapshot(games, ach, 0.0)
	assert_eq(s.games.size(), XoriaWidgetFeed.MAX_GAMES)
	assert_eq(s.waiting, 6)


func test_stats_add_up_every_opponent_but_two_people_on_one_device() -> void:
	ach.stats = {
		"beginner": {"wins": 3, "losses": 1, "ties": 0},
		"online": {"wins": 2, "losses": 2, "ties": 1},
		"local": {"wins": 9, "losses": 9, "ties": 9},
	}
	ach.lands_won = 0b100000101
	ach.earned = {"first_win": 1, "win_online": 2}
	var st := XoriaWidgetFeed.stats_entry(ach)
	assert_eq(st.wins, 5)
	assert_eq(st.losses, 3)
	assert_eq(st.ties, 1)
	assert_eq(st.lands, 3)
	assert_eq(st.achievements, 2)


func test_sends_only_when_the_widgets_can_show_it() -> void:
	native.offers = PackedStringArray()
	var f := feed()
	f.poll()
	assert_eq(native.sent.size(), 0)


func test_sends_once_then_only_after_a_change() -> void:
	var f := feed()
	f.poll()
	assert_eq(native.sent.size(), 1)
	assert_eq(native.sent[0].op, "widgets")
	assert_eq(native.sent[0].snapshot.format, "xoria-widgets")
	now += XoriaWidgetFeed.EVERY_MS
	f.poll()
	assert_eq(native.sent.size(), 1, "nothing changed")
	games.keep("g1", "friend-a", "A", R.RING, played([36]))
	f.poll()
	assert_eq(native.sent.size(), 1, "not before the next look")
	now += XoriaWidgetFeed.EVERY_MS
	f.poll()
	assert_eq(native.sent.size(), 2)
	assert_eq(native.sent[1].snapshot.waiting, 1)


func test_leaving_the_app_sends_a_fresh_move_at_once() -> void:
	var f := feed()
	f.poll()
	games.keep("g1", "friend-a", "A", R.RING, played([36]))
	f.flush()
	assert_eq(native.sent.size(), 2)


func test_resend_sends_the_same_snapshot_again() -> void:
	var f := feed()
	f.poll()
	f.resend()
	f.poll()
	assert_eq(native.sent.size(), 2)


func test_the_native_side_reads_the_widgets_message() -> void:
	var src := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaNative.swift")
	assert_string_contains(src, "case \"widgets\":")
	assert_string_contains(src, "\"widgets\"")
	assert_string_contains(src, "WidgetCenter.shared.reloadAllTimelines()")
	assert_string_contains(src, "\"group.dev.omniship.xoria\"")


func test_a_widget_link_names_the_game_to_open() -> void:
	assert_eq(XoriaWidgetFeed.parse_link("xoria://game?id=g7"), {"open": "game", "id": "g7"})
	assert_eq(XoriaWidgetFeed.parse_link("xoria://game/?id=a%20b&x=1"), {"open": "game", "id": "a b"})
	assert_eq(XoriaWidgetFeed.parse_link("xoria://achievements"), {"open": "achievements"})


func test_other_links_open_nothing_in_particular() -> void:
	for url in ["xoria://", "xoria://game", "xoria://game?id=", "https://xoria.omniship.dev/?join=ABCDEF",
			"xoria://elsewhere?id=g7", ""]:
		assert_eq(XoriaWidgetFeed.parse_link(url), {"open": ""}, url)


func test_widgets_open_the_game_through_its_own_link_scheme() -> void:
	var swift := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaWidgets/XoriaWidgets.swift")
	assert_string_contains(swift, "xoria://game?id=")
	assert_string_contains(swift, "xoria://achievements")
	var native_src := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaNative.swift")
	assert_string_contains(native_src, "url.scheme == \"xoria\"")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_string_contains(presets, "<key>CFBundleURLSchemes</key><array><string>xoria</string></array>")


func test_the_widgets_never_show_place_names() -> void:
	# Decision: place names are for the team only. Lands go by position.
	var swift := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaWidgets/XoriaWidgets.swift")
	for place in ["Pine wood", "Snowy ridge", "Cliff falls", "Rust wastes", "Village green",
			"Pirate cove", "Blossom hills", "Jungle falls", "Standing stones"]:
		assert_false(swift.contains("\"%s\"" % place), place)


func test_every_picture_the_widgets_name_is_in_their_catalog() -> void:
	const DIR := "res://addons/xoria_native/ios/XoriaWidgets/Assets.xcassets/"
	var swift := FileAccess.get_file_as_string("res://addons/xoria_native/ios/XoriaWidgets/XoriaWidgets.swift")
	var names := ["World", "LandPineWood", "LandSnowyRidge", "LandCliffFalls", "LandRustWastes",
		"LandVillageGreen", "LandPirateCove", "LandBlossomHills", "LandJungleFalls", "LandStandingStones"]
	for picture in names:
		assert_string_contains(swift, "\"%s\"" % picture)
		var set_dir: String = DIR + picture + ".imageset/"
		assert_true(FileAccess.file_exists(set_dir + picture + ".png"), picture)
		var contents: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(set_dir + "Contents.json"))
		assert_eq(contents["images"][0]["filename"], picture + ".png")
	# Godot must not import them as game textures.
	assert_true(FileAccess.file_exists(DIR + ".gdignore"))
