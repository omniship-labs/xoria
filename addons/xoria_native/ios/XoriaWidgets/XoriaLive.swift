// The Live Activity for a game with a friend online (Technical design,
// Widgets and other native surfaces; issue #305): the game on the Lock
// Screen, in the Dynamic Island and in the Watch Smart Stack. The app starts
// it and updates it while it runs (XoriaNative.swift, XoriaLive); while the
// app is closed the relay pushes each of the friend's moves to it
// (server/relay/src/push.ts, livePayload). A tap opens the game at that game.

import ActivityKit
import SwiftUI
import WidgetKit

// BEGIN XoriaGameAttributes (kept the same in XoriaNative.swift; a test checks)
struct XoriaGameAttributes: ActivityAttributes {
	public struct ContentState: Codable, Hashable {
		/// 81 characters, land by land and field by field: "." "x" "o".
		var cells: String
		/// 9 characters for who holds each land: "." open, "x", "o", "t" a tie.
		var lands: String
		/// The last move (land * 9 + field), or -1.
		var last: Int
		/// The land the next move must be in, or -1 for anywhere or none.
		var sent: Int
		/// "x" or "o": whose move is next.
		var turn: String
		/// "" while the game goes on, then "x", "o" or "t" for a tie.
		var winner: String
	}

	/// The game's id, for the link that opens it.
	var game: String
	/// The friend's name.
	var friend: String
	/// "x" or "o": the player's own mark.
	var mark: String
}
// END XoriaGameAttributes

extension XoriaGameAttributes {
	func game(_ state: ContentState) -> XoriaGame {
		XoriaGame(id: game, friend: friend, mark: mark,
			myTurn: state.winner.isEmpty && state.turn == mark,
			cells: Array(state.cells.count == 81 ? state.cells : String(repeating: ".", count: 81)),
			lands: Array(state.lands.count == 9 ? state.lands : String(repeating: ".", count: 9)),
			last: state.last, sentTo: state.sent)
	}

	/// Who moves, or how the game ended, in a few words.
	func headline(_ state: ContentState) -> String {
		switch state.winner {
		case "":
			return state.turn == mark ? "Your move" : "Their move"
		case "t":
			return "A tie"
		default:
			return state.winner == mark ? "You won" : "\(friend) won"
		}
	}

	func lands(of who: String, _ state: ContentState) -> Int {
		state.lands.filter { String($0) == who }.count
	}

	var other: String { mark == "x" ? "o" : "x" }
}

struct XoriaLiveWidget: Widget {
	var body: some WidgetConfiguration {
		ActivityConfiguration(for: XoriaGameAttributes.self) { context in
			XoriaLiveLockView(attributes: context.attributes, state: context.state)
				.padding(14)
				.activityBackgroundTint(XoriaColors.ground.opacity(0.92))
				.activitySystemActionForegroundColor(XoriaColors.cream)
				.widgetURL(XoriaLands.link(context.attributes.game(context.state)))
		} dynamicIsland: { context in
			let a = context.attributes
			let s = context.state
			let game = a.game(s)
			return DynamicIsland {
				DynamicIslandExpandedRegion(.leading) {
					XoriaWorldBoard(game: game, fieldMarks: true, picture: "LiveWorld")
						.frame(width: 120, height: 120)
				}
				DynamicIslandExpandedRegion(.trailing) {
					VStack(alignment: .leading, spacing: 3) {
						XoriaLiveHeadline(attributes: a, state: s)
						Text("vs \(a.friend)").font(.headline).foregroundStyle(XoriaColors.cream)
							.lineLimit(1).minimumScaleFactor(0.7)
						Text(XoriaLive.whereTo(game, s)).font(.subheadline).foregroundStyle(XoriaColors.muted)
						if game.myTurn {
							Text("Open game")
								.font(.footnote.weight(.bold))
								.foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.23))
								.padding(.horizontal, 12).padding(.vertical, 6)
								.background(Capsule().fill(XoriaColors.cross))
								.padding(.top, 6)
						}
					}
					.frame(maxWidth: .infinity, alignment: .leading)
				}
			} compactLeading: {
				XoriaLive.landPicture(game)
			} compactTrailing: {
				HStack(spacing: 4) {
					XoriaMark(mark: XoriaLive.mark(s.winner.isEmpty ? s.turn : (s.winner == "t" ? a.mark : s.winner)), big: true)
						.frame(width: 16, height: 16)
					if game.myTurn {
						Text("Go").font(.caption.weight(.bold)).foregroundStyle(XoriaColors.cross)
					} else if s.winner.isEmpty {
						// The friend's name only when all of it fits, never cut off.
						ViewThatFits(in: .horizontal) {
							Text(a.friend).lineLimit(1)
							Text("Wait")
						}
						.font(.caption).foregroundStyle(XoriaColors.muted)
						.frame(maxWidth: 64)
					} else {
						Text(s.winner == a.mark ? "Won" : (s.winner == "t" ? "Tie" : "Lost"))
							.font(.caption.weight(.bold)).foregroundStyle(XoriaColors.cream)
					}
				}
			} minimal: {
				XoriaLive.landPicture(game)
			}
			.widgetURL(XoriaLands.link(game))
			.keylineTint(XoriaColors.cross)
		}
	}
}

enum XoriaLive {
	/// Where the move goes, or how many lands each side holds once it ended.
	static func whereTo(_ game: XoriaGame, _ state: XoriaGameAttributes.ContentState) -> String {
		if !state.winner.isEmpty {
			return "Game over"
		}
		if !game.myTurn {
			// The headline already says whose move it is: say where they play.
			return game.sentTo >= 0 ? "They play the \(XoriaLands.place(game.sentTo))" : "They play anywhere"
		}
		return XoriaLands.whereTo(game)
	}

	/// The little land the player was sent to, or the whole world when any
	/// land will do.
	@ViewBuilder
	static func landPicture(_ game: XoriaGame) -> some View {
		if XoriaLands.pictures.indices.contains(game.sentTo) {
			Image("Live" + XoriaLands.pictures[game.sentTo].dropFirst(4)).resizable().scaledToFit()
				.frame(width: 26, height: 26)
		} else {
			Image("LiveWorldSmall").resizable().scaledToFit()
				.frame(width: 24, height: 24)
				.clipShape(RoundedRectangle(cornerRadius: 6))
		}
	}
}

struct XoriaLiveHeadline: View {
	var attributes: XoriaGameAttributes
	var state: XoriaGameAttributes.ContentState

	var body: some View {
		Text(attributes.headline(state).uppercased())
			.font(.caption.weight(.bold))
			.tracking(0.6)
			.foregroundStyle(state.winner.isEmpty && state.turn == attributes.mark ? XoriaColors.cross : XoriaColors.label)
	}
}

/// The Lock Screen. The Watch Smart Stack shows the Dynamic Island's small
/// views.
struct XoriaLiveLockView: View {
	var attributes: XoriaGameAttributes
	var state: XoriaGameAttributes.ContentState

	var body: some View {
		let game = attributes.game(state)
		HStack(spacing: 14) {
			XoriaWorldBoard(game: game, fieldMarks: true, picture: "LiveWorld")
				.frame(width: 112, height: 112)
			VStack(alignment: .leading, spacing: 2) {
				XoriaLiveHeadline(attributes: attributes, state: state)
				Text("vs \(attributes.friend)")
					.font(.headline)
					.foregroundStyle(XoriaColors.cream)
					.lineLimit(1)
				Text(XoriaLive.whereTo(game, state))
					.font(.subheadline)
					.foregroundStyle(XoriaColors.muted)
				HStack(spacing: 6) {
					XoriaMark(mark: XoriaLive.mark(attributes.mark), big: true).frame(width: 14, height: 14)
					Text(XoriaLive.count(attributes.lands(of: attributes.mark, state)))
					Spacer().frame(width: 8)
					XoriaMark(mark: XoriaLive.mark(attributes.other), big: true).frame(width: 14, height: 14)
					Text(XoriaLive.count(attributes.lands(of: attributes.other, state)))
				}
				.font(.caption.weight(.semibold))
				.foregroundStyle(XoriaColors.cream)
				.padding(.top, 8)
			}
			Spacer(minLength: 0)
		}
	}
}

extension XoriaLive {
	static func mark(_ text: String) -> Character {
		text == "o" ? "o" : "x"
	}

	static func count(_ lands: Int) -> String {
		lands == 1 ? "1 land" : "\(lands) lands"
	}
}
