// swift-tools-version:5.9
// XoriaKit: Xoria's rules in Swift, for the native surfaces that can't run
// the Godot game (the iMessage game, the App Clip's helpers, the Watch).
// The GDScript rules in core/ are the reference: tests/test_rules_cases.gd
// writes shared cases that XoriaKitTests replays, so the two can't drift.
import PackageDescription

let package = Package(
	name: "XoriaKit",
	platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
	products: [
		.library(name: "XoriaKit", targets: ["XoriaKit"]),
	],
	targets: [
		.target(name: "XoriaKit"),
		.testTarget(name: "XoriaKitTests", dependencies: ["XoriaKit"],
			resources: [.copy("rules_cases.json")]),
	]
)
