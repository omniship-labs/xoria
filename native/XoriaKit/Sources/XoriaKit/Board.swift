// One position in a game, and the rules that move it on, as core/board.gd.
// A value type: play(_:) returns a new board and leaves this one as it was.

/// The rule toggles (Game design, section 1), fixed for the whole game.
public struct Toggles: Codable, Hashable, Sendable {
	/// On a draw, the player with more won lands wins.
	public var mostBoardsWins = false
	/// A won land stays playable until it is full; its owner doesn't change.
	public var openWonBoards = false
	/// After cross's first move, ring may choose to switch sides.
	public var swapRule = false
	/// The game ends as soon as neither player can still make three lands in
	/// a row (with most boards wins, once the land count is settled too).
	public var earlyDraw = false

	public init(mostBoardsWins: Bool = false, openWonBoards: Bool = false, swapRule: Bool = false,
		earlyDraw: Bool = false)
	{
		self.mostBoardsWins = mostBoardsWins
		self.openWonBoards = openWonBoards
		self.swapRule = swapRule
		self.earlyDraw = earlyDraw
	}

	enum CodingKeys: String, CodingKey {
		case mostBoardsWins = "most_boards_wins"
		case openWonBoards = "open_won_boards"
		case swapRule = "swap_rule"
		case earlyDraw = "early_draw"
	}

	public init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		mostBoardsWins = try c.decodeIfPresent(Bool.self, forKey: .mostBoardsWins) ?? false
		openWonBoards = try c.decodeIfPresent(Bool.self, forKey: .openWonBoards) ?? false
		swapRule = try c.decodeIfPresent(Bool.self, forKey: .swapRule) ?? false
		earlyDraw = try c.decodeIfPresent(Bool.self, forKey: .earlyDraw) ?? false
	}
}

public struct Board: Hashable, Sendable {
	/// Per land, the 9-bit pattern of cross marks and of ring marks.
	public private(set) var crossBits = [Int](repeating: 0, count: 9)
	public private(set) var ringBits = [Int](repeating: 0, count: 9)
	/// Per land, who owns it: .none (open), .cross, .ring or .tied.
	public private(set) var landOwner = [Mark](repeating: .none, count: 9)
	/// The land the player to move must play in, or Rules.anyLand.
	public private(set) var sentTo = Rules.anyLand
	/// Whose turn it is.
	public private(set) var toMove = Mark.cross
	/// .none while the game goes on, then .cross, .ring or .tied (a draw).
	public private(set) var winner = Mark.none
	/// The three lands that won the game, as a 9-bit pattern, or 0.
	public private(set) var winningLands = 0
	/// Every move played so far, in order.
	public private(set) var moves: [Int] = []
	public let toggles: Toggles
	/// The players switched sides after the first move (swap rule). The
	/// marks stay; only who plays which mark changes.
	public private(set) var swapped = false

	/// A fresh game. Cross always moves first, anywhere.
	public init(toggles: Toggles = Toggles()) {
		self.toggles = toggles
	}

	public var isOver: Bool { winner != .none }

	/// Whether a land can still be played in.
	public func isLandOpen(_ land: Int) -> Bool {
		if toggles.openWonBoards && landOwner[land] != .tied {
			return emptyFields(land) != 0
		}
		return landOwner[land] == .none
	}

	/// Who has a mark on a field: .none, .cross or .ring.
	public func fieldOwner(land: Int, field: Int) -> Mark {
		let bit = 1 << field
		if crossBits[land] & bit != 0 {
			return .cross
		}
		if ringBits[land] & bit != 0 {
			return .ring
		}
		return .none
	}

	/// The 9-bit pattern of empty fields in a land.
	public func emptyFields(_ land: Int) -> Int {
		Rules.full & ~(crossBits[land] | ringBits[land])
	}

	/// The lands the player to move may play in. Empty once the game is over.
	public var playableLands: [Int] {
		if isOver {
			return []
		}
		if sentTo != Rules.anyLand {
			return [sentTo]
		}
		return (0..<9).filter(isLandOpen)
	}

	public var mayPlayAnywhere: Bool { !isOver && sentTo == Rules.anyLand }

	public func isLegal(_ move: Int) -> Bool {
		guard Rules.isValidMoveNumber(move), !isOver else {
			return false
		}
		let land = Rules.land(of: move)
		guard isLandOpen(land), sentTo == Rules.anyLand || sentTo == land else {
			return false
		}
		return emptyFields(land) & (1 << Rules.field(of: move)) != 0
	}

	public var legalMoves: [Int] {
		playableLands.flatMap { land in
			Rules.cells(of: emptyFields(land)).map { Rules.move(land: land, field: $0) }
		}
	}

	/// The pattern of lands a player has won.
	public func landsWon(by player: Mark) -> Int {
		(0..<9).reduce(0) { landOwner[$1] == player ? $0 | (1 << $1) : $0 }
	}

	/// The pattern of lands a player owns or can still win.
	public func liveLands(_ player: Mark) -> Int {
		(0..<9).reduce(0) { bits, land in
			let theirs = player == .cross ? ringBits[land] : crossBits[land]
			let live = landOwner[land] == player || (landOwner[land] == .none && Rules.canStillLine(theirs))
			return live ? bits | (1 << land) : bits
		}
	}

	/// Whether the game ended by early draw, with lands still open.
	public var endedEarly: Bool {
		isOver && winningLands == 0 && !allLandsClosed
	}

	/// The line of three fields that won a land, as a 9-bit pattern, or 0.
	public func winningLine(in land: Int) -> Int {
		switch landOwner[land] {
		case .cross: return Rules.line(in: crossBits[land])
		case .ring: return Rules.line(in: ringBits[land])
		default: return 0
		}
	}

	/// Swap rule: whether the player to move may switch sides now.
	public var canSwap: Bool {
		toggles.swapRule && !swapped && moves.count == 1 && !isOver
	}

	/// Switches sides, or nil when not allowed.
	public func swap() -> Board? {
		guard canSwap else {
			return nil
		}
		var b = self
		b.swapped = true
		return b
	}

	/// Plays a legal move and returns the new board, or nil for an illegal one.
	public func play(_ move: Int) -> Board? {
		guard isLegal(move) else {
			return nil
		}
		var b = self
		b.apply(move)
		return b
	}

	private mutating func apply(_ move: Int) {
		let land = Rules.land(of: move)
		let bit = 1 << Rules.field(of: move)
		let player = toMove
		if player == .cross {
			crossBits[land] |= bit
		} else {
			ringBits[land] |= bit
		}
		moves.append(move)

		let mine = player == .cross ? crossBits[land] : ringBits[land]
		// A land is won once: with open won boards, later lines change nothing.
		if landOwner[land] == .none {
			if Rules.hasLine(mine) {
				landOwner[land] = player
			} else if emptyFields(land) == 0 {
				landOwner[land] = .tied
			}
		}

		let won = landsWon(by: player)
		if Rules.hasLine(won) {
			winner = player
			winningLands = Rules.line(in: won)
		} else if allLandsClosed {
			winner = drawWinner
		} else if toggles.earlyDraw {
			winner = Rules.settledWinner(crossLands: landsWon(by: .cross), ringLands: landsWon(by: .ring),
				crossLive: liveLands(.cross), ringLive: liveLands(.ring), mostBoardsWins: toggles.mostBoardsWins)
		}

		// The field played picks the land the opponent is sent to. A closed
		// land frees them to play in any open land.
		let field = Rules.field(of: move)
		sentTo = isLandOpen(field) ? field : Rules.anyLand
		if isOver {
			sentTo = Rules.anyLand
		}
		toMove = player.other
	}

	private var allLandsClosed: Bool {
		!(0..<9).contains(where: isLandOpen)
	}

	/// Who wins when no land is left: nobody, or with most boards wins,
	/// whoever won more lands.
	private var drawWinner: Mark {
		guard toggles.mostBoardsWins else {
			return .tied
		}
		let c = Rules.count(landsWon(by: .cross))
		let r = Rules.count(landsWon(by: .ring))
		return c > r ? .cross : (r > c ? .ring : .tied)
	}

	// MARK: Text, as the widgets and the Live Activity write a game

	/// The 81 fields, land by land: "." empty, "x" cross, "o" ring.
	public var cellsText: String {
		String((0..<81).map { fieldOwner(land: $0 / 9, field: $0 % 9).letter })
	}

	/// Who holds each land: "." open, "x", "o" or "t" for a tie.
	public var landsText: String {
		String(landOwner.map(\.letter))
	}

	/// The last move played, or -1.
	public var lastMove: Int { moves.last ?? -1 }
}
