// The iMessage game's screens: the joined world with every mark (as on the
// widgets), the lands you may play in glowing; tap one to fly in, tap a
// field to place your mark, then Send. In the small (compact) view, a button
// starts a game or opens the one tapped.

import SwiftUI
import UIKit

enum XoriaChatLands {
	/// Lands go by where they sit on the board; place names are for the team
	/// only and never shown.
	static let places = ["top left", "top", "top right", "left", "middle", "right",
		"bottom left", "bottom", "bottom right"]
	static let pictures = ["LandPineWood", "LandSnowyRidge", "LandCliffFalls", "LandRustWastes",
		"LandVillageGreen", "LandPirateCove", "LandBlossomHills", "LandJungleFalls", "LandStandingStones"]
}

enum XoriaChatColors {
	static let cream = Color(red: 1.0, green: 0.97, blue: 0.93)
	static let label = Color(red: 1.0, green: 0.91, blue: 0.76)
	static let muted = Color(red: 0.90, green: 0.85, blue: 0.78)
	static let ground = Color(red: 0.12, green: 0.094, blue: 0.07)
	static let cross = Color(red: 0.33, green: 0.78, blue: 1.0)
	static let ring = Color(red: 1.0, green: 0.63, blue: 0.30)
	static let crossInk = Color(red: 0.18, green: 0.56, blue: 0.82)
	static let ringInk = Color(red: 0.91, green: 0.47, blue: 0.16)
}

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

/// A cross or a ring, drawn to fit its frame.
struct XoriaChatMark: View {
	var mark: Mark
	var big = false
	var faint = false

	var body: some View {
		GeometryReader { geo in
			let s = min(geo.size.width, geo.size.height)
			Group {
				if mark == .cross {
					Path { p in
						let a = s * 0.2, b = s * 0.8
						p.move(to: CGPoint(x: a, y: a))
						p.addLine(to: CGPoint(x: b, y: b))
						p.move(to: CGPoint(x: b, y: a))
						p.addLine(to: CGPoint(x: a, y: b))
					}
					.stroke(big ? XoriaChatColors.cross : XoriaChatColors.crossInk,
						style: StrokeStyle(lineWidth: s * 0.15, lineCap: .round))
				} else if mark == .ring {
					Circle()
						.inset(by: s * 0.22)
						.stroke(big ? XoriaChatColors.ring : XoriaChatColors.ringInk, lineWidth: s * 0.13)
				}
			}
			.opacity(faint ? 0.55 : 1)
		}
		.aspectRatio(1, contentMode: .fit)
	}
}

/// The nine lands as one world with every mark; the lands the player may
/// play in glow. Tapping a land calls onLand.
struct XoriaChatWorld: View {
	var board: Board
	var glow: [Int]
	var picked: Int?
	var onLand: ((Int) -> Void)?

	var body: some View {
		GeometryReader { geo in
			let side = min(geo.size.width, geo.size.height)
			let cell = side / 3
			ZStack(alignment: .topLeading) {
				Image("World").resizable().frame(width: side, height: side)
				ForEach(0..<9, id: \.self) { l in
					landLayer(l, cell: cell)
						.frame(width: cell, height: cell)
						.offset(x: CGFloat(l % 3) * cell, y: CGFloat(l / 3) * cell)
				}
			}
			.frame(width: side, height: side)
			.clipShape(RoundedRectangle(cornerRadius: side * 0.11))
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.aspectRatio(1, contentMode: .fit)
	}

	@ViewBuilder
	private func landLayer(_ l: Int, cell: CGFloat) -> some View {
		let owner = board.landOwner[l]
		ZStack(alignment: .topLeading) {
			if owner != .none {
				Color.black.opacity(0.42)
			}
			if owner == .cross || owner == .ring {
				XoriaChatMark(mark: owner, big: true)
					.padding(cell * 0.14)
					.shadow(color: .black.opacity(0.6), radius: 3, y: 2)
			} else {
				let fw = cell * 0.88 / 3, fh = cell * 0.72 / 3
				let d = min(fw, fh) * 0.62
				ForEach(0..<9, id: \.self) { f in
					let move = l * 9 + f
					let mark = move == picked ? board.toMove : board.fieldOwner(land: l, field: f)
					if mark != .none {
						ZStack {
							Circle().fill(move == board.lastMove ? XoriaChatColors.cream : XoriaChatColors.cream.opacity(0.85))
							XoriaChatMark(mark: mark, faint: move == picked).padding(d * 0.14)
						}
						.frame(width: d, height: d)
						.offset(x: cell * 0.06 + CGFloat(f % 3) * fw + (fw - d) / 2,
							y: cell * 0.14 + CGFloat(f / 3) * fh + (fh - d) / 2)
					}
				}
			}
			if glow.contains(l) {
				RoundedRectangle(cornerRadius: 10)
					.strokeBorder(XoriaChatColors.cream, lineWidth: 2.5)
					.shadow(color: XoriaChatColors.cream.opacity(0.9), radius: 7)
			}
		}
		.contentShape(Rectangle())
		.onTapGesture { onLand?(l) }
	}
}

/// One land up close: its picture and nine big fields to tap.
struct XoriaChatLand: View {
	var board: Board
	var land: Int
	var picked: Int?
	var canPlay: Bool
	var onField: (Int) -> Void

	var body: some View {
		GeometryReader { geo in
			let side = min(geo.size.width, geo.size.height)
			let f = side * 0.84 / 3
			ZStack(alignment: .topLeading) {
				Image(XoriaChatLands.pictures[land]).resizable().scaledToFill()
					.frame(width: side, height: side)
					.clipShape(RoundedRectangle(cornerRadius: side * 0.1))
				ForEach(0..<9, id: \.self) { i in
					let move = land * 9 + i
					let owner = move == picked ? board.toMove : board.fieldOwner(land: land, field: i)
					let open = canPlay && board.isLegal(move)
					ZStack {
						Circle().fill(XoriaChatColors.cream.opacity(owner != .none ? 0.9 : (open ? 0.35 : 0.12)))
						if owner != .none {
							XoriaChatMark(mark: owner, faint: move == picked).padding(f * 0.12)
						}
					}
					.frame(width: f * 0.78, height: f * 0.78)
					.overlay(Circle().strokeBorder(move == board.lastMove ? XoriaChatColors.cream : .clear, lineWidth: 2))
					.offset(x: side * 0.08 + CGFloat(i % 3) * f + f * 0.11, y: side * 0.08 + CGFloat(i / 3) * f + f * 0.11)
					.onTapGesture { onField(move) }
					.accessibilityLabel(fieldLabel(i, owner))
				}
			}
			.frame(width: side, height: side)
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.aspectRatio(1, contentMode: .fit)
	}

	private func fieldLabel(_ i: Int, _ owner: Mark) -> String {
		let mark = owner == .cross ? "cross" : (owner == .ring ? "ring" : "empty")
		return "\(XoriaChatLands.places[i]) field, \(mark)"
	}
}

struct XoriaChatView: View {
	@ObservedObject var model: XoriaChatModel

	var body: some View {
		ZStack {
			XoriaChatColors.ground.ignoresSafeArea()
			if let game = model.game, model.expanded {
				play(game)
			} else {
				compact
			}
		}
		.foregroundStyle(XoriaChatColors.cream)
	}

	private var compact: some View {
		HStack(spacing: 16) {
			Image("World").resizable().scaledToFit().frame(width: 96, height: 96)
				.clipShape(RoundedRectangle(cornerRadius: 12))
			VStack(alignment: .leading, spacing: 8) {
				Text("Xoria").font(.title2.weight(.bold))
				if let game = model.game {
					Text(headline(game)).font(.subheadline).foregroundStyle(XoriaChatColors.muted)
					Button(model.myTurn ? "Play your move" : "Look at the board") { model.expand() }
						.buttonStyle(.borderedProminent).tint(XoriaChatColors.cross)
				} else {
					Text("Ultimate tic tac toe across nine lands. Win three lands in a row.")
						.font(.subheadline).foregroundStyle(XoriaChatColors.muted)
					Button("Start a game") { model.start() }
						.buttonStyle(.borderedProminent).tint(XoriaChatColors.cross)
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
			return b.sentTo >= 0 ? "Your move: sent to the \(XoriaChatLands.places[b.sentTo])" : "Your move: play anywhere"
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
					.tint(XoriaChatColors.label)
				}
				Spacer()
				Text(headline(game)).font(.headline)
				Spacer()
			}
			if let land = model.land {
				XoriaChatLand(board: b, land: land, picked: model.picked, canPlay: model.myTurn) { model.tapField($0) }
			} else {
				XoriaChatWorld(board: b, glow: glow, picked: model.picked) { model.tapLand($0) }
			}
			if model.myTurn {
				Button {
					model.sendPicked()
				} label: {
					Text(model.picked == nil ? (model.land == nil ? "Pick a glowing land" : "Pick a field") : "Send")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.tint(XoriaChatColors.cross)
				.disabled(model.picked == nil)
			}
		}
		.padding(16)
	}
}

/// The picture on the bubble: the world with every mark and the last move.
enum XoriaChatPicture {
	@MainActor
	static func render(_ game: ChatGame) -> UIImage? {
		let b = game.board
		let view = ZStack {
			XoriaChatColors.ground
			XoriaChatWorld(board: b, glow: b.isOver ? [] : b.playableLands, picked: nil, onLand: nil)
				.padding(18)
		}
		.frame(width: 480, height: 480)
		let renderer = ImageRenderer(content: view)
		renderer.scale = 2
		return renderer.uiImage
	}
}
