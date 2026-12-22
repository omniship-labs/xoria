// A game record: the rule toggles plus the list of moves, as core/record.gd
// writes it ({"format": "xoria-record", "version": 1, ...}). The same JSON
// the game saves and sends, so a game can move between XoriaKit and Godot.

import Foundation

public struct Record: Sendable {
	public static let format = "xoria-record"
	public static let version = 1

	public private(set) var boards: [Board]

	public init(toggles: Toggles = Toggles()) {
		boards = [Board(toggles: toggles)]
	}

	/// The current position.
	public var board: Board { boards[boards.count - 1] }
	public var moves: [Int] { board.moves }
	public var toggles: Toggles { board.toggles }

	/// Plays a move. False, and nothing changes, when it is illegal.
	@discardableResult
	public mutating func play(_ move: Int) -> Bool {
		guard let next = board.play(move) else {
			return false
		}
		boards.append(next)
		return true
	}

	@discardableResult
	public mutating func swap() -> Bool {
		guard let next = board.swap() else {
			return false
		}
		boards.append(next)
		return true
	}

	public var canUndo: Bool { boards.count > 1 }

	/// Takes back the last move or swap.
	public mutating func undo() {
		if canUndo {
			boards.removeLast()
		}
	}

	private struct Wire: Codable {
		var format: String
		var version: Int
		var toggles: Toggles?
		var moves: [Int]
		var swapped: Bool?
	}

	public func json() -> Data {
		let wire = Wire(format: Record.format, version: Record.version, toggles: toggles, moves: moves,
			swapped: board.swapped)
		let encoder = JSONEncoder()
		encoder.outputFormatting = [.sortedKeys]
		return (try? encoder.encode(wire)) ?? Data()
	}

	/// Builds a record from JSON, replaying and checking every move; nil when
	/// the data isn't a record or holds an illegal move.
	public init?(json: Data) {
		guard let wire = try? JSONDecoder().decode(Wire.self, from: json),
			wire.format == Record.format, wire.version == Record.version
		else {
			return nil
		}
		self.init(toggles: wire.toggles ?? Toggles())
		let swapped = wire.swapped ?? false
		for (i, move) in wire.moves.enumerated() {
			guard play(move) else {
				return nil
			}
			if i == 0 && swapped && !swap() {
				return nil
			}
		}
		if swapped && !board.swapped {
			return nil
		}
	}
}
