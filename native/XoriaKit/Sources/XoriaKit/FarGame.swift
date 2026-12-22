// Playing a friend through the online play relay (Technical design, Online
// play), from the side that joins a friend's code: an invite link, as the App
// Clip and the Watch open it. It speaks the game's own messages
// (net/messages.gd, protocol 1) the way net/nearby_match.gd does for the side
// that didn't make the code: the friend's device hosts and checks every move.
//
// Pure logic, no sockets: feed it what the relay sends with received(_:),
// and send what it puts in outbox, in order. Tested on Linux.

import Foundation

public final class FarGame {
	public static let protocolVersion = 1
	public static let maxName = 24

	public enum State: Equatable {
		/// Waiting for the friend to arrive and invite.
		case waiting
		case playing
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
	public private(set) var myMark = Mark.ring
	public private(set) var state = State.waiting
	/// The friend has a socket open in the code now.
	public private(set) var friendOnline = false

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
		}
		var t: String
		var id: String?
		var name: String?
		var `protocol`: Int?
		var online: Bool?
		var peers: [Peer]?
		var game: String?
		var mark: Int?
		var n: Int?
		var move: Int?
		var ok: Bool?
		var toggles: [String: Bool]?
	}

	public func received(_ text: String) {
		let data = Data(text.utf8)
		guard data.count <= 16384, let msg = try? JSONDecoder().decode(Wire.self, from: data) else {
			return
		}
		switch msg.t {
		case "_room":
			for peer in msg.peers ?? [] {
				meet(peer.id, peer.name)
			}
			hello()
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
		case "invite":
			invited(msg, record: FarGame.object(data)?["record"] as? [String: Any])
		case "move":
			guard FarGame.id(msg.game) == gameId, let n = msg.n, let move = msg.move else {
				return
			}
			theirMove(n: n, move: move)
		case "ack":
			guard FarGame.id(msg.game) == gameId, msg.ok == false,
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

	private func meet(_ id: Any?, _ name: Any?) {
		guard let id = FarGame.id(id), id != me else {
			return
		}
		friendId = id
		if let name = name as? String, !name.isEmpty, name.count <= FarGame.maxName {
			friendName = name
		}
	}

	/// The friend asks to play: a new game, or one to pick up (its record
	/// checked move by move). This side takes the other mark and accepts.
	private func invited(_ msg: Wire, record saved: [String: Any]?) {
		guard state != .playing || FarGame.id(msg.game) == gameId,
			let game = FarGame.id(msg.game), let mark = msg.mark, mark == 1 || mark == 2,
			let toggles = msg.toggles
		else {
			return
		}
		var rules = Toggles()
		rules.mostBoardsWins = toggles["most_boards_wins"] ?? false
		rules.openWonBoards = toggles["open_won_boards"] ?? false
		rules.swapRule = toggles["swap_rule"] ?? false
		rules.earlyDraw = toggles["early_draw"] ?? false
		var next = Record(toggles: rules)
		if let saved, let moves = saved["moves"] as? [Any], !moves.isEmpty {
			guard let data = try? JSONSerialization.data(withJSONObject: saved), let read = Record(json: data) else {
				send(["t": "decline", "game": game])
				return
			}
			next = read
		}
		gameId = game
		record = next
		myMark = mark == 1 ? .ring : .cross
		var accept: [String: Any] = ["t": "accept", "game": game]
		if rules.earlyDraw {
			accept["early_draw"] = true
		}
		send(accept)
		state = .playing
		checkEnd()
	}

	private func theirMove(n: Int, move: Int) {
		guard state == .playing, board.toMove != myMark, n == record.moves.count, record.play(move) else {
			return
		}
		checkEnd()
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

	// MARK: Reading values

	static func id(_ value: Any?) -> String? {
		guard let s = value as? String, !s.isEmpty, s.count <= 64 else {
			return nil
		}
		return s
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
			let raw = items.first(where: { $0.name == "join" })?.value
		else {
			return nil
		}
		guard let code = cleanCode(raw) else {
			return nil
		}
		let from = items.first(where: { $0.name == "from" })?.value ?? ""
		return (code, String(from.prefix(maxName)))
	}
}
