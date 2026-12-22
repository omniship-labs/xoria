// Xoria's widgets (issue #297 and the widgets plan in docs/design).
//
// This folder is an iPhone and iPad app extension. Godot can't make one, so
// CI adds it to the exported Xcode project with tools/ios/add_targets.rb, and
// Xcode builds it beside the game and embeds it in the app. It never runs
// Godot: it reads what the game last wrote to the shared App Group
// (XoriaShared) and draws it with SwiftUI.
//
// For now it holds one widget that opens the game. The Your turn and Stats
// widgets follow once the game writes its snapshot (issue #298).

import SwiftUI
import WidgetKit

/// Where the game and its widgets meet: the App Group both are signed into.
enum XoriaShared {
	static let appGroup = "group.dev.omniship.xoria"
}

@main
struct XoriaWidgets: WidgetBundle {
	var body: some Widget {
		XoriaPlayWidget()
	}
}

struct XoriaPlayEntry: TimelineEntry {
	let date: Date
}

struct XoriaPlayProvider: TimelineProvider {
	func placeholder(in context: Context) -> XoriaPlayEntry {
		XoriaPlayEntry(date: Date())
	}

	func getSnapshot(in context: Context, completion: @escaping (XoriaPlayEntry) -> Void) {
		completion(XoriaPlayEntry(date: Date()))
	}

	func getTimeline(in context: Context, completion: @escaping (Timeline<XoriaPlayEntry>) -> Void) {
		// Nothing changes on its own: the game asks for a reload when it does.
		completion(Timeline(entries: [XoriaPlayEntry(date: Date())], policy: .never))
	}
}

/// Opens the game. A stand-in until the widgets with the player's games
/// arrive.
struct XoriaPlayWidget: Widget {
	let kind = "XoriaPlay"

	var body: some WidgetConfiguration {
		StaticConfiguration(kind: kind, provider: XoriaPlayProvider()) { _ in
			XoriaPlayView()
		}
		.configurationDisplayName("Xoria")
		.description("Jump back into Xoria.")
		.supportedFamilies([.systemSmall, .accessoryCircular])
	}
}

struct XoriaPlayView: View {
	@Environment(\.widgetFamily) private var family

	var body: some View {
		Group {
			switch family {
			case .accessoryCircular:
				ZStack {
					AccessoryWidgetBackground()
					Image(systemName: "number")
						.font(.title2.weight(.semibold))
				}
			default:
				VStack(spacing: 8) {
					Image(systemName: "number")
						.font(.system(size: 34, weight: .semibold))
					Text("Play Xoria")
						.font(.headline)
				}
			}
		}
		.containerBackground(for: .widget) {
			Color.clear
		}
	}
}
