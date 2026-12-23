// Playing a friend through the online play relay (Technical design, Online
// play), from the side that opens the friend's code: an invite link, as the
// App Clip and the Watch open it. It speaks the game's own messages
// (net/messages.gd, protocol 1) the way net/nearby_lobby.gd and
// net/nearby_match.gd do:
//
// - The side that opens a code asks to play: as soon as the friend is known,
//   it sends an invite for a new game and hosts it (checks every move and
//   acks it).
// - A friend who is sending a game in progress invites first. When invites
//   cross, the one that carries moves wins, else the lower player id's, so
//   both sides keep the same one.
//
// Pure logic, no sockets: feed it what the relay sends with received(_:),
// and send what it puts in outbox, in order. Tested on Linux.

import Foundation

public final class FarGame {
	public static let protocolVersion = 1
	public static let maxName = 24

	public enum State: Equatable {
		/// Waiting for the friend.
		case waiting
		/// This side's invite is out.
		case inviting
		case playing
		/// The friend said not now.
		case declined
		/// Over: the winner (.tied for a draw).
		case ended(Mark)
	}

	public let me: String
	public let name: String
	/// What to send the relay, oldest first. The caller empties it.
	public var outbox: [String] = []
	public private(set) var friendId = ""
	public private(set) var friendName = ""
	public private(set) var gameId = ""
	public private(set) var record = Record()
	public private(set) var myMark = Mark.cross
	public private(set) var state = State.waiting
	/// This side checks moves and acks them (it sent the invite).
	public private(set) var isHost = false
	/// The friend has a socket open in the code now.
	public private(set) var friendOnline = false

	/// Who starts a game this side asks for, when the friend didn't choose:
	/// called for a coin toss, true when this side starts.
	public var coin: () -> Bool = { Bool.random() }
	/// A new id for a game this side asks for.
	public var newGameId: () -> String = { FarGame.newId() }

	/// The friend's pick of who starts (0 they do, 1 this side), from their
	/// hello, or nil.
	private var friendStarts: Int?

	public init(me: String, name: String) {
		self.me = me
		self.name = String(name.prefix(FarGame.maxName))
	}

	public var board: Board { record.board }
	public var isMyTurn: Bool { state == .playing && board.toMove == myMark }

	// MARK: What arrives

	/// One message as it arrives. Numbers and true/false are read by type, so
	/// a true where a number belongs drops the whole message.
	private struct Wire: Decodable {
		struct Peer: Decodable {
			var id: String?
			var name: String?
			var online: Bool?
		}
		var t: String
		var id: String?
		var name: String?
		var `protocol`: Int?
		var starts: Int?
		var online: Bool?
		var peers: [Peer]?
		var game: String?
		var mark: Int?
		var n: Int?
		var move: Int?
		var ok: Bool?
		var toggles: [String: Bool]?
		var early_draw: Bool?
	}

	public func received(_ text: String) {
		let data = Data(text.utf8)
		guard data.count <= 16384, let msg = try? JSONDecoder().decode(Wire.self, from: data) else {
			return
		}
		switch msg.t {
		case "_room":
			var away = false
			for peer in msg.peers ?? [] {
				meet(peer.id, peer.name)
				away = away || peer.online != true
			}
			hello()
			// The friend is away: the relay keeps the invite until they are
			// back. Else their hello (with their pick of who starts) comes first.
			if away && !friendId.isEmpty {
				ask()
			}
		case "_peer":
			meet(msg.id, msg.name)
			friendOnline = msg.online == true
			if friendOnline {
				hello()
			}
		case "hello":
			guard msg.protocol != nil, let id = FarGame.id(msg.id), id != me else {
				return
			}
			meet(id, msg.name)
			friendOnline = true
			friendStarts = msg.starts.flatMap { $0 == 0 || $0 == 1 ? $0 : nil }
			ask()
		case "invite":
			invited(msg, record: FarGame.object(data)?["record"] as? [String: Any])
		case "accept":
			guard FarGame.id(msg.game) == gameId, isHost, state == .inviting else {
				return
			}
			if record.toggles.earlyDraw && msg.early_draw != true {
				var rules = record.toggles
				rules.earlyDraw = false
				record = FarGame.replay(record.moves, rules) ?? Record(toggles: rules)
			}
			start()
		case "decline":
			if FarGame.id(msg.game) == gameId && state == .inviting {
				state = .declined
			}
		case "move":
			guard FarGame.id(msg.game) == gameId, let n = msg.n, let move = msg.move else {
				return
			}
			theirMove(n: n, move: move)
		case "ack":
			guard FarGame.id(msg.game) == gameId, !isHost, msg.ok == false,
				let fixed = FarGame.object(data)?["record"] as? [String: Any],
				let json = try? JSONSerialization.data(withJSONObject: fixed),
				let read = Record(json: json)
			else {
				return
			}
			record = read
			checkEnd()
		case "resign":
			if FarGame.id(msg.game) == gameId && state == .playing {
				state = .ended(myMark)
			}
		default:
			break
		}
	}

	private static func object(_ data: Data) -> [String: Any]? {
		(try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
	}

	private func meet(_ id: String?, _ name: String?) {
		guard let id = FarGame.id(id), id != me else {
			return
		}
		friendId = id
		if let name, !name.isEmpty, name.count <= FarGame.maxName {
			friendName = name
		}
	}

	/// The friend asks to play: a new game, or one to pick up (its record
	/// checked move by move). This side takes the other mark and accepts.
	private func invited(_ msg: Wire, record saved: [String: Any]?) {
		guard let game = FarGame.id(msg.game), let mark = msg.mark, mark == 1 || mark == 2,
			let toggles = msg.toggles, state == .waiting || state == .inviting || state == .declined
		else {
			return
		}
		var rules = Toggles()
		rules.mostBoardsWins = toggles["most_boards_wins"] ?? false
		rules.openWonBoards = toggles["open_won_boards"] ?? false
		rules.swapRule = toggles["swap_rule"] ?? false
		rules.earlyDraw = toggles["early_draw"] ?? false
		let theirMoves = (saved?["moves"] as? [Any])?.count ?? 0
		// Both asked at once: the invite with moves wins, else the lower id's.
		if state == .inviting && game != gameId {
			let mine = record.moves.count
			if mine > theirMoves || (mine == theirMoves && me < friendId) {
				return
			}
		}
		var next = Record(toggles: rules)
		if let saved, theirMoves > 0 {
			guard let data = try? JSONSerialization.data(withJSONObject: saved), let read = Record(json: data) else {
				send(["t": "decline", "game": game])
				return
			}
			next = read
		}
		gameId = game
		record = next
		isHost = false
		myMark = mark == 1 ? .ring : .cross
		var accept: [String: Any] = ["t": "accept", "game": game]
		if rules.earlyDraw {
			accept["early_draw"] = true
		}
		send(accept)
		start()
	}

	/// Asks the friend for a new game, once, with the default rules. The
	/// friend's pick of who starts wins; else a coin toss.
	private func ask() {
		guard state == .waiting, !friendId.isEmpty else {
			return
		}
		let iStart = friendStarts.map { $0 == 1 } ?? coin()
		myMark = iStart ? .cross : .ring
		gameId = newGameId()
		record = Record()
		isHost = true
		state = .inviting
		send(["t": "invite", "game": gameId, "toggles": FarGame.wire(record.toggles), "mark": myMark == .cross ? 1 : 2,
			"record": [String: Any]()])
	}

	/// After a decline: asks again.
	public func askAgain() {
		if state == .declined {
			state = .waiting
			ask()
		}
	}

	private func theirMove(n: Int, move: Int) {
		guard state == .playing else {
			return
		}
		let ok = board.toMove != myMark && n == record.moves.count && record.play(move)
		if isHost {
			var ack: [String: Any] = ["t": "ack", "game": gameId, "n": n, "ok": ok, "record": [String: Any]()]
			if !ok {
				ack["record"] = (try? JSONSerialization.jsonObject(with: record.json())) ?? [String: Any]()
			}
			send(ack)
		}
		if ok {
			checkEnd()
		}
	}

	// MARK: What this side does

	/// Plays this side's move. False, and nothing is sent, when it isn't this
	/// side's turn or the move is illegal.
	@discardableResult
	public func play(_ move: Int) -> Bool {
		guard isMyTurn, record.play(move) else {
			return false
		}
		send(["t": "move", "game": gameId, "n": record.moves.count - 1, "move": move])
		checkEnd()
		return true
	}

	/// Gives up: the friend wins.
	public func resign() {
		guard state == .playing else {
			return
		}
		send(["t": "resign", "game": gameId])
		state = .ended(myMark.other)
	}

	private func hello() {
		send(["t": "hello", "protocol": FarGame.protocolVersion, "id": me, "name": name])
	}

	private func start() {
		state = .playing
		checkEnd()
	}

	private func checkEnd() {
		if state == .playing && board.isOver {
			state = .ended(board.winner)
		}
	}

	private func send(_ msg: [String: Any]) {
		if let data = try? JSONSerialization.data(withJSONObject: msg, options: [.sortedKeys]),
			let text = String(data: data, encoding: .utf8)
		{
			outbox.append(text)
		}
	}

	// MARK: Values

	static func id(_ value: String?) -> String? {
		guard let s = value, !s.isEmpty, s.count <= 64 else {
			return nil
		}
		return s
	}

	private static func wire(_ t: Toggles) -> [String: Bool] {
		["most_boards_wins": t.mostBoardsWins, "open_won_boards": t.openWonBoards, "swap_rule": t.swapRule,
			"early_draw": t.earlyDraw]
	}

	private static func replay(_ moves: [Int], _ rules: Toggles) -> Record? {
		var r = Record(toggles: rules)
		for m in moves where !r.play(m) {
			return nil
		}
		return r
	}

	/// A fresh random id for a player or a game, as net/messages.gd makes them.
	public static func newId() -> String {
		String(format: "%08x%08x", UInt32.random(in: .min ... .max), UInt32.random(in: .min ... .max))
	}

	// MARK: The relay's address

	/// Where this side's socket opens for a code: the relay's room, with this
	/// player's id and name.
	public static func roomURL(code: String, me: String, name: String,
		host: String = "xoria-relay.omniship.dev") -> URL?
	{
		var parts = URLComponents()
		parts.scheme = "wss"
		parts.host = host
		parts.path = "/room/\(code)"
		parts.queryItems = [URLQueryItem(name: "id", value: me), URLQueryItem(name: "name", value: name)]
		return parts.url
	}

	/// Crockford's base 32, as net/codes.gd: no I, L, O or U.
	public static let alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

	/// A typed or linked relay code made tidy (as
	/// XoriaRelayTransport.clean_code), or nil when it can't be one.
	public static func cleanCode(_ code: String) -> String? {
		let c = code.trimmingCharacters(in: .whitespaces).uppercased()
			.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
			.replacingOccurrences(of: "O", with: "0").replacingOccurrences(of: "I", with: "1")
			.replacingOccurrences(of: "L", with: "1")
		guard c.count == 6, c.allSatisfy({ alphabet.contains($0) }) else {
			return nil
		}
		return c
	}

	/// The code and the friend's name in an invite link
	/// (https://xoria.omniship.dev/?join=CODE&from=NAME), or nil.
	public static func invite(from url: URL) -> (code: String, from: String)? {
		guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
			let raw = items.first(where: { $0.name == "join" })?.value, let code = cleanCode(raw)
		else {
			return nil
		}
		let from = items.first(where: { $0.name == "from" })?.value ?? ""
		return (code, String(from.prefix(maxName)))
	}
}
