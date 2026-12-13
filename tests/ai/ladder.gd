extends SceneTree
## The full ladder (issue #39) at each level's real time budget: every level
## plays the one below 100 seeded games, swapping sides each game. Too slow for
## CI (Expert against Strong takes most of an hour of thinking), so it runs by
## hand:
##
##     godot --headless --path . -s res://tests/ai/ladder.gd -- [games] [threads]
##
## Exits with 1 when a level fails to win more than half its games against the
## level below. tests/ai/test_ladder.gd runs a quicker version on every PR.

const Runner = preload("res://tests/ai/ladder_runner.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 100
	var threads := int(args[1]) if args.size() > 1 else 3
	var pairs := [
		["Casual", "Beginner", func(s): return XoriaCasual.new(s), func(s): return XoriaBeginner.new(s)],
		["Strong", "Casual", func(s): return XoriaStrong.new(s), func(s): return XoriaCasual.new(s)],
		["Expert", "Strong", func(s): return XoriaExpert.new(s), func(s): return XoriaStrong.new(s)],
	]
	var failed := false
	for pair in pairs:
		var start := Time.get_ticks_msec()
		var r := Runner.run(pair[2], pair[3], games, 39000, -1, threads)
		var ok: bool = r.a * 2 > games
		failed = failed or not ok
		print("LADDER %s vs %s, %d games: %d won, %d lost, %d drawn (%.0f s) %s" % [
			pair[0], pair[1], games, r.a, r.b, r.tied,
			(Time.get_ticks_msec() - start) / 1000.0, "PASS" if ok else "FAIL"])
	quit(1 if failed else 0)
