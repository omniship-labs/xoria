extends GutTest
## Early draw (Game design, section 1): the game ends as soon as neither player
## can still make three lands in a row, and never ends any other way than
## playing on would have.

const R = preload("res://core/rules.gd")
const M = preload("res://net/messages.gd")
const EARLY := {"early_draw": true}
const EARLY_MOST := {"early_draw": true, "most_boards_wins": true}

## Marks that win a land for cross, for ring, and that fill it with no line.
const X_WINS := [[0, 1, 2], [3, 4]]
const O_WINS := [[3, 4], [0, 1, 2]]
const FULL_TIE := [[0, 2, 3, 7, 8], [1, 4, 5, 6]]


## A board set up by hand: land -> [cross fields, ring fields].
func setup(toggles: Dictionary, marks: Dictionary, sent_to: int, to_move: int) -> XoriaBoard:
	var b := XoriaBoard.new_game(toggles)
	for land in marks:
		for f in marks[land][0]:
			b.cross_bits[land] |= 1 << f
		for f in marks[land][1]:
			b.ring_bits[land] |= 1 << f
		if R.has_line(b.cross_bits[land]):
			b.land_owner[land] = R.CROSS
		elif R.has_line(b.ring_bits[land]):
			b.land_owner[land] = R.RING
		elif b.empty_fields(land) == 0:
			b.land_owner[land] = R.TIED
	b.sent_to = sent_to
	b.to_move = to_move
	return b


## Lands X O X / . X O / O X O, with land 3 open and untouched. Cross would
## need 3-4-5 or 0-3-6 and ring the same, so nothing in land 3 matters.
## Cross is about to win land 4 with its field 2.
func _before_draw(toggles: Dictionary) -> XoriaBoard:
	return setup(toggles, {
		0: X_WINS, 1: O_WINS, 2: X_WINS,
		4: [[0, 1], [3, 4]], 5: O_WINS,
		6: O_WINS, 7: X_WINS, 8: O_WINS,
	}, 4, R.CROSS)


func test_a_game_nobody_can_win_ends_at_once() -> void:
	var before := _before_draw(EARLY)
	assert_false(before.is_over())
	var b := before.play(R.move_of(4, 2))
	assert_true(b.is_over())
	assert_eq(b.winner, R.TIED)
	assert_eq(b.winning_lands, 0)
	assert_true(b.ended_early())
	assert_eq(b.legal_moves().size(), 0)


func test_with_early_draw_off_it_is_played_out() -> void:
	var b := _before_draw({}).play(R.move_of(4, 2))
	assert_false(b.is_over())
	assert_true(b.is_land_open(3))


func test_a_land_only_one_player_can_win_still_counts() -> void:
	# Lands X X . / O T T / O X T: only cross could use land 2, for 0-1-2.
	var marks := {0: X_WINS, 1: X_WINS, 3: O_WINS, 4: FULL_TIE, 5: FULL_TIE,
		6: O_WINS, 7: X_WINS, 8: FULL_TIE}
	marks[2] = [[0, 8, 5], [1, 6]]
	var before := setup(EARLY, marks, 2, R.RING)
	assert_eq(before.live_lands(R.CROSS) & 0b111, 0b111)
	var open := before.play(R.move_of(2, 3))
	assert_false(open.is_over(), "cross still has 0-4-8 and 2-5-8 in land 2")


func test_blocking_the_last_line_inside_a_land_ends_it() -> void:
	# Lands X X . / O X O / O O T: only cross could use land 2. Ring's 4 takes
	# 0-4-8, the last line cross had there.
	var marks := {0: X_WINS, 1: X_WINS, 3: O_WINS, 4: X_WINS, 5: O_WINS,
		6: O_WINS, 7: O_WINS, 8: FULL_TIE}
	marks[2] = [[0, 8], [1, 5, 6]]
	var before := setup(EARLY, marks, 2, R.RING)
	assert_false(before.is_over())
	var b := before.play(R.move_of(2, 4))
	assert_eq(b.land_owner[2], R.NONE, "land 2 is still open")
	assert_eq(b.winner, R.TIED)
	assert_true(b.ended_early())


func test_most_boards_wins_waits_until_the_count_is_settled() -> void:
	# Four lands each and land 3 open: whoever takes it is ahead.
	var b := _before_draw(EARLY_MOST).play(R.move_of(4, 2))
	assert_false(b.is_over(), "land 3 decides the count")


func test_most_boards_wins_ends_once_someone_is_ahead_for_good() -> void:
	# As above with land 1 full instead of ring's: cross leads 4 to 3, so
	# land 3 could still level it. With land 5 full too, it is 4 to 2.
	var before := _before_draw(EARLY_MOST)
	for land in [1, 5]:
		before.cross_bits[land] = 0
		before.ring_bits[land] = 0
		for f in FULL_TIE[0]:
			before.cross_bits[land] |= 1 << f
		for f in FULL_TIE[1]:
			before.ring_bits[land] |= 1 << f
		before.land_owner[land] = R.TIED
	var b := before.play(R.move_of(4, 2))
	assert_eq(b.winner, R.CROSS)
	assert_eq(b.winning_lands, 0)
	assert_true(b.ended_early())


## Plays random games with early draw beside the same moves without it, then
## plays the rest out: the result must be the same.
func test_early_end_never_changes_the_result() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2212
	for extra in [{}, {"open_won_boards": true}, {"most_boards_wins": true},
			{"open_won_boards": true, "most_boards_wins": true}]:
		var toggles: Dictionary = extra.duplicate()
		toggles["early_draw"] = true
		var ended_early := 0
		var wrong := 0
		for game in 150:
			var early := XoriaBoard.new_game(toggles)
			var full := XoriaBoard.new_game(extra)
			while not early.is_over():
				var legal := early.legal_moves()
				var mv := legal[rng.randi_range(0, legal.size() - 1)]
				early = early.play(mv)
				full = full.play(mv)
			if early.ended_early():
				ended_early += 1
			for playout in 5:
				var rest := full
				while not rest.is_over():
					var legal := rest.legal_moves()
					rest = rest.play(legal[rng.randi_range(0, legal.size() - 1)])
				if rest.winner != early.winner:
					wrong += 1
		assert_eq(wrong, 0, "same result when played out: %s" % extra)
		assert_gt(ended_early, 0, "some games ended early: %s" % extra)
		gut.p("%s: %d of 150 random games ended early" % [extra, ended_early])


# --- Records -------------------------------------------------------------------

func test_an_older_record_replays_without_early_draw() -> void:
	var data := XoriaRecord.new_game(EARLY).to_dict()
	assert_true(XoriaRecord.from_dict(data).board().early_draw)
	(data["toggles"] as Dictionary).erase("early_draw")
	assert_false(XoriaRecord.from_dict(data).board().early_draw)


# --- Settings ------------------------------------------------------------------

func test_on_by_default_also_for_settings_saved_before_it() -> void:
	assert_true(XoriaSettings.new().rule_toggles()["early_draw"])
	var path := "user://test_early_draw.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "version", 2)
	cfg.set_value("settings", "swap_rule", true)
	cfg.save(path)
	var s := XoriaSettings.load_from(path)
	assert_true(s.early_draw)
	s.set_value("early_draw", false)
	assert_false(XoriaSettings.load_from(path).early_draw, "turning it off is kept")
	DirAccess.remove_absolute(path)


# --- Online --------------------------------------------------------------------

## Returns [host, guest]. An old guest's accept says nothing of early draw and
## its game leaves the toggle out.
func _online_game(old_guest: bool) -> Array:
	var net := FakeNet.new()
	var host := XoriaNearbyMatch.invite(net, "sam", R.CROSS, EARLY)
	var guest := XoriaNearbyMatch.from_invite(net, "alex", M.invite(host.game_id, EARLY, R.CROSS))
	var reply := {}
	net.sent.clear()
	guest.accept()
	reply = net.sent[0]
	if old_guest:
		reply = M.accept(host.game_id)
	host._on_message("sam", reply)
	return [host, guest]


class FakeNet:
	extends XoriaTransport
	var sent: Array[Dictionary] = []

	func send(_peer_id: String, msg: Dictionary) -> bool:
		sent.append(msg)
		return true


func test_online_both_sides_play_early_draw() -> void:
	var pair := _online_game(false)
	assert_true(pair[0].board().early_draw)
	assert_true(pair[1].board().early_draw)


func test_online_an_older_app_turns_it_off_for_the_host() -> void:
	var pair := _online_game(true)
	assert_eq(pair[0].state, XoriaNearbyMatch.State.PLAYING)
	assert_false(pair[0].board().early_draw)
	assert_false(pair[0].record.toggles["early_draw"])


# --- Words ---------------------------------------------------------------------

func test_game_over_says_why() -> void:
	var go := XoriaGameOverScreen.new()
	add_child_autofree(go)
	var b := _before_draw(EARLY).play(R.move_of(4, 2))
	go.show_result(b.winner, -1, [4, 4] as Array[int], b)
	assert_eq(go.detail_label.text, "Nobody can make three lands in a row\nLands won: 4 to 4")


func test_game_over_names_a_win_on_lands() -> void:
	var go := XoriaGameOverScreen.new()
	add_child_autofree(go)
	var b := XoriaBoard.new_game(EARLY_MOST)
	b.winner = R.RING
	go.show_result(R.RING, 1, [2, 4] as Array[int], b)
	assert_eq(go.detail_label.text, "Most lands won: 4 to 2")


func test_new_game_with_four_rules_fits_a_720_window() -> void:
	var ng := XoriaNewGameScreen.new()
	add_child_autofree(ng)
	ng.settings = XoriaSettings.new()
	assert_true(ng.rule_switches["early_draw"].on, "on by default")
	for computer in [false, true]:
		ng.set_vs_computer(computer)
		await wait_process_frames(3)
		assert_lt(ng._panel.get_combined_minimum_size().y, 700.0, "computer=%s" % computer)
	assert_eq(ng.rules_summary_text(), "Classic")
