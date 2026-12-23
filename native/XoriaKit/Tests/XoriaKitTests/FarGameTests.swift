import Foundation
import XCTest

@testable import XoriaKit

final class FarGameTests: XCTestCase {
	private let alex = "aaaa0001"
	private let me = "ffff0002"

	private func sent(_ game: FarGame) -> [[String: Any]] {
		defer { game.outbox = [] }
		return game.outbox.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
	}

	private func json(_ object: [String: Any]) -> String {
		String(data: try! JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
	}

	private func sam(iStart: Bool = false) -> FarGame {
		let g = FarGame(me: me, name: "Sam")
		g.coin = { iStart }
		g.newGameId = { "g-sam" }
		return g
	}

	/// Sam opens Alex's invite link while Alex's game is open: the relay says
	/// who is in the code, both say hello, and Sam asks Alex to play.
	private func asked(starts: Int? = nil, iStart: Bool = false) -> FarGame {
		let g = sam(iStart: iStart)
		g.received(json(["t": "_room", "peers": [["id": alex, "name": "Alex", "online": true]]]))
		var hello: [String: Any] = ["t": "hello", "protocol": 1, "id": alex, "name": "Alex"]
		if let starts {
			hello["starts"] = starts
		}
		g.received(json(hello))
		return g
	}

	func testOpeningACodeSaysHelloThenAsksToPlay() {
		let g = sam()
		g.received(json(["t": "_room", "peers": [["id": alex, "name": "Alex", "online": true]]]))
		XCTAssertEqual(sent(g).map { $0["t"] as? String }, ["hello"], "waits for Alex's hello")
		g.received(json(["t": "hello", "protocol": 1, "id": alex, "name": "Alex"]))
		XCTAssertEqual(g.friendName, "Alex")
		XCTAssertEqual(g.state, .inviting)
		XCTAssertTrue(g.isHost)
		let invite = sent(g)
		XCTAssertEqual(invite.count, 1)
		XCTAssertEqual(invite[0]["t"] as? String, "invite")
		XCTAssertEqual(invite[0]["game"] as? String, "g-sam")
		XCTAssertEqual(invite[0]["mark"] as? Int, 2, "the coin said Alex starts")
		XCTAssertEqual((invite[0]["record"] as? [String: Any])?.count, 0)
		XCTAssertEqual((invite[0]["toggles"] as? [String: Bool])?["early_draw"], false)
		g.received(json(["t": "accept", "game": "g-sam"]))
		XCTAssertEqual(g.state, .playing)
		XCTAssertFalse(g.isMyTurn)
	}

	func testTheFriendsPickOfWhoStartsWins() {
		XCTAssertEqual(asked(starts: 0, iStart: true).myMark, .ring, "Alex chose to start")
		XCTAssertEqual(asked(starts: 1, iStart: false).myMark, .cross, "Alex chose Sam starts")
	}

	func testAnAwayFriendIsAskedAtOnce() {
		let g = sam()
		g.received(json(["t": "_room", "peers": [["id": alex, "name": "Alex", "online": false]]]))
		XCTAssertEqual(sent(g).map { $0["t"] as? String }, ["hello", "invite"])
		g.received(json(["t": "hello", "protocol": 1, "id": alex, "name": "Alex"]))
		XCTAssertTrue(sent(g).isEmpty, "asks once")
	}

	func testTheHostChecksAndAcksEveryMove() {
		let g = asked()
		g.received(json(["t": "accept", "game": "g-sam"]))
		_ = sent(g)
		g.received(json(["t": "move", "game": "g-sam", "n": 0, "move": 40]))
		var ack = sent(g)
		XCTAssertEqual(ack.first?["t"] as? String, "ack")
		XCTAssertEqual(ack.first?["ok"] as? Bool, true)
		XCTAssertTrue(g.isMyTurn)
		XCTAssertFalse(g.play(9), "sent to the middle, not the top")
		XCTAssertTrue(g.play(36))
		XCTAssertEqual(sent(g).first?["move"] as? Int, 36)
		g.received(json(["t": "move", "game": "g-sam", "n": 2, "move": 80]))
		ack = sent(g)
		XCTAssertEqual(ack.first?["ok"] as? Bool, false, "sent to the top left land, not the bottom right")
		let fixed = ack.first?["record"] as? [String: Any]
		XCTAssertEqual(fixed?["moves"] as? [Int], [40, 36], "the host's record goes back")
		XCTAssertEqual(g.board.moves, [40, 36])
	}

	func testEarlyDrawGoesOnlyIfBothPlayIt() {
		let g = asked()
		g.received(json(["t": "accept", "game": "g-sam", "early_draw": true]))
		XCTAssertFalse(g.record.toggles.earlyDraw, "this side asked without it")
		XCTAssertEqual(g.state, .playing)
	}

	func testADeclineAndAskingAgain() {
		let g = asked()
		_ = sent(g)
		g.received(json(["t": "decline", "game": "g-sam"]))
		XCTAssertEqual(g.state, .declined)
		g.newGameId = { "g-two" }
		g.askAgain()
		XCTAssertEqual(g.state, .inviting)
		XCTAssertEqual(sent(g).first?["game"] as? String, "g-two")
	}

	/// Alex was sending a game in progress: Alex's invite (with moves) wins
	/// over Sam's empty one.
	func testAGameSentToThisSideIsPickedUp() {
		let g = asked()
		_ = sent(g)
		g.received(json(["t": "invite", "game": "g-alex", "toggles": ["early_draw": true], "mark": 2,
			"record": ["format": "xoria-record", "version": 1, "moves": [40, 36], "toggles": ["early_draw": true]]]))
		XCTAssertEqual(g.state, .playing)
		XCTAssertFalse(g.isHost)
		XCTAssertEqual(g.gameId, "g-alex")
		XCTAssertEqual(g.myMark, .cross, "Alex plays ring")
		XCTAssertEqual(g.board.moves, [40, 36])
		XCTAssertTrue(g.isMyTurn)
		let accept = sent(g)
		XCTAssertEqual(accept.first?["t"] as? String, "accept")
		XCTAssertEqual(accept.first?["early_draw"] as? Bool, true)
		XCTAssertTrue(g.play(0))
		g.received(json(["t": "ack", "game": "g-alex", "n": 2, "ok": false,
			"record": ["format": "xoria-record", "version": 1, "moves": [40, 36], "toggles": ["early_draw": true]]]))
		XCTAssertEqual(g.board.moves, [40, 36], "the host's record wins")
	}

	/// Two empty invites crossed: the lower player id's wins on both sides.
	func testCrossingNewGameInvites() {
		let g = asked()
		g.received(json(["t": "invite", "game": "g-alex", "toggles": [String: Bool](), "mark": 1,
			"record": [String: Any]()]))
		XCTAssertEqual(g.gameId, "g-alex", "Alex's id is lower")
		XCTAssertEqual(g.myMark, .ring)
		let low = FarGame(me: "0000aaaa", name: "Low")
		low.newGameId = { "g-low" }
		low.received(json(["t": "hello", "protocol": 1, "id": alex, "name": "Alex"]))
		low.received(json(["t": "invite", "game": "g-alex", "toggles": [String: Bool](), "mark": 1,
			"record": [String: Any]()]))
		XCTAssertEqual(low.gameId, "g-low", "this side's id is lower: Alex takes this invite")
		XCTAssertEqual(low.state, .inviting)
	}

	func testABrokenSavedGameIsDeclined() {
		let g = sam()
		g.received(json(["t": "invite", "game": "g1", "toggles": [String: Bool](), "mark": 1,
			"record": ["format": "xoria-record", "version": 1, "moves": [40, 40]]]))
		XCTAssertEqual(g.state, .waiting)
		XCTAssertEqual(sent(g).first?["t"] as? String, "decline")
	}

	func testResigningEitherWay() {
		let g = asked(iStart: true)
		g.received(json(["t": "accept", "game": "g-sam"]))
		g.resign()
		XCTAssertEqual(g.state, .ended(.ring))
		XCTAssertEqual(sent(g).last?["t"] as? String, "resign")
		let h = asked(iStart: true)
		h.received(json(["t": "accept", "game": "g-sam"]))
		h.received(json(["t": "resign", "game": "g-sam"]))
		XCTAssertEqual(h.state, .ended(.cross))
	}

	func testJunkIsIgnored() {
		let g = asked()
		g.received(json(["t": "accept", "game": "g-sam"]))
		_ = sent(g)
		for text in ["", "[]", "not json", json(["t": "move", "game": "g-sam", "n": true, "move": 40]),
			json(["t": "move", "game": "other", "n": 0, "move": 40]),
			json(["t": "hello", "protocol": 1, "id": me, "name": "Me"]), String(repeating: "x", count: 20000)]
		{
			g.received(text)
		}
		XCTAssertEqual(g.board.moves, [])
		XCTAssertEqual(g.friendId, alex)
		XCTAssertTrue(sent(g).isEmpty)
	}

	func testInviteLinksIdsAndTheRelayAddress() throws {
		let link = try XCTUnwrap(FarGame.invite(from: URL(string: "https://xoria.omniship.dev/?join=kq7-rmp&from=Sunny%20Cloud")!))
		XCTAssertEqual(link.code, "KQ7RMP")
		XCTAssertEqual(link.from, "Sunny Cloud")
		XCTAssertEqual(FarGame.cleanCode("o1l abc"), "011ABC")
		XCTAssertNil(FarGame.cleanCode("KQ7RM"))
		XCTAssertNil(FarGame.invite(from: URL(string: "https://xoria.omniship.dev/?join=UUUUUU")!), "no U in the alphabet")
		let room = try XCTUnwrap(FarGame.roomURL(code: "KQ7RMP", me: me, name: "Sam Lee"))
		XCTAssertEqual(room.absoluteString, "wss://xoria-relay.omniship.dev/room/KQ7RMP?id=ffff0002&name=Sam%20Lee")
		XCTAssertNotNil(FarGame.newId().range(of: "^[0-9a-f]{16}$", options: .regularExpression))
	}
}
