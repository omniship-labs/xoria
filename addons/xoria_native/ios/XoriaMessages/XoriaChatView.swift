// The iMessage game's screens: the joined world with every mark (as on the
// widgets), the lands you may play in glowing; tap one to fly in, tap a
// field to place your mark, then Send. In the small (compact) view, a button
// starts a game or opens the one tapped. The board views are in
// XoriaShared/XoriaBoardViews.swift.

import SwiftUI
import UIKit

@MainActor
final class XoriaChatModel: ObservableObject {
	/// This player's id in the chat.
	@Published var me = ""
	@Published var game: ChatGame?
	@Published var expanded = false
	/// The land flown into, or nil for the whole world.
	@Published var land: Int?
	/// The move picked but not sent yet.
	@Published var picked: Int?

	var send: (ChatGame, UIImage?) -> Void = { _, _ in }
	var expand: () -> Void = {}

	func open(_ game: ChatGame?) {
		self.game = game
		picked = nil
		land = game.flatMap { g in g.board.sentTo >= 0 ? g.board.sentTo : nil }
	}

	var myTurn: Bool { game?.canPlay(me) ?? false }

	func start() {
		open(ChatGame(starter: me))
		expand()
	}

	func tapLand(_ l: Int) {
		guard let board = game?.board else {
			return
		}
		if land == l {
			return
		}
		if board.playableLands.contains(l) || !myTurn {
			land = l
			picked = nil
		}
	}

	func tapField(_ move: Int) {
		guard myTurn, let board = game?.board, board.isLegal(move) else {
			return
		}
		picked = picked == move ? nil : move
	}

	func sendPicked() {
		guard var g = game, let move = picked, g.play(move, by: me) else {
			return
		}
		game = g
		picked = nil
		let image = XoriaChatPicture.render(g)
		send(g, image)
	}
}

struct XoriaChatView: View {
	@ObservedObject var model: XoriaChatModel

	var body: some View {
		ZStack {
			XoriaColors.ground.ignoresSafeArea()
			if let game = model.game, model.expanded {
				play(game)
			} else {
				compact
			}
		}
		.foregroundStyle(XoriaColors.cream)
	}

	private var compact: some View {
		HStack(spacing: 16) {
			Image("World").resizable().scaledToFit().frame(width: 96, height: 96)
				.clipShape(RoundedRectangle(cornerRadius: 12))
			VStack(alignment: .leading, spacing: 8) {
				Text("Xoria").font(.title2.weight(.bold))
				if let game = model.game {
					Text(headline(game)).font(.subheadline).foregroundStyle(XoriaColors.muted)
					Button(model.myTurn ? "Play your move" : "Look at the board") { model.expand() }
						.buttonStyle(.borderedProminent).tint(XoriaColors.cross)
				} else {
					Text("Ultimate tic tac toe across nine lands. Win three lands in a row.")
						.font(.subheadline).foregroundStyle(XoriaColors.muted)
					Button("Start a game") { model.start() }
						.buttonStyle(.borderedProminent).tint(XoriaColors.cross)
				}
			}
			Spacer(minLength: 0)
		}
		.padding(16)
	}

	private func headline(_ game: ChatGame) -> String {
		let b = game.board
		if b.isOver {
			switch b.winner {
			case .tied: return "A tie"
			case game.mark(of: model.me): return "You won"
			default: return game.mark(of: model.me) == .none ? "Game over" : "Your friend won"
			}
		}
		if game.canPlay(model.me) {
			if b.moves.isEmpty {
				return "Your move: play anywhere"
			}
			return b.sentTo >= 0 ? "Your move: sent to the \(XoriaLands.places[b.sentTo])" : "Your move: play anywhere"
		}
		return game.mark(of: model.me) == .none ? "Two friends are playing" : "Their move"
	}

	private func play(_ game: ChatGame) -> some View {
		let b = game.board
		let glow = model.myTurn ? b.playableLands : []
		return VStack(spacing: 12) {
			HStack {
				if model.land != nil {
					Button {
						model.land = nil
						model.picked = nil
					} label: {
						Label("World", systemImage: "chevron.left")
					}
					.tint(XoriaColors.label)
				}
				Spacer()
				Text(headline(game)).font(.headline)
				Spacer()
			}
			if let land = model.land {
				XoriaLandView(board: b, land: land, picked: model.picked, canPlay: model.myTurn) { model.tapField($0) }
			} else {
				XoriaWorldView(board: b, glow: glow, picked: model.picked) { model.tapLand($0) }
			}
			if model.myTurn {
				Button {
					model.sendPicked()
				} label: {
					Text(model.picked == nil ? (model.land == nil ? "Pick a glowing land" : "Pick a field") : "Send")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.tint(XoriaColors.cross)
				.disabled(model.picked == nil)
			}
		}
		// Kept at the top: the full-height view would leave a gap above.
		.frame(maxHeight: .infinity, alignment: .top)
		.padding(16)
	}
}

/// The picture on the bubble: the world with every mark and the last move.
enum XoriaChatPicture {
	@MainActor
	static func render(_ game: ChatGame) -> UIImage? {
		let b = game.board
		let view = ZStack {
			XoriaColors.ground
			XoriaWorldView(board: b, glow: b.isOver ? [] : b.playableLands, picked: nil, onLand: nil)
				.padding(18)
		}
		.frame(width: 480, height: 480)
		let renderer = ImageRenderer(content: view)
		renderer.scale = 2
		return renderer.uiImage
	}
}
