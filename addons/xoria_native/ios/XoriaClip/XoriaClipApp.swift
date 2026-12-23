// Xoria's App Clip (issue #311): a friend's invite link opens it without
// installing the game. It joins the friend's online game through the relay
// with XoriaKit's FarGame and plays it on the joined world map, the same
// board as the iMessage game (XoriaShared). At the end it offers the full
// game. Godot can't run in an App Clip (size, and no low-level sockets), so
// this is native SwiftUI.

import StoreKit
import SwiftUI

@main
struct XoriaClipApp: App {
	@StateObject private var model = XoriaClipModel()
	@Environment(\.scenePhase) private var phase

	var body: some Scene {
		WindowGroup {
			XoriaClipView(model: model)
				.onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
					if let url = activity.webpageURL {
						model.open(url)
					}
				}
				.onChange(of: phase) { _, now in
					model.active(now == .active)
				}
		}
	}
}

/// The game and its socket to the relay.
@MainActor
final class XoriaClipModel: ObservableObject {
	enum Problem: Equatable {
		/// The code is gone or full: the invite can't be used.
		case ended
		/// No connection; trying again.
		case offline
		/// The same player opened the game somewhere else.
		case elsewhere
	}

	@Published var name: String
	@Published private(set) var from = ""
	@Published private(set) var code = ""
	@Published private(set) var game: FarGame?
	@Published private(set) var problem: Problem?
	/// The land flown into, or nil for the whole world.
	@Published var land: Int?
	/// The move picked but not placed yet.
	@Published var picked: Int?
	/// Bumped when the game changes, so the screen redraws.
	@Published private(set) var turn = 0

	private let me: String
	private var socket: URLSessionWebSocketTask?
	private var retry = 1.0
	private var isActive = true
	private var seenMoves = -1

	init() {
		let saved = UserDefaults.standard
		if let id = saved.string(forKey: "id"), !id.isEmpty {
			me = id
		} else {
			me = FarGame.newId()
			saved.set(me, forKey: "id")
		}
		name = saved.string(forKey: "name") ?? ""
	}

	var hasInvite: Bool { !code.isEmpty }

	/// An invite link: https://xoria.omniship.dev/?join=CODE&from=NAME.
	func open(_ url: URL) {
		guard let invite = FarGame.invite(from: url), invite.code != code else {
			return
		}
		close()
		code = invite.code
		from = invite.from
		game = nil
		problem = nil
		if !cleanName.isEmpty {
			join()
		}
	}

	var cleanName: String {
		String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FarGame.maxName))
	}

	/// Joins the friend's code with this player's name.
	func join() {
		guard hasInvite, !cleanName.isEmpty else {
			return
		}
		UserDefaults.standard.set(cleanName, forKey: "name")
		if game == nil {
			game = FarGame(me: me, name: cleanName)
		}
		connect()
	}

	func active(_ now: Bool) {
		isActive = now
		if now {
			if game != nil && socket == nil && problem != .ended && problem != .elsewhere {
				connect()
			}
		} else {
			close()
		}
	}

	// MARK: Playing

	var friend: String {
		let n = game?.friendName ?? ""
		return n.isEmpty ? (from.isEmpty ? "Your friend" : from) : n
	}

	func tapLand(_ l: Int) {
		guard let g = game else {
			return
		}
		if g.board.playableLands.contains(l) || !g.isMyTurn {
			land = l
			picked = nil
		}
	}

	func tapField(_ move: Int) {
		guard let g = game, g.isMyTurn, g.board.isLegal(move) else {
			return
		}
		picked = picked == move ? nil : move
	}

	func place() {
		guard let g = game, let move = picked, g.play(move) else {
			return
		}
		picked = nil
		changed()
	}

	func resign() {
		game?.resign()
		changed()
	}

	func askAgain() {
		game?.askAgain()
		changed()
	}

	// MARK: The relay

	private func connect() {
		guard let g = game, socket == nil, isActive,
			let url = FarGame.roomURL(code: code, me: me, name: g.name)
		else {
			return
		}
		let task = URLSession.shared.webSocketTask(with: url)
		socket = task
		task.resume()
		Task { await listen(task) }
		Task { await keepAlive(task) }
	}

	private func listen(_ task: URLSessionWebSocketTask) async {
		while true {
			guard let message = try? await task.receive() else {
				break
			}
			if case .string(let text) = message {
				game?.received(text)
				retry = 1
				problem = nil
				changed()
			}
		}
		closed(task)
	}

	/// Cloudflare closes a socket that stays quiet too long.
	private func keepAlive(_ task: URLSessionWebSocketTask) async {
		while socket === task {
			try? await Task.sleep(for: .seconds(30))
			if socket === task {
				task.sendPing { _ in }
			}
		}
	}

	private func closed(_ task: URLSessionWebSocketTask) {
		guard socket === task else {
			return
		}
		socket = nil
		switch task.closeCode.rawValue {
		case 4004, 4009, 4029:
			problem = .ended
		case 4000:
			problem = .elsewhere
		default:
			guard isActive else {
				return
			}
			problem = .offline
			let wait = retry
			retry = min(retry * 2, 30)
			Task {
				try? await Task.sleep(for: .seconds(wait))
				connect()
			}
		}
	}

	private func close() {
		let task = socket
		socket = nil
		task?.cancel(with: .goingAway, reason: nil)
	}

	/// Sends what the game queued and redraws.
	private func changed() {
		if let g = game, let task = socket {
			for text in g.outbox {
				task.send(.string(text)) { _ in }
			}
			g.outbox = []
		}
		if let g = game, g.state != .playing || (land != nil && !g.isMyTurn && picked != nil) {
			picked = nil
		}
		// A new move: fly to the land this player is sent to.
		if let g = game, g.board.moves.count != seenMoves {
			seenMoves = g.board.moves.count
			if g.isMyTurn {
				land = g.board.sentTo >= 0 ? g.board.sentTo : nil
			}
		}
		turn += 1
	}
}
