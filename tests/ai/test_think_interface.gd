extends GutTest
## The think(state, time budget) interface (issue #34): budgets, slices, seeds,
## cancelling, and threads on desktop with slices on the web.

const R = preload("res://core/rules.gd")
const Counting = preload("res://tests/ai/counting_player.gd")


func mid_board() -> XoriaBoard:
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13, 38]:
		board = board.play(mv)
	return board


func test_think_returns_a_legal_move() -> void:
	var board := mid_board()
	var p := Counting.new(1)
	var mv := p.think(board, 20)
	assert_true(board.is_legal(mv))


func test_think_keeps_to_the_time_budget() -> void:
	var p := Counting.new(1)
	var start := Time.get_ticks_msec()
	p.think(XoriaBoard.new_game(), 60)
	var took := Time.get_ticks_msec() - start
	assert_between(took, 55, 250, "60 ms budget, took %d ms" % took)
	assert_between(p.time_spent_usec, 60000, 80000)


func test_slices_add_up_to_the_budget_and_stay_short() -> void:
	var p := Counting.new(1)
	p.begin(XoriaBoard.new_game(), 40)
	var slices := 0
	var longest := 0
	while true:
		var t := Time.get_ticks_usec()
		var done := p.step(4)
		longest = maxi(longest, Time.get_ticks_usec() - t)
		slices += 1
		if done:
			break
	assert_between(slices, 9, 14, "a 40 ms budget in 4 ms slices")
	assert_lt(longest, 15000, "no slice runs far past 4 ms")
	assert_true(XoriaBoard.new_game().is_legal(p.best_move()))


func test_same_seed_and_work_limit_give_the_same_move() -> void:
	var board := mid_board()
	var moves := []
	for i in 3:
		var p := Counting.new(77)
		p.work_limit = 500
		moves.append(p.think(board, 1))
		assert_eq(p.work_done, 500, "the work limit wins over a tiny time budget")
	assert_eq(moves[0], moves[1])
	assert_eq(moves[1], moves[2])
	var other := Counting.new(78)
	other.work_limit = 500
	var different := 0
	for s in range(78, 90):
		other.set_seed(s)
		if other.think(board, 1) != moves[0]:
			different += 1
	assert_gt(different, 0, "other seeds pick other moves")


func test_work_limit_is_the_same_in_slices_and_in_one_go() -> void:
	var board := mid_board()
	var a := Counting.new(5)
	a.work_limit = 300
	var whole := a.think(board, 1)
	var b := Counting.new(5)
	b.work_limit = 300
	b.begin(board, 1)
	while not b.step(1):
		pass
	assert_eq(b.best_move(), whole)


func test_one_legal_move_answers_at_once() -> void:
	# Random seeded games until one reaches a position with a single legal move.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var found: XoriaBoard = null
	while found == null:
		var board := XoriaBoard.new_game()
		while not board.is_over():
			var legal := board.legal_moves()
			if legal.size() == 1:
				found = board
				break
			board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	var p := Counting.new(1)
	p.begin(found, 1000)
	assert_true(p.is_done(), "no thinking needed")
	assert_eq(p.best_move(), found.legal_moves()[0])
	assert_eq(p.time_spent_usec, 0)


func test_game_over_gives_minus_one() -> void:
	var board := XoriaBoard.new_game()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	while not board.is_over():
		var legal := board.legal_moves()
		board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	assert_eq(Counting.new(1).think(board, 10), -1)


func test_cancel_stops_with_a_legal_move() -> void:
	var board := mid_board()
	var p := Counting.new(1)
	p.begin(board, 10000)
	p.step(2)
	p.cancel()
	assert_true(p.step(2))
	assert_true(board.is_legal(p.best_move()))
	assert_lt(p.time_spent_usec, 50000)


func test_task_in_slices() -> void:
	var board := mid_board()
	var task := XoriaThinkTask.new(Counting.new(1), board, 30, false)
	assert_false(task.threaded)
	var polls := 0
	while not task.poll(4):
		polls += 1
	assert_gt(polls, 4)
	assert_true(board.is_legal(task.move))


func test_task_on_a_thread() -> void:
	var board := mid_board()
	var task := XoriaThinkTask.new(Counting.new(1), board, 30, true)
	assert_true(task.threaded)
	var mv := task.wait()
	assert_true(board.is_legal(mv))
	assert_true(task.is_done())


func test_task_cancel_on_a_thread() -> void:
	var board := mid_board()
	var task := XoriaThinkTask.new(Counting.new(1), board, 60000, true)
	OS.delay_msec(5)
	task.cancel()
	var start := Time.get_ticks_msec()
	task.wait()
	assert_lt(Time.get_ticks_msec() - start, 500)
	assert_true(board.is_legal(task.move))


func test_threads_only_off_the_web() -> void:
	assert_eq(XoriaThinkTask.can_use_threads(), not OS.has_feature("web"))
