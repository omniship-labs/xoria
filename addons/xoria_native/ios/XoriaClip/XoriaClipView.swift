// The App Clip's screens: the friend's invite, this player's name, waiting
// for the friend, the game on the joined world map (XoriaShared's board
// views: tap a glowing land to fly in, tap a field, then Place), and the end,
// with the full game offered.

import StoreKit
import SwiftUI

struct XoriaClipView: View {
	@ObservedObject var model: XoriaClipModel
	@State private var giveUp = false
	@State private var getGame = false

	var body: some View {
		ZStack {
			XoriaColors.ground.ignoresSafeArea()
			VStack(spacing: 16) {
				content
			}
			.padding(20)
			.frame(maxWidth: 560)
		}
		.foregroundStyle(XoriaColors.cream)
		.tint(XoriaColors.cross)
		.appStoreOverlay(isPresented: $getGame) {
			SKOverlay.AppClipConfiguration(position: .bottom)
		}
	}

	@ViewBuilder
	private var content: some View {
		if !model.hasInvite {
			welcome("Open a friend's invite link to play.")
		} else if model.game == nil {
			nameScreen
		} else if let game = model.game {
			gameScreen(game)
		}
	}

	private func welcome(_ line: String) -> some View {
		VStack(spacing: 16) {
			Spacer()
			Image("World").resizable().scaledToFit().frame(maxWidth: 260)
				.clipShape(RoundedRectangle(cornerRadius: 28))
			Text("Xoria").font(.largeTitle.weight(.bold))
			Text(line).multilineTextAlignment(.center).foregroundStyle(XoriaColors.muted)
			Spacer()
		}
	}

	private var nameScreen: some View {
		VStack(spacing: 16) {
			Spacer()
			Image("World").resizable().scaledToFit().frame(maxWidth: 220)
				.clipShape(RoundedRectangle(cornerRadius: 24))
			Text("\(model.from.isEmpty ? "A friend" : model.from) wants to play")
				.font(.title2.weight(.bold)).multilineTextAlignment(.center)
			Text("Ultimate tic tac toe across nine lands. Win three lands in a row.")
				.multilineTextAlignment(.center).foregroundStyle(XoriaColors.muted)
			TextField("Your name", text: $model.name)
				.textFieldStyle(.roundedBorder)
				.foregroundStyle(.primary)
				.textInputAutocapitalization(.words)
				.submitLabel(.join)
				.onSubmit { model.join() }
			Button {
				model.join()
			} label: {
				Text("Play").frame(maxWidth: .infinity)
			}
			.buttonStyle(.borderedProminent)
			.controlSize(.large)
			.disabled(model.cleanName.isEmpty)
			Spacer()
		}
	}

	@ViewBuilder
	private func gameScreen(_ game: FarGame) -> some View {
		let _ = model.turn
		if let line = problemLine {
			Text(line).font(.footnote).foregroundStyle(XoriaColors.muted).multilineTextAlignment(.center)
		}
		switch game.state {
		case .waiting, .inviting:
			welcome(waitingLine(game))
		case .declined:
			welcome("\(model.friend) can't play right now.")
			Button("Ask again") { model.askAgain() }.buttonStyle(.borderedProminent)
		case .playing, .ended:
			board(game)
		}
	}

	private var problemLine: String? {
		switch model.problem {
		case .ended: return "This invite has ended. Ask your friend for a new link."
		case .offline: return "No connection. Trying again…"
		case .elsewhere: return "This game is open somewhere else."
		case nil: return nil
		}
	}

	private func waitingLine(_ game: FarGame) -> String {
		if game.friendId.isEmpty {
			return "Joining \(model.friend)…"
		}
		return game.friendOnline ? "Asking \(model.friend) to play…"
			: "\(model.friend) isn't in Xoria right now. They'll see your invite when they open it."
	}

	private func headline(_ game: FarGame) -> String {
		let b = game.board
		if case .ended(let winner) = game.state {
			if winner == .tied {
				return "A tie"
			}
			return winner == game.myMark ? "You won" : "\(model.friend) won"
		}
		if game.isMyTurn {
			if b.moves.isEmpty || b.sentTo < 0 {
				return "Your move: play anywhere"
			}
			return "Your move: sent to the \(XoriaLands.places[b.sentTo])"
		}
		return "\(model.friend)'s move"
	}

	private func board(_ game: FarGame) -> some View {
		let b = game.board
		let glow = game.isMyTurn ? b.playableLands : []
		let over = game.state != .playing
		return VStack(spacing: 14) {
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
				if !over {
					Menu {
						Button("Give up", role: .destructive) { giveUp = true }
					} label: {
						Image(systemName: "ellipsis.circle").accessibilityLabel("More")
					}
					.tint(XoriaColors.label)
				}
			}
			HStack(spacing: 8) {
				XoriaMarkView(mark: game.myMark).frame(width: 22, height: 22)
				Text("You").font(.subheadline)
				Text("against").font(.subheadline).foregroundStyle(XoriaColors.muted)
				XoriaMarkView(mark: game.myMark.other).frame(width: 22, height: 22)
				Text(model.friend).font(.subheadline).lineLimit(1)
			}
			if let land = model.land {
				XoriaLandView(board: b, land: land, picked: model.picked, canPlay: game.isMyTurn) { model.tapField($0) }
			} else {
				XoriaWorldView(board: b, glow: glow, picked: model.picked) { model.tapLand($0) }
			}
			if over {
				Text("Get Xoria to play again and to see the nine lands in 3D.")
					.font(.subheadline).foregroundStyle(XoriaColors.muted).multilineTextAlignment(.center)
				Button {
					getGame = true
				} label: {
					Text("Get Xoria").frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.controlSize(.large)
			} else if game.isMyTurn {
				Button {
					model.place()
				} label: {
					Text(model.picked == nil ? (model.land == nil ? "Pick a glowing land" : "Pick a field") : "Place")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.controlSize(.large)
				.disabled(model.picked == nil)
			}
		}
		.confirmationDialog("Give up this game?", isPresented: $giveUp, titleVisibility: .visible) {
			Button("Give up", role: .destructive) { model.resign() }
		} message: {
			Text("\(model.friend) wins.")
		}
		.onChange(of: over) { _, isOver in
			if isOver {
				getGame = true
			}
		}
	}
}
