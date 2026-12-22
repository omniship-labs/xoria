// The iMessage game (issue #308): Xoria played in a Messages chat, each move
// a bubble showing the board. The game travels in the bubble's URL
// (ChatGame, from XoriaKit, whose files CI copies in beside these), so it
// needs no server and no account. Messages hands each player an id of their
// own in this chat and app, and shows names for them in captions ("$id").

import Messages
import SwiftUI
import UIKit

final class MessagesViewController: MSMessagesAppViewController {
	private let model = XoriaChatModel()
	private var host: UIHostingController<XoriaChatView>?

	override func viewDidLoad() {
		super.viewDidLoad()
		model.send = { [weak self] game, image in self?.send(game, image: image) }
		model.expand = { [weak self] in self?.requestPresentationStyle(.expanded) }
		let host = UIHostingController(rootView: XoriaChatView(model: model))
		addChild(host)
		host.view.translatesAutoresizingMaskIntoConstraints = false
		host.view.backgroundColor = .clear
		view.addSubview(host.view)
		NSLayoutConstraint.activate([
			host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
			host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
			host.view.topAnchor.constraint(equalTo: view.topAnchor),
			host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
		])
		host.didMove(toParent: self)
		self.host = host
	}

	override func willBecomeActive(with conversation: MSConversation) {
		super.willBecomeActive(with: conversation)
		load(conversation)
	}

	override func didSelect(_ message: MSMessage, conversation: MSConversation) {
		super.didSelect(message, conversation: conversation)
		load(conversation)
	}

	override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
		super.willTransition(to: presentationStyle)
		model.expanded = presentationStyle != .compact
	}

	private func load(_ conversation: MSConversation) {
		model.me = conversation.localParticipantIdentifier.uuidString
		model.expanded = presentationStyle != .compact
		if let url = conversation.selectedMessage?.url, let game = ChatGame(url: url) {
			model.open(game)
		} else {
			model.open(nil)
		}
	}

	/// Sends the game as a bubble that takes the place of the last one (one
	/// session per game), then goes back to the keyboard.
	private func send(_ game: ChatGame, image: UIImage?) {
		guard let conversation = activeConversation else {
			return
		}
		let session = conversation.selectedMessage?.session ?? MSSession()
		let message = MSMessage(session: session)
		message.url = game.url
		let layout = MSMessageTemplateLayout()
		layout.image = image
		layout.caption = XoriaChatText.caption(game)
		layout.subcaption = XoriaChatText.subcaption(game)
		message.layout = layout
		message.summaryText = XoriaChatText.summary(game)
		conversation.send(message) { [weak self] error in
			if error != nil {
				// Not allowed to send straight away: leave it in the box for
				// the player to send.
				conversation.insert(message)
			}
			DispatchQueue.main.async { self?.dismiss() }
		}
	}
}

/// What the bubble says. "$<id>" is the participant's name as Messages shows
/// it to whoever reads the bubble ("You" for themselves).
enum XoriaChatText {
	static func caption(_ game: ChatGame) -> String {
		let b = game.board
		switch b.winner {
		case .none:
			let next = game.toMoveParticipant
			return next.isEmpty ? "Xoria · Tap to answer" : "Xoria · Next: $\(next)"
		case .tied:
			return "Xoria · A tie"
		default:
			let winner = b.winner == .cross ? game.cross : game.ring
			return "Xoria · $\(winner) won"
		}
	}

	static func subcaption(_ game: ChatGame) -> String {
		let b = game.board
		if b.isOver {
			return "\(b.moves.count) moves"
		}
		if b.moves.isEmpty {
			return "A new game. Play anywhere"
		}
		return b.sentTo >= 0 ? "Sent to the \(XoriaChatLands.places[b.sentTo])" : "Play anywhere"
	}

	static func summary(_ game: ChatGame) -> String {
		game.board.isOver ? "Xoria: game over" : "Xoria: a move"
	}
}
