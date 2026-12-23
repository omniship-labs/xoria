// A game played in a Messages chat (issue #308): the record and who plays
// which mark, carried in each message's URL, so no server is needed. Players
// are the chat's participant identifiers (Messages gives each a UUID per
// device and app, and never their names). Whoever starts plays cross; the
// first other player to move takes ring.

import Foundation

public struct ChatGame: Equatable, Sendable {
	public static let version = 1

	public private(set) var record: Record
	/// The participant playing cross, and ring ("" until someone takes it).
	public private(set) var cross: String
	public private(set) var ring: String

	/// A new game started by this participant, who plays cross.
	public init(starter: String) {
		record = Record()
		cross = starter
		ring = ""
	}

	public var board: Board { record.board }

	public static func == (a: ChatGame, b: ChatGame) -> Bool {
		a.cross == b.cross && a.ring == b.ring && a.record.moves == b.record.moves
	}

	/// The mark a participant plays: .cross, .ring, or .none for someone
	/// else in the chat (once ring is taken).
	public func mark(of participant: String) -> Mark {
		if participant == cross {
			return .cross
		}
		if participant == ring || (ring.isEmpty && !participant.isEmpty) {
			return .ring
		}
		return .none
	}

	/// The participant whose move it is, or "" when ring isn't taken yet
	/// (anyone but cross may answer) or the game is over.
	public var toMoveParticipant: String {
		if board.isOver {
			return ""
		}
		return board.toMove == .cross ? cross : ring
	}

	/// Whether this participant may move now.
	public func canPlay(_ participant: String) -> Bool {
		!board.isOver && !participant.isEmpty && mark(of: participant) == board.toMove
	}

	/// Plays a move for a participant. False, and nothing changes, when it
	/// isn't their turn or the move is illegal.
	@discardableResult
	public mutating func play(_ move: Int, by participant: String) -> Bool {
		guard canPlay(participant), record.play(move) else {
			return false
		}
		if board.toMove == .cross && ring.isEmpty {
			ring = participant
		}
		return true
	}

	// MARK: The message's URL

	/// The game as URL query items: v (version), x and o (the players), m
	/// (the moves, comma separated).
	public var queryItems: [URLQueryItem] {
		[
			URLQueryItem(name: "v", value: String(ChatGame.version)),
			URLQueryItem(name: "x", value: cross),
			URLQueryItem(name: "o", value: ring),
			URLQueryItem(name: "m", value: record.moves.map(String.init).joined(separator: ",")),
		]
	}

	public var url: URL {
		var parts = URLComponents()
		parts.scheme = "https"
		parts.host = "xoria.omniship.dev"
		parts.path = "/chat"
		parts.queryItems = queryItems
		return parts.url!
	}

	/// Reads a game from a message's URL, replaying every move; nil when the
	/// URL isn't a chat game or holds an illegal move.
	public init?(url: URL) {
		guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
			return nil
		}
		self.init(queryItems: items)
	}

	public init?(queryItems: [URLQueryItem]) {
		func value(_ name: String) -> String? { queryItems.first { $0.name == name }?.value }
		guard value("v") == String(ChatGame.version), let x = value("x"), !x.isEmpty, x.count <= 64 else {
			return nil
		}
		let o = value("o") ?? ""
		guard o.count <= 64, o != x else {
			return nil
		}
		record = Record()
		cross = x
		ring = o
		let list = value("m") ?? ""
		if !list.isEmpty {
			let moves = list.split(separator: ",").map { Int($0) }
			guard moves.count <= 81 else {
				return nil
			}
			for move in moves {
				guard let move = move, record.play(move) else {
					return nil
				}
			}
		}
		// Ring has moved once there is a second move: someone must hold it.
		if record.moves.count >= 2 && ring.isEmpty {
			return nil
		}
	}
}
