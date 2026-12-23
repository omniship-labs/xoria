// Replays the shared rules cases that tests/test_rules_cases.gd writes from
// the GDScript rules: every move, swap and refused move must give the same
// board here.

import Foundation
import XCTest

@testable import XoriaKit

private struct Cases: Decodable {
	var format: String
	var version: Int
	var games: [Game]
}

private struct Game: Decodable {
	var toggles: Toggles
	var record: AnyRecord
	var steps: [Step]
}

private struct AnyRecord: Decodable {
	var data: Data
	init(from decoder: Decoder) throws {
		let value = try JSONValue(from: decoder)
		data = try JSONEncoder().encode(value)
	}
}

/// Any JSON, to hand the record back to Record(json:) as it was written.
private indirect enum JSONValue: Codable {
	case bool(Bool), int(Int), string(String), array([JSONValue]), object([String: JSONValue]), null
	init(from decoder: Decoder) throws {
		let c = try decoder.singleValueContainer()
		if c.decodeNil() { self = .null }
		else if let b = try? c.decode(Bool.self) { self = .bool(b) }
		else if let i = try? c.decode(Int.self) { self = .int(i) }
		else if let s = try? c.decode(String.self) { self = .string(s) }
		else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
		else { self = .object(try c.decode([String: JSONValue].self)) }
	}
	func encode(to encoder: Encoder) throws {
		var c = encoder.singleValueContainer()
		switch self {
		case .bool(let b): try c.encode(b)
		case .int(let i): try c.encode(i)
		case .string(let s): try c.encode(s)
		case .array(let a): try c.encode(a)
		case .object(let o): try c.encode(o)
		case .null: try c.encodeNil()
		}
	}
}

private struct Step: Decodable {
	var play: Int?
	var ok: Bool?
	var swap: Bool?
	var cells: String?
	var lands: String?
	var sent: Int?
	var to_move: Int?
	var winner: Int?
	var winning_lands: Int?
	var swapped: Bool?
	var legal_count: Int?
	var legal_sum: Int?
}

final class RulesCasesTests: XCTestCase {
	private func cases() throws -> Cases {
		let url = try XCTUnwrap(Bundle.module.url(forResource: "rules_cases", withExtension: "json"))
		let cases = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: url))
		XCTAssertEqual(cases.format, "xoria-rules-cases")
		XCTAssertEqual(cases.version, 1)
		return cases
	}

	func testEveryCasePlaysTheSameHere() throws {
		let all = try cases()
		XCTAssertGreaterThan(all.games.count, 20)
		for (gi, game) in all.games.enumerated() {
			var record = Record(toggles: game.toggles)
			for (si, step) in game.steps.enumerated() {
				let at = "game \(gi) step \(si)"
				if step.swap == true {
					XCTAssertTrue(record.swap(), at)
				} else if let move = step.play {
					XCTAssertEqual(record.play(move), step.ok ?? true, at)
					if step.ok == false {
						continue
					}
				}
				let b = record.board
				XCTAssertEqual(b.cellsText, step.cells, at)
				XCTAssertEqual(b.landsText, step.lands, at)
				XCTAssertEqual(b.sentTo, step.sent, at)
				XCTAssertEqual(b.toMove.rawValue, step.to_move, at)
				XCTAssertEqual(b.winner.rawValue, step.winner, at)
				XCTAssertEqual(b.winningLands, step.winning_lands, at)
				XCTAssertEqual(b.swapped, step.swapped, at)
				let legal = b.legalMoves
				XCTAssertEqual(legal.count, step.legal_count, at)
				XCTAssertEqual(legal.reduce(0) { $0 + $1 * $1 + 1 }, step.legal_sum, at)
			}
			XCTAssertTrue(record.board.isOver, "game \(gi) ends")
			// The game's own record format reads back to the same game.
			let read = try XCTUnwrap(Record(json: game.record.data), "game \(gi) record")
			XCTAssertEqual(read.board, record.board, "game \(gi) record")
			XCTAssertEqual(Record(json: record.json())?.board, record.board, "game \(gi) round trip")
		}
	}

	func testRecordsThatArentRefused() {
		XCTAssertNil(Record(json: Data("{}".utf8)))
		XCTAssertNil(Record(json: Data(#"{"format":"xoria-record","version":2,"moves":[]}"#.utf8)))
		XCTAssertNil(Record(json: Data(#"{"format":"xoria-record","version":1,"moves":[40,40]}"#.utf8)))
		XCTAssertNil(Record(json: Data(#"{"format":"xoria-record","version":1,"moves":[40],"swapped":true}"#.utf8)),
			"a swap without the swap rule")
		XCTAssertEqual(Record(json: Data(#"{"format":"xoria-record","version":1,"moves":[40,36]}"#.utf8))?.moves, [40, 36])
	}

	func testABoardIsNeverChangedByPlay() {
		let start = Board()
		XCTAssertNotNil(start.play(40))
		XCTAssertEqual(start.moves, [])
		XCTAssertNil(start.play(81))
		XCTAssertEqual(start.legalMoves.count, 81)
		XCTAssertEqual(start.play(40)?.sentTo, 4)
	}
}
