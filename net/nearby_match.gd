class_name XoriaNearbyMatch
extends RefCounted
## One nearby game between this device and one friend (Technical design,
## Nearby play). The device that sent the invite hosts the game: it checks
## every move against core and answers each of the friend's moves with an ack.
## The friend checks the host's moves against core too, so neither side can be
## pushed into an illegal position by a bad message.
##
## A match listens to its transport by itself and only looks at messages from
## its friend about its own game id.

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")

enum State { INVITING, INVITED, PLAYING, DECLINED, ENDED }

## The friend accepted, or this side accepted: moves can flow.
signal started
## A move was played, by this side (mine true) or the friend.
signal move_played(move: int, mine: bool)
## The host corrected this side's board; record holds the host's game.
signal record_reset
## The friend said Later, or doesn't have the saved game.
signal declined
## The game is over: a winner (XoriaRules.CROSS, RING or TIED), on the board
## or by a resign.
signal ended(winner: int)
## The friend has this many of the game's moves.
signal confirmed(moves: int)

var transport: XoriaTransport
var game_id := ""
var friend_id := ""
var is_host := false
## This side's mark, XoriaRules.CROSS or RING.
var my_mark := R.CROSS
var record: XoriaRecord
var state := State.INVITING
var winner := R.NONE
## Moves to send again once accepted (see from_invite's local).
var _resend := PackedInt32Array()
## How many moves the last resync carried.
var _told := 0


## True when a holds every move of b, in order, and more, under the same rules.
static func _extends(a: XoriaRecord, b: XoriaRecord) -> bool:
	if a.toggles != b.toggles or a.move_count() <= b.move_count():
		return false
	return a.moves().slice(0, b.move_count()) == b.moves()


## Invites a friend: a new game, or a saved record to pick up (its game id
## must be the saved game's).
static func invite(p_transport: XoriaTransport, p_friend_id: String, my_mark_: int,
		toggles: Dictionary = {}, saved: XoriaRecord = null, p_game_id: String = "") -> XoriaNearbyMatch:
	var m := XoriaNearbyMatch.new()
	m._setup(p_transport, p_friend_id, p_game_id if not p_game_id.is_empty() else M.new_id())
	m.is_host = true
	m.my_mark = my_mark_
	m.record = saved if saved != null else XoriaRecord.new_game(toggles)
	m.state = State.INVITING
	var rec_dict := m.record.to_dict() if saved != null else {}
	m.transport.send(m.friend_id, M.invite(m.game_id, m.record.toggles, my_mark_, rec_dict))
	return m


## Picks up a saved game: invites its friend with the record as this device
## has it. Returns null when the game isn't saved here.
static func resume(p_transport: XoriaTransport, games: XoriaNearbyGames, p_game_id: String) -> XoriaNearbyMatch:
	var rec := games.record(p_game_id)
	if rec == null:
		return null
	return invite(p_transport, games.friend_of(p_game_id), games.my_mark(p_game_id), rec.toggles,
		rec, p_game_id)


## Opens a saved game at once, without waiting for the friend. They are sent
## the game as it stands (tell), so whichever side missed moves gets them.
static func open(p_transport: XoriaTransport, games: XoriaNearbyGames, p_game_id: String,
		tell: bool = true) -> XoriaNearbyMatch:
	var rec := games.record(p_game_id)
	if rec == null:
		return null
	var m := XoriaNearbyMatch.new()
	m._setup(p_transport, games.friend_of(p_game_id), p_game_id)
	m.is_host = true
	m.my_mark = games.my_mark(p_game_id)
	m.record = rec
	m.state = State.PLAYING
	if tell:
		m.resync()
	return m


## The friend's last message, kept while the board was closed.
func replay(msg: Dictionary) -> void:
	_on_message(friend_id, msg)


## Sends the friend the game as it stands here.
func resync() -> void:
	_told = record.move_count()
	transport.send(friend_id, M.invite(game_id, record.toggles, my_mark, record.to_dict()))


## The friend sent the game as it stands there: each side gets the moves it
## missed, with the board left open. False when the two don't belong together.
func sync(msg: Dictionary) -> bool:
	if state != State.PLAYING or int(msg["mark"]) == my_mark:
		return false
	var theirs := XoriaRecord.from_dict(msg["record"])
	if theirs == null or theirs.toggles != record.toggles:
		return false
	var mine := record.moves()
	var other := theirs.moves()
	var both := mini(mine.size(), other.size())
	if mine.slice(0, both) != other.slice(0, both):
		return false
	is_host = false
	transport.send(friend_id, M.accept(game_id, record.toggles["early_draw"]))
	_send_from(both)
	confirmed.emit(other.size())
	if other.size() == both + 1 and board().to_move != my_mark:
		record.play(other[both])
		move_played.emit(other[both], false)
	elif other.size() > both:
		record = theirs
		record_reset.emit()
	_check_end()
	return true


## Sends this side's moves again from the nth on.
func _send_from(n: int) -> void:
	var moves := record.moves()
	for i in range(n, moves.size()):
		transport.send(friend_id, M.move(game_id, i, moves[i]))


## The other side of an invite. Returns null when the invite's record doesn't
## replay cleanly. local is this device's copy of a saved game being picked
## up: when it has moves the inviter missed (this side moved just before the
## link dropped), it is kept and those moves are sent again on accept.
static func from_invite(p_transport: XoriaTransport, p_friend_id: String, msg: Dictionary,
		local: XoriaRecord = null) -> XoriaNearbyMatch:
	if not M.validate(msg) or msg.get("t") != M.INVITE:
		return null
	var rec: XoriaRecord
	if (msg["record"] as Dictionary).is_empty():
		rec = XoriaRecord.new_game(msg["toggles"])
	else:
		rec = XoriaRecord.from_dict(msg["record"])
		if rec == null:
			return null
	var resend := PackedInt32Array()
	if local != null and _extends(local, rec):
		resend = local.moves().slice(rec.move_count())
		rec = local
	var m := XoriaNearbyMatch.new()
	m._resend = resend
	m._setup(p_transport, p_friend_id, msg["game"])
	m.is_host = false
	m.my_mark = R.RING if int(msg["mark"]) == R.CROSS else R.CROSS
	m.record = rec
	m.state = State.INVITED
	return m


func _setup(p_transport: XoriaTransport, p_friend_id: String, p_game_id: String) -> void:
	transport = p_transport
	friend_id = p_friend_id
	game_id = p_game_id
	transport.message_received.connect(_on_message)


## Play on the banner.
func accept() -> void:
	if state != State.INVITED:
		return
	transport.send(friend_id, M.accept(game_id, record.toggles["early_draw"]))
	var base := record.move_count() - _resend.size()
	for i in _resend.size():
		transport.send(friend_id, M.move(game_id, base + i, _resend[i]))
	_resend = PackedInt32Array()
	_start()


## Later on the banner.
func decline() -> void:
	if state != State.INVITED:
		return
	transport.send(friend_id, M.decline(game_id))
	state = State.DECLINED


func board() -> XoriaBoard:
	return record.board()


func is_my_turn() -> bool:
	return state == State.PLAYING and board().to_move == my_mark


## Plays this side's move. Returns false, and sends nothing, when it isn't
## this side's turn or the move is illegal.
func play(move: int) -> bool:
	if not is_my_turn() or not record.play(move):
		return false
	transport.send(friend_id, M.move(game_id, record.move_count() - 1, move))
	move_played.emit(move, true)
	_check_end()
	return true


## Gives up: the friend wins.
func resign() -> void:
	if state != State.PLAYING:
		return
	transport.send(friend_id, M.resign(game_id))
	_end(R.RING if my_mark == R.CROSS else R.CROSS)


## Stops listening, for when the game is closed on this device.
func close() -> void:
	if transport.message_received.is_connected(_on_message):
		transport.message_received.disconnect(_on_message)


func _on_message(peer_id: String, msg: Dictionary) -> void:
	if peer_id != friend_id or msg.get("game") != game_id:
		return
	match msg["t"]:
		M.ACCEPT:
			if is_host and state == State.INVITING:
				if record.toggles["early_draw"] and msg.get("early_draw") != true:
					record = record.without_early_draw()
				_start()
			elif state == State.PLAYING:
				confirmed.emit(_told)
				# An older app may have said Play only now: what was played
				# since the game was sent goes again.
				_send_from(_told)
				_told = record.move_count()
		M.DECLINE:
			if state == State.INVITING:
				state = State.DECLINED
				declined.emit()
		M.MOVE:
			_on_move(int(msg["n"]), int(msg["move"]))
		M.ACK:
			if bool(msg["ok"]):
				confirmed.emit(int(msg["n"]) + 1)
			elif not is_host:
				var fixed := XoriaRecord.from_dict(msg["record"])
				if fixed != null:
					record = fixed
					record_reset.emit()
					_check_end()
		M.RESIGN:
			if state == State.PLAYING:
				_end(my_mark)


func _on_move(n: int, move: int) -> void:
	if state != State.PLAYING:
		return
	if n < record.move_count() and record.moves()[n] == move:
		transport.send(friend_id, M.ack(game_id, n, true)) # sent twice
		return
	if n > record.move_count():
		resync() # one went missing on the way
		return
	var theirs := board().to_move != my_mark
	var ok := theirs and n == record.move_count() and record.play(move)
	if ok or is_host:
		var rec := {} if ok else record.to_dict()
		transport.send(friend_id, M.ack(game_id, n, ok, rec))
	if ok:
		confirmed.emit(n + 1)
		move_played.emit(move, false)
		_check_end()


func _start() -> void:
	state = State.PLAYING
	started.emit()
	_check_end()


func _check_end() -> void:
	if state == State.PLAYING and board().is_over():
		_end(board().winner)


func _end(p_winner: int) -> void:
	state = State.ENDED
	winner = p_winner
	ended.emit(p_winner)
