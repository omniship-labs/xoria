import Foundation
import XCTest

@testable import XoriaKit

final class FarGameTests: XCTestCase {
	private func sent(_ game: FarGame) -> [[String: Any]] {
		defer { game.outbox = [] }
		return game.outbox.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
	}

	private func json(_ object: [String: Any]) -> String {
		String(data: try! JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
	}

	/// Sam opens Alex's invite: the relay says who is in the code, both say
	/// hello, and Alex's game invites Sam, who accepts.
	private func joined(mark: Int = 1, record: [String: Any] = [:], toggles: [String: Any] = [:]) -> FarGame {
		let sam = FarGame(me: "ffff0002", name: "Sam")
		sam.received(json(["t": "_room", "peers": [["id": "aaaa0001", "name": "Alex", "online": true]]]))
		XCTAssertEqual(sent(sam).first?["t"] as? String, "hello")
		sam.received(json(["t": "hello", "protocol": 1, "id": "aaaa0001", "name": "Alex"]))
		sam.received(json(["t": "invite", "game": "g1", "toggles": toggles, "mark": mark, "record": record]))
		return sam
	}

	func testJoiningAnInviteTakesTheOtherMarkAndAccepts() {
		let sam = joined()
		XCTAssertEqual(sam.friendId, "aaaa0001")
		XCTAssertEqual(sam.friendName, "Alex")
		XCTAssertEqual(sam.state, .playing)
		XCTAssertEqual(sam.myMark, .ring, "Alex plays cross")
		let out = sent(sam)
		XCTAssertEqual(out.count, 1)
		XCTAssertEqual(out[0]["t"] as? String, "accept")
		XCTAssertEqual(out[0]["game"] as? String, "g1")
		XCTAssertNil(out[0]["early_draw"])
	}

	func testMovesGoBothWaysInOrder() {
		let sam = joined()
		_ = sent(sam)
		XCTAssertFalse(sam.play(40), "cross moves first")
		sam.received(json(["t": "move", "game": "g1", "n": 0, "move": 40]))
		XCTAssertTrue(sam.isMyTurn)
		sam.received(json(["t": "move", "game": "g1", "n": 1, "move": 36]))
		XCTAssertEqual(sam.board.moves, [40], "not the friend's turn")
		XCTAssertFalse(sam.play(9), "sent to the middle, not the top")
		XCTAssertTrue(sam.play(36))
		let out = sent(sam)
		XCTAssertEqual(out.count, 1)
		XCTAssertEqual(out[0]["t"] as? String, "move")
		XCTAssertEqual(out[0]["n"] as? Int, 1)
		XCTAssertEqual(out[0]["move"] as? Int, 36)
		sam.received(json(["t": "move", "game": "other", "n": 2, "move": 0]))
		XCTAssertEqual(sam.board.moves.count, 2, "another game's move is ignored")
	}

	func testTheHostsRecordPutsTheBoardRight() {
		let sam = joined()
		sam.received(json(["t": "move", "game": "g1", "n": 0, "move": 40]))
		sam.play(36)
		sam.received(json(["t": "ack", "game": "g1", "n": 1, "ok": false,
			"record": ["format": "xoria-record", "version": 1, "moves": [40]]]))
		XCTAssertEqual(sam.board.moves, [40])
		XCTAssertTrue(sam.isMyTurn)
	}

	func testPickingUpASavedGameAndEarlyDraw() {
		let sam = joined(mark: 2, record: ["format": "xoria-record", "version": 1, "moves": [40, 36],
			"toggles": ["early_draw": true]], toggles: ["early_draw": true])
		XCTAssertEqual(sam.myMark, .cross, "Alex plays ring")
		XCTAssertEqual(sam.board.moves, [40, 36])
		XCTAssertTrue(sam.isMyTurn)
		XCTAssertEqual(sent(sam).first?["early_draw"] as? Bool, true, "this side plays early draw too")
	}

	func testABrokenSavedGameIsDeclined() {
		let sam = joined(record: ["format": "xoria-record", "version": 1, "moves": [40, 40]])
		XCTAssertEqual(sam.state, .waiting)
		XCTAssertEqual(sent(sam).first?["t"] as? String, "decline")
	}

	func testResigningEitherWay() {
		let sam = joined()
		sam.resign()
		XCTAssertEqual(sam.state, .ended(.cross))
		XCTAssertEqual(sent(sam).last?["t"] as? String, "resign")
		let kim = joined()
		kim.received(json(["t": "resign", "game": "g1"]))
		XCTAssertEqual(kim.state, .ended(.ring))
	}

	func testJunkIsIgnored() {
		let sam = joined()
		_ = sent(sam)
		for text in ["", "[]", "not json", json(["t": "move", "game": "g1", "n": true, "move": 40]),
			json(["t": "hello", "protocol": 1, "id": "ffff0002", "name": "Me"]), String(repeating: "x", count: 20000)]
		{
			sam.received(text)
		}
		XCTAssertEqual(sam.board.moves, [])
		XCTAssertEqual(sam.friendId, "aaaa0001")
		XCTAssertTrue(sent(sam).isEmpty)
	}

	func testInviteLinksAndTheRelayAddress() throws {
		let link = try XCTUnwrap(FarGame.invite(from: URL(string: "https://xoria.omniship.dev/?join=kq7-rmp&from=Sunny%20Cloud")!))
		XCTAssertEqual(link.code, "KQ7RMP")
		XCTAssertEqual(link.from, "Sunny Cloud")
		XCTAssertEqual(FarGame.cleanCode("o1l abc"), "011ABC")
		XCTAssertNil(FarGame.cleanCode("KQ7RM"))
		XCTAssertNil(FarGame.invite(from: URL(string: "https://xoria.omniship.dev/?join=UUUUUU")!), "no U in the alphabet")
		let room = try XCTUnwrap(FarGame.roomURL(code: "KQ7RMP", me: "ffff0002", name: "Sam Lee"))
		XCTAssertEqual(room.absoluteString, "wss://xoria-relay.omniship.dev/room/KQ7RMP?id=ffff0002&name=Sam%20Lee")
	}
}
