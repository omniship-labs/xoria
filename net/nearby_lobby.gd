class_name XoriaNearbyLobby
extends RefCounted
## Everything behind the A friend nearby screen (UX spec; Technical design,
## Nearby play): who is close by, invites coming in, saved games, and the one
## game open on this device. There is no Host or Join: tapping a friend sends
## an invite, the friend taps Play, and whoever sent it hosts that game.
##
## Call poll() every frame. A friend who walks out of reach mid-game leaves the
## game saved. A saved game opens at once whenever its friend can be reached,
## there or not: moves wait for them at the relay, and moves that arrive while
## the board is closed here go into the saved game (Decision, 25 Dec).

const M = preload("res://net/messages.gd")
const R = preload("res://core/rules.gd")

## The list of friends close by changed.
signal friends_changed
## A friend asks to play (a new game, or a saved one to pick up).
signal invited(game_id: String, friend_name: String)
## An invite that was showing went away (the friend left or gave up).
signal invite_withdrawn(game_id: String)
## A game is on: open the play view.
signal match_started(m: XoriaNearbyMatch, friend_name: String)
## The friend said Later.
signal declined(friend_name: String)
## The friend in the open game walked out of reach; the game is saved.
signal friend_away(game_id: String)
## They're back and the game goes on.
signal friend_back(game_id: String)
## The friend played, or ended the game, while its board was closed here.
signal turn_came(game_id: String, friend_name: String)
## Saved games changed (one added, moved on or finished).
signal games_changed

var transport: XoriaTransport
var games: XoriaNearbyGames
var player_id := ""
var player_name := ""
## Rule toggles for new games this device invites to (swap rule always off:
## it isn't played over the link yet).
var toggles := {}
## Friends close by: player id -> name.
var friends := {}
## The message version each friend's game speaks: player id -> number. A
## friend on another version can't be played until the older one updates.
var versions := {}
## Who starts, as each friend who shared a code chose it (see first_choice):
## friend id -> 0 (they start) or 1 (this player starts).
var starts := {}
## Invites waiting on a Play or Later: game id -> [friend id, message].
var pending := {}
## The game open on this device, or null.
var current: XoriaNearbyMatch
## True while the friend in the open game is out of reach.
var away := false
## An invite this device sent that hasn't been answered.
var outgoing: XoriaNearbyMatch

## A friend's code was typed: whoever it reaches first is asked to play.
var _ask_on_code := false
## Who starts a game this player asks for (New game's Who starts with Online):
## 0 this player, 1 the friend, -1 a coin toss. A friend who opens this
## player's code is told it, so their game starts the way this player chose.
var first_choice := -1:
	set(v):
		first_choice = v if v in [0, 1] else -1
		if _advertising:
			open()
var _advertising := false
var _rng := RandomNumberGenerator.new()
## A game to send to the first friend who arrives by this device's far code:
## {"record": XoriaRecord, "mark": the sender's mark}, or empty.
var _send := {}


func _init(p_transport: XoriaTransport, p_games: XoriaNearbyGames, p_player_id: String,
		p_player_name: String) -> void:
	transport = p_transport
	games = p_games
	player_id = p_player_id
	player_name = p_player_name
	_rng.randomize()
	transport.peer_found.connect(_on_peer_found)
	transport.peer_lost.connect(_on_peer_lost)
	transport.message_received.connect(_on_message)
	transport.linked.connect(_on_linked)


## Lets friends close by see this player.
func open() -> void:
	_advertising = true
	transport.advertise(player_id, _info())


## Listens for friends this player already has a game code with, without
## showing up for friends close by.
func wake() -> void:
	transport.wake_far(player_id, _info())


func _info() -> Dictionary:
	var info := {"name": player_name, "protocol": M.PROTOCOL}
	if first_choice >= 0:
		info["starts"] = first_choice
	return info


func close() -> void:
	_advertising = false
	transport.stop_advertising()


func set_player_name(n: String) -> void:
	player_name = n
	open()


func poll() -> void:
	transport.poll()


## Friends close by as [id, name] pairs, by name.
func friend_list() -> Array:
	var out := []
	for id in friends:
		out.append([id, friends[id]])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1].naturalnocasecmp_to(b[1]) < 0)
	return out


func is_near(friend_id: String) -> bool:
	return friends.has(friend_id)


## Friends far away: ones this device can still reach through the relay but
## who are not close by (online or away) as [id, name] pairs, by name.
func far_friend_list() -> Array:
	var out := []
	var known := transport.known_peers()
	for id in known:
		if not friends.has(id):
			var n: String = known[id]
			out.append([id, n if not n.is_empty() else "Friend"])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1].naturalnocasecmp_to(b[1]) < 0)
	return out


## True when an invite to the friend can go out now: they are close by, or far
## away with a game code between us (the relay holds the invite until they
## are back).
func can_reach(friend_id: String) -> bool:
	return is_near(friend_id) or transport.known_peers().has(friend_id)


## Whether a friend's game speaks the same version as this one.
func same_version(friend_id: String) -> bool:
	return int(versions.get(friend_id, M.PROTOCOL)) == M.PROTOCOL


## A friend's game is newer (+1), the same (0) or older (-1).
func version_gap(friend_id: String) -> int:
	return signi(int(versions.get(friend_id, M.PROTOCOL)) - M.PROTOCOL)


func name_of(friend_id: String) -> String:
	if friends.has(friend_id):
		return friends[friend_id]
	return str(transport.known_peers().get(friend_id, ""))


## Play next to a friend's name: a new game. Cross moves first: this player
## takes it when they chose to start, the friend when they chose the friend,
## and a coin decides otherwise. A friend whose code this player opened chose
## for both of them. Returns false when the friend can't be reached.
func play_with(friend_id: String) -> bool:
	if not can_reach(friend_id) or not same_version(friend_id):
		return false
	var t := toggles.duplicate()
	t["swap_rule"] = false
	_send_invite(XoriaNearbyMatch.invite(transport, friend_id, first_mark(friend_id), t), friend_id)
	return true


## This player's mark in a new game asked of friend_id (see play_with).
func first_mark(friend_id: String) -> int:
	var choice := first_choice
	var theirs := int(starts.get(friend_id, -1))
	if theirs >= 0:
		# Their pick, seen from this side: they start (0) means this player
		# doesn't.
		choice = 1 - theirs
	if choice == 0:
		return R.CROSS
	if choice == 1:
		return R.RING
	return R.CROSS if _rng.randi() % 2 == 0 else R.RING


## Their code, then Play (Can't find them?): reaches the friend's device and
## asks them to play as soon as it answers. Returns false for a code that
## can't be used.
func join_code(code: String) -> bool:
	if not transport.join_code(code):
		return false
	_ask_on_code = true
	return true


## A far-away friend's code (Have a code?, or their invite link): opens it
## through the relay and asks the friend to play once they answer. Returns
## false for a code that can't be used.
func join_far(code: String) -> bool:
	var friend_id := transport.friend_in(code)
	if not transport.join_far(code):
		return false
	if friend_id.is_empty():
		_ask_on_code = true
		return true
	# A code used before: back into the game with that friend, or a new one
	# when none is going on.
	XoriaNetLog.add("code used before: back to friend %s" % XoriaNetLog.short(friend_id))
	var ids := games.ids_with(friend_id)
	return open_game(ids[0]) if not ids.is_empty() else play_with(friend_id)


## This device's code for friends far away, or "" with no far link. The same
## code until a friend arrives in it.
func far_code() -> String:
	return transport.far_code()


## Sends a game played on this device to a friend far away (Send to a friend
## far away): returns the code to share (or "" when this device has no far
## link). The first friend who joins by that code gets the game as an invite
## carrying the moves so far.
func send_game_far(record: XoriaRecord, my_mark: int) -> String:
	var code := transport.far_code()
	if code.is_empty() or record.board().is_over():
		return ""
	_send = {"record": record, "mark": my_mark}
	return code


## Stops waiting to send a game far away.
func cancel_send_far() -> void:
	_send = {}


## Asks the first friend reached by a code (or the app a browser page came
## from) to play, as soon as they answer.
func ask_first_found() -> void:
	_ask_on_code = true


## The link for the QR code, or "".
func browser_link() -> String:
	return transport.browser_link()


## This device's code, or "" when it has none.
func my_code() -> String:
	return transport.my_code()


## Opens a saved game at once, whether or not the friend is there: moves wait
## for them. Returns false when the friend can't be reached at all (not close
## by and no game code with them).
func open_game(game_id: String) -> bool:
	if current and current.game_id == game_id:
		return true
	var friend_id := games.friend_of(game_id)
	var ending := games.ending(game_id)
	if ending.is_empty() and (not can_reach(friend_id) or not same_version(friend_id)):
		return false
	var m := XoriaNearbyMatch.open(transport, games, game_id, ending.is_empty())
	if m == null:
		return false
	XoriaNetLog.add("open game %s, %d moves" % [XoriaNetLog.short(game_id), m.record.move_count()])
	pending.erase(game_id)
	_drop_current()
	_set_current(m)
	if not ending.is_empty():
		m.replay(ending)
	return true


## Play on an invite's banner.
func accept(game_id: String) -> bool:
	if not pending.has(game_id):
		return false
	var friend_id: String = pending[game_id][0]
	var m := XoriaNearbyMatch.from_invite(transport, friend_id, pending[game_id][1],
		games.record(game_id))
	pending.erase(game_id)
	if m == null:
		transport.send(friend_id, M.decline(game_id))
		return false
	_drop_current()
	m.accept()
	_set_current(m)
	return true


## Later on an invite's banner.
func later(game_id: String) -> void:
	if pending.has(game_id):
		transport.send(pending[game_id][0], M.decline(game_id))
		pending.erase(game_id)


## Leaves the open game for now (Play something else): it stays saved.
func leave_current() -> void:
	_drop_current()


## Gives up the open game: the friend wins and it is no longer saved.
func resign_current() -> void:
	if current:
		current.resign()


func friend_name_of(m: XoriaNearbyMatch) -> String:
	var n := name_of(m.friend_id)
	return n if not n.is_empty() else games.friend_name(m.game_id)


func _send_invite(m: XoriaNearbyMatch, friend_id: String) -> void:
	if outgoing:
		outgoing.close()
	outgoing = m
	m.started.connect(func() -> void:
		if outgoing == m:
			outgoing = null
		_drop_current()
		_set_current(m))
	m.declined.connect(func() -> void:
		if outgoing == m:
			outgoing = null
		m.close()
		declined.emit(name_of(friend_id)))


func _set_current(m: XoriaNearbyMatch) -> void:
	current = m
	away = false
	_offer_far_link(m)
	var friend_name := friend_name_of(m)
	games.keep_match(m, friend_name)
	m.move_played.connect(func(_mv: int, _mine: bool) -> void: _save(m))
	m.record_reset.connect(func() -> void: _save(m))
	m.confirmed.connect(func(n: int) -> void: games.heard(m.game_id, n))
	m.ended.connect(func(_w: int) -> void:
		games.remove(m.game_id)
		games_changed.emit())
	games_changed.emit()
	match_started.emit(m, friend_name)


## A game that began close by gets a meeting place at the relay, so it goes on
## if the friend walks away: the side that invited sends a code and the friend
## joins it. Nothing shows on screen.
func _offer_far_link(m: XoriaNearbyMatch) -> void:
	if not m.is_host or transport.known_peers().has(m.friend_id):
		return
	var code := transport.far_code()
	if not code.is_empty():
		transport.send(m.friend_id, M.room(m.game_id, code))


func _save(m: XoriaNearbyMatch) -> void:
	if m.state == XoriaNearbyMatch.State.PLAYING:
		games.keep_match(m, friend_name_of(m))
		games_changed.emit()


func _drop_current() -> void:
	if current:
		if current.state == XoriaNearbyMatch.State.PLAYING:
			games.keep_match(current, friend_name_of(current))
		current.close()
		current = null
		away = false
		games_changed.emit()


func _on_peer_found(id: String, info: Dictionary) -> void:
	if id == player_id:
		return
	var arrived := not friends.has(id)
	var n := XoriaPlayerNames.clean(str(info.get("name", "")))
	friends[id] = n if not n.is_empty() else "Friend"
	var v: Variant = info.get("protocol", M.PROTOCOL)
	versions[id] = int(v) if M._is_int(v) else M.PROTOCOL
	var s: Variant = info.get("starts", -1)
	if M._is_int(s) and int(s) in [0, 1]:
		starts[id] = int(s)
	else:
		starts.erase(id)
	games.rename_friend(id, friends[id])
	if _ask_on_code and info.get("code", false):
		_ask_on_code = false
		play_with(id)
	elif not _send.is_empty() and info.get("code", false) and same_version(id):
		var rec: XoriaRecord = _send["record"]
		var sent := _send
		_send = {}
		_send_invite(XoriaNearbyMatch.invite(transport, id, int(sent["mark"]),
			rec.toggles, rec), id)
	friends_changed.emit()
	if current and away and current.friend_id == id:
		away = false
		current.resync()
		friend_back.emit(current.game_id)
	elif arrived:
		_send_missed(id)


## The way to a friend opened or changed. A game code whose maker is away for
## now is asked all the same: the invite waits for them.
func _on_linked(id: String, online: bool) -> void:
	if _ask_on_code and not online and not friends.has(id):
		_ask_on_code = false
		play_with(id)
		friends_changed.emit()
	_send_missed(id)


## Sends again every game whose last move the friend may have missed.
func _send_missed(id: String) -> void:
	for game_id in games.ids_with(id):
		if not games.may_have_missed(game_id) or not games.ending(game_id).is_empty():
			continue
		XoriaNetLog.add("game %s may have missed a move: sending it again" % XoriaNetLog.short(game_id))
		if current and current.game_id == game_id:
			current.resync()
			continue
		var rec := games.record(game_id)
		transport.send(id, M.invite(game_id, rec.toggles, games.my_mark(game_id), rec.to_dict()))


func _on_peer_lost(id: String) -> void:
	if not friends.erase(id):
		return
	versions.erase(id)
	friends_changed.emit()
	for game_id in pending.keys():
		if pending[game_id][0] == id:
			pending.erase(game_id)
			invite_withdrawn.emit(game_id)
	# A friend with a game code is only away from the screen: the board stays
	# open and moves wait for them.
	if transport.known_peers().has(id):
		return
	if current and current.friend_id == id and current.state == XoriaNearbyMatch.State.PLAYING:
		away = true
		games.keep_match(current, friend_name_of(current))
		friend_away.emit(current.game_id)


func _on_message(id: String, msg: Dictionary) -> void:
	if msg["t"] == M.ROOM:
		# Only a friend in a game with this device may choose where it goes on.
		if games.friend_of(msg["game"]) == id and not transport.known_peers().has(id):
			transport.join_far(msg["code"])
		return
	var game_id: String = str(msg.get("game", ""))
	var open_here := current != null and current.game_id == game_id
	if msg["t"] != M.INVITE:
		if not open_here and games.friend_of(game_id) == id and not id.is_empty():
			_on_closed_game(id, game_id, msg)
		return
	if not same_version(id):
		transport.send(id, M.decline(game_id))
		return
	# The game open here came back (the friend lost us for a while, even if we
	# didn't notice): pick it up at once.
	if open_here and current.friend_id == id and current.sync(msg):
		away = false
		friend_back.emit(game_id)
		return
	if not open_here and games.friend_of(game_id) == id \
			and not (outgoing and outgoing.game_id == game_id):
		_sync_closed_game(id, game_id, msg)
		return
	var waiting := (current and current.game_id == game_id) \
		or (outgoing and outgoing.game_id == game_id)
	if waiting:
		if outgoing and outgoing.game_id == game_id:
			if player_id < id:
				return # both asked at once: this side's invite wins
			outgoing.close()
			outgoing = null
		var local := current.record if current and current.game_id == game_id else games.record(game_id)
		var m := XoriaNearbyMatch.from_invite(transport, id, msg, local)
		if m == null:
			return
		_drop_current()
		m.accept()
		_set_current(m)
		friend_back.emit(game_id)
		return
	# Both sides asked each other for a new game at once (one opened the
	# other's code while the other was sending a game over): play one game.
	# The invite that carries moves wins, so a game sent far away goes on;
	# otherwise the lower player id's.
	if not _send.is_empty() and not games.has(game_id) and transport.known_peers().has(id) \
			and (msg["record"] as Dictionary).is_empty():
		return # a game is waiting to be sent: it goes to them as soon as they are found
	if outgoing and outgoing.friend_id == id and not games.has(game_id):
		var theirs := ((msg["record"] as Dictionary).get("moves", []) as Array).size()
		var mine := outgoing.record.move_count()
		if mine > theirs or (mine == theirs and player_id < id):
			return # they take this side's invite
		outgoing.close()
		outgoing = null
		pending[game_id] = [id, msg]
		accept(game_id)
		return
	pending[game_id] = [id, msg]
	invited.emit(game_id, name_of(id) if is_near(id) else games.friend_name(game_id))


## The friend sent a game that is saved here with its board closed: both
## copies are brought level without asking anyone.
func _sync_closed_game(id: String, game_id: String, msg: Dictionary) -> void:
	if not games.ending(game_id).is_empty():
		return
	var before := games.record(game_id).move_count()
	var m := XoriaNearbyMatch.from_invite(transport, id, msg, games.record(game_id))
	if m == null or m.my_mark != games.my_mark(game_id):
		if m:
			m.close()
		return
	m.close()
	var theirs := ((msg["record"] as Dictionary).get("moves", []) as Array).size()
	m.accept()
	if m.record.move_count() > before:
		games.keep_match(m, games.friend_name(game_id))
		games_changed.emit()
		if games.is_my_turn(game_id):
			turn_came.emit(game_id, games.friend_name(game_id))
	games.heard(game_id, theirs)


## The friend played (or gave up) in a game whose board is closed here.
func _on_closed_game(id: String, game_id: String, msg: Dictionary) -> void:
	if not games.ending(game_id).is_empty():
		return
	var rec := games.record(game_id)
	match msg["t"]:
		M.ACK:
			if bool(msg["ok"]):
				games.heard(game_id, int(msg["n"]) + 1)
			return
		M.RESIGN:
			games.keep_ending(game_id, msg)
		M.MOVE:
			var n := int(msg["n"])
			if n < rec.move_count() and rec.moves()[n] == int(msg["move"]):
				transport.send(id, M.ack(game_id, n, true))
				return
			if n > rec.move_count():
				transport.send(id, M.invite(game_id, rec.toggles, games.my_mark(game_id), rec.to_dict()))
				return
			if rec.board().to_move == games.my_mark(game_id) or not rec.play(int(msg["move"])):
				return
			transport.send(id, M.ack(game_id, n, true))
			if rec.board().is_over():
				games.keep_ending(game_id, msg)
			else:
				games.keep(game_id, id, games.friend_name(game_id), games.my_mark(game_id), rec)
				games.heard(game_id, n + 1)
		_:
			return
	games_changed.emit()
	turn_came.emit(game_id, games.friend_name(game_id))
