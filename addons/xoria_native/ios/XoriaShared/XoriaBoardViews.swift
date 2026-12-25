// The board as the native surfaces draw it (the iMessage game and the App
// Clip): the joined world with every mark, as on the widgets, the lands you
// may play in glowing, and one land up close with nine fields to tap.
// Shared by tools/ios/add_targets.rb, so each target builds its own copy.

import SwiftUI

enum XoriaLands {
	/// Lands go by where they sit on the board; place names are for the team
	/// only and never shown.
	static let places = ["top left", "top", "top right", "left", "middle", "right",
		"bottom left", "bottom", "bottom right"]
	static let pictures = ["LandPineWood", "LandSnowyRidge", "LandCliffFalls", "LandRustWastes",
		"LandVillageGreen", "LandPirateCove", "LandBlossomHills", "LandJungleFalls", "LandStandingStones"]
	/// Each land up close, a square piece of the joined world, for the land
	/// view (tools/widgets/make_pictures.py).
	static let closeUps = pictures.map { "Close" + $0.dropFirst(4) }
}

enum XoriaColors {
	static let cream = Color(red: 1.0, green: 0.97, blue: 0.93)
	static let label = Color(red: 1.0, green: 0.91, blue: 0.76)
	static let muted = Color(red: 0.90, green: 0.85, blue: 0.78)
	static let ground = Color(red: 0.12, green: 0.094, blue: 0.07)
	static let cross = Color(red: 0.33, green: 0.78, blue: 1.0)
	static let ring = Color(red: 1.0, green: 0.63, blue: 0.30)
	static let crossInk = Color(red: 0.18, green: 0.56, blue: 0.82)
	static let ringInk = Color(red: 0.91, green: 0.47, blue: 0.16)
}

/// A cross or a ring, drawn to fit its frame.
struct XoriaMarkView: View {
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
					.stroke(big ? XoriaColors.cross : XoriaColors.crossInk,
						style: StrokeStyle(lineWidth: s * 0.15, lineCap: .round))
				} else if mark == .ring {
					Circle()
						.inset(by: s * 0.22)
						.stroke(big ? XoriaColors.ring : XoriaColors.ringInk, lineWidth: s * 0.13)
				}
			}
			.opacity(faint ? 0.55 : 1)
		}
		.aspectRatio(1, contentMode: .fit)
	}
}

/// The nine lands as one world with every mark; the lands the player may
/// play in glow. Tapping a land calls onLand.
struct XoriaWorldView: View {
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
						.frame(width: cell, height: cell, alignment: .topLeading)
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
				XoriaMarkView(mark: owner, big: true)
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
							Circle().fill(move == board.lastMove ? XoriaColors.cream : XoriaColors.cream.opacity(0.85))
							XoriaMarkView(mark: mark, faint: move == picked).padding(d * 0.14)
						}
						.frame(width: d, height: d)
						.offset(x: cell * 0.06 + CGFloat(f % 3) * fw + (fw - d) / 2,
							y: cell * 0.14 + CGFloat(f / 3) * fh + (fh - d) / 2)
					}
				}
			}
			if glow.contains(l) {
				RoundedRectangle(cornerRadius: 10)
					.strokeBorder(XoriaColors.cream, lineWidth: 2.5)
					.shadow(color: XoriaColors.cream.opacity(0.9), radius: 7)
			}
		}
		.contentShape(Rectangle())
		.onTapGesture { onLand?(l) }
	}
}

/// One land up close: its picture and nine big fields to tap.
struct XoriaLandView: View {
	var board: Board
	var land: Int
	var picked: Int?
	var canPlay: Bool
	var onField: (Int) -> Void

	var body: some View {
		GeometryReader { geo in
			let side = min(geo.size.width, geo.size.height)
			// The nine fields sit in a 3x3 grid inside the picture's edge.
			let inset = side * 0.06
			let cell = (side - inset * 2) / 3
			let d = cell * 0.74
			ZStack(alignment: .topLeading) {
				Image(XoriaLands.closeUps[land]).resizable().scaledToFill()
					.frame(width: side, height: side)
				ForEach(0..<9, id: \.self) { i in
					let move = land * 9 + i
					let owner = move == picked ? board.toMove : board.fieldOwner(land: land, field: i)
					let open = canPlay && board.isLegal(move)
					ZStack {
						Circle().fill(XoriaColors.cream.opacity(owner != .none ? 0.92 : (open ? 0.38 : 0.2)))
						if owner == .none {
							// A thin dark edge round the cream one, so the field shows on snow too.
							Circle().stroke(Color(red: 0.16, green: 0.12, blue: 0.08).opacity(0.22), lineWidth: 1)
							Circle().strokeBorder(XoriaColors.cream.opacity(open ? 0.9 : 0.55), lineWidth: 1.5)
						} else {
							XoriaMarkView(mark: owner, faint: move == picked).padding(d * 0.2)
						}
						if move == board.lastMove {
							Circle().strokeBorder(XoriaColors.label, lineWidth: 2.5)
						}
					}
					.frame(width: d, height: d)
					.shadow(color: .black.opacity(0.25), radius: 2, y: 1)
					.offset(x: inset + CGFloat(i % 3) * cell + (cell - d) / 2,
						y: inset + CGFloat(i / 3) * cell + (cell - d) / 2)
					.onTapGesture { onField(move) }
					.accessibilityLabel(fieldLabel(i, owner))
				}
			}
			.frame(width: side, height: side)
			.clipShape(RoundedRectangle(cornerRadius: side * 0.1))
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.aspectRatio(1, contentMode: .fit)
	}

	private func fieldLabel(_ i: Int, _ owner: Mark) -> String {
		let mark = owner == .cross ? "cross" : (owner == .ring ? "ring" : "empty")
		return "\(XoriaLands.places[i]) field, \(mark)"
	}
}
