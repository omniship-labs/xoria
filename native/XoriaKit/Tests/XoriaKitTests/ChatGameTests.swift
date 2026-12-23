import Foundation
import XCTest

@testable import XoriaKit

final class ChatGameTests: XCTestCase {
	let alex = "A1B2C3D4-0000-0000-0000-000000000001"
	let sam = "A1B2C3D4-0000-0000-0000-000000000002"
	let kim = "A1B2C3D4-0000-0000-0000-000000000003"

	func testTheStarterPlaysCrossAndTheFirstToAnswerTakesRing() {
		var game = ChatGame(starter: alex)
		XCTAssertEqual(game.mark(of: alex), .cross)
		XCTAssertTrue(game.canPlay(alex))
		XCTAssertFalse(game.canPlay(sam), "cross moves first")
		XCTAssertTrue(game.play(40, by: alex))
		XCTAssertFalse(game.play(36, by: alex), "not twice in a row")
		XCTAssertTrue(game.canPlay(sam))
		XCTAssertTrue(game.canPlay(kim), "anyone in the chat may answer first")
		XCTAssertTrue(game.play(36, by: sam))
		XCTAssertEqual(game.ring, sam)
		XCTAssertEqual(game.mark(of: kim), .none, "once ring is taken, others watch")
		XCTAssertEqual(game.toMoveParticipant, alex)
		XCTAssertFalse(game.play(9, by: alex), "an illegal move: sent to the top left")
		XCTAssertTrue(game.play(0, by: alex))
	}

	func testTheGameTravelsInTheMessageURL() throws {
		var game = ChatGame(starter: alex)
		game.play(40, by: alex)
		game.play(36, by: sam)
		let url = game.url
		XCTAssertEqual(url.host, "xoria.omniship.dev")
		let read = try XCTUnwrap(ChatGame(url: url))
		XCTAssertEqual(read, game)
		XCTAssertEqual(read.board, game.board)
		XCTAssertEqual(ChatGame(url: ChatGame(starter: alex).url)?.board.moves, [])
	}

	func testBrokenOrTamperedURLsAreRefused() {
		func url(_ q: String) -> URL { URL(string: "https://xoria.omniship.dev/chat?\(q)")! }
		XCTAssertNil(ChatGame(url: url("v=2&x=\(alex)&o=&m=")))
		XCTAssertNil(ChatGame(url: url("v=1&x=&o=&m=")))
		XCTAssertNil(ChatGame(url: url("v=1&x=\(alex)&o=\(alex)&m=40")), "one player can't be both")
		XCTAssertNil(ChatGame(url: url("v=1&x=\(alex)&o=\(sam)&m=40,40")), "an illegal move")
		XCTAssertNil(ChatGame(url: url("v=1&x=\(alex)&o=\(sam)&m=40,x")))
		XCTAssertNil(ChatGame(url: url("v=1&x=\(alex)&o=&m=40,36")), "ring moved, but nobody holds it")
		XCTAssertNotNil(ChatGame(url: url("v=1&x=\(alex)&o=&m=40")))
	}
}
