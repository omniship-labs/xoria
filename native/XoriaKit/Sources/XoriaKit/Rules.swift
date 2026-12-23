// Constants and pure helpers for ultimate tic-tac-toe, as core/rules.gd.
//
// A move is a number from 0 to 80: land * 9 + field. Lands and fields are
// both numbered 0 to 8, left to right and top to bottom. A small board is two
// 9-bit numbers, one per player.

public enum Mark: Int, Codable, Sendable {
	case none = 0
	case cross = 1
	case ring = 2
	/// A land that filled with no line, or a game that ended with no line.
	case tied = 3

	public var other: Mark { self == .cross ? .ring : .cross }

	/// "x", "o", "t" or ".", as the widgets and Live Activity write them.
	public var letter: Character {
		switch self {
		case .cross: return "x"
		case .ring: return "o"
		case .tied: return "t"
		case .none: return "."
		}
	}
}

public enum Rules {
	/// The land the next player is sent to when they may play in any open land.
	public static let anyLand = -1
	public static let full = 0b111111111

	public static let lines = [
		0b000000111, 0b000111000, 0b111000000, // rows
		0b001001001, 0b010010010, 0b100100100, // columns
		0b100010001, 0b001010100, // diagonals
	]

	private static let wins: [Bool] = (0..<512).map { pattern in
		lines.contains { pattern & $0 == $0 }
	}

	/// True when the 9-bit pattern holds three in a row.
	public static func hasLine(_ pattern: Int) -> Bool {
		wins[pattern & full]
	}

	/// The first line inside the pattern, or 0 when there is none.
	public static func line(in pattern: Int) -> Int {
		lines.first { pattern & $0 == $0 } ?? 0
	}

	/// Whether a player can still make three in a row in a small board where
	/// the opponent holds these fields.
	public static func canStillLine(_ opponentBits: Int) -> Bool {
		hasLine(full & ~opponentBits)
	}

	/// Early draw: how a game must end from here, or .none while it can still
	/// go more than one way.
	public static func settledWinner(crossLands: Int, ringLands: Int, crossLive: Int, ringLive: Int,
		mostBoardsWins: Bool) -> Mark
	{
		if hasLine(crossLive) || hasLine(ringLive) {
			return .none
		}
		if !mostBoardsWins {
			return .tied
		}
		let crossNow = count(crossLands)
		let ringNow = count(ringLands)
		let crossMost = count(crossLive)
		let ringMost = count(ringLive)
		if crossNow > ringMost {
			return .cross
		}
		if ringNow > crossMost {
			return .ring
		}
		if crossNow == ringMost && ringNow == crossMost {
			return .tied
		}
		return .none
	}

	/// The indexes 0 to 8 set in a 9-bit pattern.
	public static func cells(of pattern: Int) -> [Int] {
		(0..<9).filter { pattern & (1 << $0) != 0 }
	}

	public static func count(_ pattern: Int) -> Int {
		(pattern & full).nonzeroBitCount
	}

	public static func move(land: Int, field: Int) -> Int { land * 9 + field }
	public static func land(of move: Int) -> Int { move / 9 }
	public static func field(of move: Int) -> Int { move % 9 }
	public static func isValidMoveNumber(_ move: Int) -> Bool { move >= 0 && move < 81 }
}
