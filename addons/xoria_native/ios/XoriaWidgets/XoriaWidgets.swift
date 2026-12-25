// Xoria's widgets (issues #297, #302 and #304, and the widgets plan in
// docs/design).
//
// This folder is an iPhone and iPad app extension. Godot can't make one, so
// CI adds it to the exported Xcode project with tools/ios/add_targets.rb, and
// Xcode builds it beside the game and embeds it in the app. It never runs
// Godot: it reads what the game last wrote to the shared App Group
// (widgets.json, written by game/widget_feed.gd through XoriaNative) and
// draws it with SwiftUI.
//
// Two widgets:
// - Your move: the online game that waits on you (else the latest one), drawn
//   on the nine lands joined as one world. Small shows who holds each land and
//   where you were sent; medium and large add every mark. Lock Screen sizes
//   show the land you were sent to and how many games wait on you.
// - Your record: wins, losses and ties, lands won and achievements.
//
// A tap opens the game: xoria://game?id=<id> goes straight to that game,
// xoria://achievements to Achievements. Nothing is played inside a widget.
//
// The pictures (Assets.xcassets) are drawn by tools/widgets/make_pictures.py.

import SwiftUI
import WidgetKit

/// Where the game and its widgets meet: the App Group both are signed into.
enum XoriaShared {
	static let appGroup = "group.dev.omniship.xoria"
	static let fileName = "widgets.json"

	/// What the game last wrote, or nil when it hasn't written yet.
	static func load() -> XoriaSnapshot? {
		guard
			let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup),
			let data = try? Data(contentsOf: folder.appendingPathComponent(fileName))
		else {
			return nil
		}
		return XoriaSnapshot.parse(data)
	}
}

// MARK: - What the game wrote

struct XoriaGame {
	var id: String
	var friend: String
	/// "x" or "o": the player's own mark in this game.
	var mark: String
	var myTurn: Bool
	/// 81 characters, land by land and field by field: "." "x" "o".
	var cells: [Character]
	/// 9 characters for who holds each land: "." open, "x", "o", "t" a tie.
	var lands: [Character]
	/// The last move (land * 9 + field), or -1.
	var last: Int
	/// The land the next move must be in, or -1 for anywhere.
	var sentTo: Int
}

struct XoriaStats {
	var wins = 0
	var losses = 0
	var ties = 0
	var lands = 0
	var achievements = 0
	var achievementsOf = 0
}

struct XoriaSnapshot {
	var games: [XoriaGame] = []
	var waiting = 0
	var stats = XoriaStats()

	static func parse(_ data: Data) -> XoriaSnapshot? {
		guard
			let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
			root["format"] as? String == "xoria-widgets"
		else {
			return nil
		}
		var snap = XoriaSnapshot()
		for item in root["games"] as? [[String: Any]] ?? [] {
			let cells = Array(item["cells"] as? String ?? "")
			let lands = Array(item["lands"] as? String ?? "")
			guard cells.count == 81, lands.count == 9 else {
				continue
			}
			snap.games.append(XoriaGame(
				id: item["id"] as? String ?? "",
				friend: item["friend"] as? String ?? "",
				mark: item["mark"] as? String ?? "x",
				myTurn: item["my_turn"] as? Bool ?? false,
				cells: cells,
				lands: lands,
				last: (item["last"] as? NSNumber)?.intValue ?? -1,
				sentTo: (item["sent_to"] as? NSNumber)?.intValue ?? -1))
		}
		snap.waiting = (root["waiting"] as? NSNumber)?.intValue ?? 0
		if let s = root["stats"] as? [String: Any] {
			let n = { (key: String) in (s[key] as? NSNumber)?.intValue ?? 0 }
			snap.stats = XoriaStats(wins: n("wins"), losses: n("losses"), ties: n("ties"),
				lands: n("lands"), achievements: n("achievements"), achievementsOf: n("achievements_of"))
		}
		return snap
	}

	/// How many games wait on the player.
	var myTurns: Int {
		games.filter { $0.myTurn }.count
	}

	/// A game for the gallery, before the game has written anything.
	static let sample: XoriaSnapshot = {
		var snap = XoriaSnapshot()
		let cells = "xxx.o.o..o...x......x.o....x.......oo.o.x...o....o...xxoxxooxox.x..o....ox..o...o"
		snap.games = [XoriaGame(id: "", friend: "Sunny Cloud", mark: "o", myTurn: true,
			cells: Array(cells), lands: Array("x.....t.o"), last: 38, sentTo: 2)]
		snap.waiting = 1
		snap.stats = XoriaStats(wins: 24, losses: 11, ties: 3, lands: 147, achievements: 9, achievementsOf: 18)
		return snap
	}()
}

// MARK: - The lands

enum XoriaLands {
	/// Lands go by where they sit on the board, as in the game (game/ui/hud.gd
	/// PLACES): place names are for the team only and never shown.
	static let places = ["top left", "top", "top right", "left", "middle", "right",
		"bottom left", "bottom", "bottom right"]
	/// The pictures, in board order: top row left to right, then the middle
	/// and bottom rows.
	static let pictures = ["LandPineWood", "LandSnowyRidge", "LandCliffFalls", "LandRustWastes",
		"LandVillageGreen", "LandPirateCove", "LandBlossomHills", "LandJungleFalls", "LandStandingStones"]

	static func place(_ land: Int) -> String {
		places.indices.contains(land) ? places[land] : ""
	}

	/// Where the player's move goes, in a few words.
	static func whereTo(_ game: XoriaGame) -> String {
		if !game.myTurn {
			return "Their move"
		}
		return game.sentTo >= 0 ? "Sent to the \(place(game.sentTo))" : "Play anywhere"
	}

	static func link(_ game: XoriaGame?) -> URL {
		guard let game = game, !game.id.isEmpty,
			let id = game.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
		else {
			return URL(string: "xoria://")!
		}
		return URL(string: "xoria://game?id=\(id)")!
	}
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
struct XoriaMark: View {
	var mark: Character
	var big = false

	var body: some View {
		GeometryReader { geo in
			let s = min(geo.size.width, geo.size.height)
			if mark == "x" {
				Path { p in
					let a = s * 0.2, b = s * 0.8
					p.move(to: CGPoint(x: a, y: a))
					p.addLine(to: CGPoint(x: b, y: b))
					p.move(to: CGPoint(x: b, y: a))
					p.addLine(to: CGPoint(x: a, y: b))
				}
				.stroke(big ? XoriaColors.cross : XoriaColors.crossInk,
					style: StrokeStyle(lineWidth: s * 0.15, lineCap: .round))
			} else {
				Circle()
					.inset(by: s * 0.22)
					.stroke(big ? XoriaColors.ring : XoriaColors.ringInk, lineWidth: s * 0.13)
			}
		}
		.aspectRatio(1, contentMode: .fit)
	}
}

/// The nine lands as one world, with who holds each land, where the player
/// was sent and, when there is room, every mark.
struct XoriaWorldBoard: View {
	var game: XoriaGame
	var fieldMarks: Bool
	/// The world underneath: the Live Activity needs its own, smaller one.
	var picture = "World"

	var body: some View {
		GeometryReader { geo in
			let size = min(geo.size.width, geo.size.height)
			let r = size / 3
			ZStack(alignment: .topLeading) {
				Image(picture).resizable().interpolation(.high).frame(width: size, height: size)
				ForEach(0..<9, id: \.self) { land in
					landLayer(land, r: r)
						.frame(width: r, height: r)
						.offset(x: CGFloat(land % 3) * r, y: CGFloat(land / 3) * r)
				}
			}
			.frame(width: size, height: size)
			.clipShape(RoundedRectangle(cornerRadius: size * 0.113, style: .continuous))
		}
		.aspectRatio(1, contentMode: .fit)
	}

	@ViewBuilder
	private func landLayer(_ land: Int, r: CGFloat) -> some View {
		let owner = game.lands[land]
		let glowing = game.myTurn && owner == "." && (game.sentTo == land || game.sentTo < 0)
		ZStack {
			if owner != "." {
				Color.black.opacity(0.42)
			}
			if owner == "x" || owner == "o" {
				XoriaMark(mark: owner, big: true)
					.frame(width: r * 0.74, height: r * 0.74)
					.shadow(color: .black.opacity(0.5), radius: 2, y: 1)
			} else if fieldMarks {
				fields(land, r: r)
			}
			if glowing {
				RoundedRectangle(cornerRadius: r * 0.12, style: .continuous)
					.strokeBorder(XoriaColors.cream, lineWidth: max(1.5, r * 0.03))
					.shadow(color: XoriaColors.cream.opacity(0.9), radius: r * 0.08)
			}
		}
	}

	private func fields(_ land: Int, r: CGFloat) -> some View {
		// The fields sit on the land's ground, a little below its middle.
		let w = r * 0.88 / 3, h = r * 0.72 / 3
		// On a small board (small and medium widgets) the marks take nearly the whole
		// field, or they can't be seen.
		let d = min(w, h) * (r < 50 ? 0.96 : 0.62)
		return ZStack(alignment: .topLeading) {
			ForEach(0..<9, id: \.self) { field in
				let i = land * 9 + field
				let c = game.cells[i]
				if c == "x" || c == "o" {
					ZStack {
						Circle().fill(i == game.last ? Color(red: 1, green: 0.95, blue: 0.86) : XoriaColors.cream.opacity(0.85))
						XoriaMark(mark: c).frame(width: d * 0.8, height: d * 0.8)
					}
					.frame(width: d, height: d)
					.offset(x: r * 0.06 + CGFloat(field % 3) * w + (w - d) / 2,
						y: r * 0.14 + CGFloat(field / 3) * h + (h - d) / 2)
				}
			}
		}
		.frame(width: r, height: r, alignment: .topLeading)
	}
}

// MARK: - Your move

struct XoriaEntry: TimelineEntry {
	let date: Date
	let snapshot: XoriaSnapshot?
}

struct XoriaProvider: TimelineProvider {
	func placeholder(in context: Context) -> XoriaEntry {
		XoriaEntry(date: Date(), snapshot: .sample)
	}

	func getSnapshot(in context: Context, completion: @escaping (XoriaEntry) -> Void) {
		completion(XoriaEntry(date: Date(), snapshot: context.isPreview ? (XoriaShared.load() ?? .sample) : XoriaShared.load()))
	}

	func getTimeline(in context: Context, completion: @escaping (Timeline<XoriaEntry>) -> Void) {
		// Nothing changes on its own: the game asks for a reload when it writes.
		completion(Timeline(entries: [XoriaEntry(date: Date(), snapshot: XoriaShared.load())], policy: .never))
	}
}

struct XoriaTurnWidget: Widget {
	let kind = "XoriaTurn"

	var body: some WidgetConfiguration {
		StaticConfiguration(kind: kind, provider: XoriaProvider()) { entry in
			XoriaTurnView(snapshot: entry.snapshot)
		}
		.configurationDisplayName("Your move")
		.description("Your online games, on the nine lands.")
		.supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
			.accessoryCircular, .accessoryRectangular, .accessoryInline])
	}
}

struct XoriaTurnView: View {
	@Environment(\.widgetFamily) private var family
	var snapshot: XoriaSnapshot?

	private var game: XoriaGame? { snapshot?.games.first }

	var body: some View {
		content
			.widgetURL(XoriaLands.link(game))
			.containerBackground(for: .widget) {
				XoriaColors.ground
			}
	}

	@ViewBuilder
	private var content: some View {
		switch family {
		case .accessoryInline:
			if let game = game, game.myTurn {
				Text("Your move vs \(game.friend)")
			} else {
				Text("Xoria: no moves waiting")
			}
		case .accessoryCircular:
			ZStack {
				AccessoryWidgetBackground()
				VStack(spacing: 0) {
					Image(systemName: "number").font(.system(size: 14, weight: .semibold))
					Text("\(snapshot?.myTurns ?? 0)").font(.system(size: 20, weight: .bold))
				}
			}
		case .accessoryRectangular:
			if let game = game {
				HStack(spacing: 8) {
					Image(XoriaLands.pictures[max(0, game.sentTo)])
						.resizable().scaledToFit().frame(width: 40, height: 40)
						.widgetAccentable()
					VStack(alignment: .leading, spacing: 0) {
						Text(game.myTurn ? "Your move" : "Their move").font(.headline)
						Text(game.myTurn ? XoriaLands.whereTo(game) : game.friend).font(.caption)
						Text(game.friend).font(.caption2).opacity(game.myTurn ? 0.8 : 0)
					}
				}
			} else {
				Text("No moves waiting").font(.headline)
			}
		case .systemSmall:
			if let game = game {
				VStack(spacing: 6) {
					XoriaWorldBoard(game: game, fieldMarks: true)
					Text("vs \(game.friend)").font(.caption.weight(.semibold)).foregroundStyle(XoriaColors.cream).lineLimit(1)
				}
			} else {
				empty
			}
		case .systemMedium:
			if let game = game {
				HStack(spacing: 14) {
					XoriaWorldBoard(game: game, fieldMarks: true)
					VStack(alignment: .leading, spacing: 2) {
						label(game)
						Text("vs \(game.friend)").font(.headline).foregroundStyle(XoriaColors.cream).lineLimit(1)
						Text(XoriaLands.whereTo(game)).font(.footnote).foregroundStyle(XoriaColors.muted)
						Spacer(minLength: 0)
						more
					}
					Spacer(minLength: 0)
				}
			} else {
				empty
			}
		default:
			if let game = game {
				VStack(spacing: 10) {
					HStack {
						label(game)
						Spacer()
						Text("vs \(game.friend)").font(.footnote.weight(.semibold)).foregroundStyle(XoriaColors.muted).lineLimit(1)
					}
					XoriaWorldBoard(game: game, fieldMarks: true)
					more
				}
			} else {
				empty
			}
		}
	}

	private func label(_ game: XoriaGame) -> some View {
		Text(game.myTurn ? "Your move" : "Their move")
			.font(.caption.weight(.semibold))
			.textCase(.uppercase)
			.foregroundStyle(XoriaColors.label)
			.lineLimit(1)
	}

	@ViewBuilder
	private var more: some View {
		let others = (snapshot?.games.count ?? 1) - 1 + (snapshot?.waiting ?? 0)
		if others > 0 {
			Text("+\(others) more").font(.caption2).foregroundStyle(XoriaColors.muted)
		}
	}

	private var empty: some View {
		VStack(alignment: .leading, spacing: 4) {
			Text("Xoria").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(XoriaColors.label)
			Spacer(minLength: 0)
			Image("World").resizable().scaledToFit().frame(maxHeight: 64)
			Spacer(minLength: 0)
			Text("No moves waiting").font(.subheadline.weight(.semibold)).foregroundStyle(XoriaColors.cream)
			Text("Tap to play").font(.caption).foregroundStyle(XoriaColors.muted)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

// MARK: - Your record

struct XoriaRecordWidget: Widget {
	let kind = "XoriaRecord"

	var body: some WidgetConfiguration {
		StaticConfiguration(kind: kind, provider: XoriaProvider()) { entry in
			XoriaRecordView(stats: (entry.snapshot ?? XoriaSnapshot()).stats)
		}
		.configurationDisplayName("Your record")
		.description("Wins, lands won and achievements.")
		.supportedFamilies([.systemSmall])
	}
}

struct XoriaRecordView: View {
	var stats: XoriaStats

	var body: some View {
		VStack(alignment: .leading, spacing: 3) {
			Text("Your record").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(XoriaColors.label)
			HStack(alignment: .firstTextBaseline, spacing: 5) {
				Text("\(stats.wins)").font(.system(size: 34, weight: .bold))
				Text(stats.wins == 1 ? "win" : "wins").font(.subheadline.weight(.semibold))
			}
			.foregroundStyle(XoriaColors.cream)
			Text("\(stats.losses) \(stats.losses == 1 ? "loss" : "losses") · \(stats.ties) \(stats.ties == 1 ? "tie" : "ties")")
				.font(.footnote).foregroundStyle(XoriaColors.muted)
			Divider().overlay(XoriaColors.muted.opacity(0.3)).padding(.vertical, 4)
			Text("\(stats.lands) lands won").font(.footnote.weight(.medium)).foregroundStyle(XoriaColors.cream)
			Text("\(stats.achievements) of \(stats.achievementsOf) achievements").font(.footnote.weight(.medium))
				.foregroundStyle(XoriaColors.cream).lineLimit(1).minimumScaleFactor(0.8)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.widgetURL(URL(string: "xoria://achievements"))
		.containerBackground(for: .widget) {
			XoriaColors.ground
		}
	}
}

@main
struct XoriaWidgets: WidgetBundle {
	var body: some Widget {
		XoriaTurnWidget()
		XoriaRecordWidget()
		XoriaLiveWidget()
	}
}
