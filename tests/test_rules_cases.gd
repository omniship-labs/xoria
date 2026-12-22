extends GutTest
## Shared rules cases (issue #299): games played with these rules, written to
## native/XoriaKit/Tests/XoriaKitTests/rules_cases.json, which XoriaKit's Swift
## tests replay. This test fails when the rules here no longer give the
## cases in that file; after a deliberate rules change, write the file again
## with XORIA_WRITE_CASES=1 and make the same change in XoriaKit, whose tests
## then check it.

const R = preload("res://core/rules.gd")
const CASES := "res://native/XoriaKit/Tests/XoriaKitTests/rules_cases.json"
const SEED := 2026
const GAMES_PER_TOGGLES := 6
const TOGGLES := [
	{},
	{"most_boards_wins": true},
	{"open_won_boards": true},
	{"swap_rule": true},
	{"early_draw": true},
	{"early_draw": true, "most_boards_wins": true},
	{"open_won_boards": true, "early_draw": true, "most_boards_wins": true, "swap_rule": true},
]


## The 81 fields, land by land: "." empty, "x" cross, "o" ring.
static func cells_text(b: XoriaBoard) -> String:
	var out := ""
	for land in 9:
		for field in 9:
			out += ".xo"[b.field_owner(land, field)]
	return out


## Who holds each land: "." open, "x", "o", "t" a tie.
static func lands_text(b: XoriaBoard) -> String:
	var out := ""
	for land in 9:
		out += ".xot"[b.land_owner[land]]
	return out


static func step_of(b: XoriaBoard) -> Dictionary:
	var legal := b.legal_moves()
	var total := 0
	for m in legal:
		total += m * m + 1
	return {
		"cells": cells_text(b),
		"lands": lands_text(b),
		"sent": b.sent_to,
		"to_move": b.to_move,
		"winner": b.winner,
		"winning_lands": b.winning_lands,
		"swapped": b.swapped,
		"legal_count": legal.size(),
		"legal_sum": total,
	}


static func make_cases() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var games := []
	for toggles: Dictionary in TOGGLES:
		for g in GAMES_PER_TOGGLES:
			var rec := XoriaRecord.new_game(toggles)
			var steps := []
			while not rec.board().is_over():
				var b := rec.board()
				if b.can_swap() and rng.randi_range(0, 1) == 1:
					rec.swap()
					var s := step_of(rec.board())
					s["swap"] = true
					steps.append(s)
					continue
				if rng.randi_range(0, 5) == 0:
					# A move that may or may not be legal.
					var tried := rng.randi_range(-1, 81)
					if not b.is_legal(tried):
						assert(not rec.play(tried))
						steps.append({"play": tried, "ok": false})
						continue
				var legal := b.legal_moves()
				var mv := legal[rng.randi_range(0, legal.size() - 1)]
				rec.play(mv)
				var s := step_of(rec.board())
				s["play"] = mv
				s["ok"] = true
				steps.append(s)
			games.append({"toggles": rec.toggles.duplicate(), "steps": steps,
				"record": rec.to_dict()})
	return {"format": "xoria-rules-cases", "version": 1, "seed": SEED, "games": games}


## The cases as JSON, one step to a line, so a rules change shows as a
## readable diff.
static func cases_text(cases: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append('{"format": "xoria-rules-cases", "version": 1, "seed": %d, "games": [' % cases.seed)
	var games: Array = cases.games
	for gi in games.size():
		var g: Dictionary = games[gi]
		lines.append('{"toggles": %s, "record": %s, "steps": [' % [
			JSON.stringify(g.toggles, "", true), JSON.stringify(g.record, "", true)])
		var steps: Array = g.steps
		for si in steps.size():
			lines.append(JSON.stringify(steps[si], "", true) + ("," if si < steps.size() - 1 else ""))
		lines.append("]}" + ("," if gi < games.size() - 1 else ""))
	lines.append("]}")
	return "\n".join(lines) + "\n"


func test_the_shared_cases_match_these_rules() -> void:
	var text := cases_text(make_cases())
	if OS.get_environment("XORIA_WRITE_CASES") == "1":
		var f := FileAccess.open(CASES, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	var saved := FileAccess.get_file_as_string(CASES)
	assert_false(saved.is_empty(), "the cases file is there")
	assert_eq(saved, text, "write the cases again (XORIA_WRITE_CASES=1) after a rules change, and change XoriaKit to match")


func test_the_cases_cover_every_ending() -> void:
	var seen := {}
	var swaps := 0
	var illegal := 0
	for g: Dictionary in make_cases().games:
		var last: Dictionary = g.steps[-1]
		seen[int(last.winner)] = true
		for s: Dictionary in g.steps:
			if s.get("swap", false):
				swaps += 1
			if not s.get("ok", true):
				illegal += 1
	for w in [R.CROSS, R.RING, R.TIED]:
		assert_true(seen.has(w), "a game ends with %d" % w)
	assert_gt(swaps, 0, "some games swap sides")
	assert_gt(illegal, 10, "some moves are refused")
