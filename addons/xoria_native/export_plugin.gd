@tool
extends EditorExportPlugin
## Puts Xoria's native iPhone code into the exported Xcode project, with no
## prebuilt library. Godot's Xcode template already compiles a Swift file
## (dummy.swift, empty) and a C++ file (dummy.cpp): the Swift code from
## ios/XoriaNative.swift takes dummy.swift's place once the project is
## written, and a few lines of C++ start it as the app loads. Xcode compiles
## both with the rest of the app, so the Mac check in CI catches a mistake.
##
## The game reaches this code over a socket on the phone itself
## (net/native_bridge.gd): the share sheet, invite links that open the app,
## and Bluetooth for nearby play.

const SWIFT := "res://addons/xoria_native/ios/XoriaNative.swift"
const Xcode = preload("res://addons/xoria_native/xcode_project.gd")

## Starts the Swift side as the app loads, before UIKit connects the scene,
## so an invite link that launched the app is caught.
const CPP := """
// Xoria native code (addons/xoria_native): starts the Swift side.
extern "C" void xoria_native_start(void);
__attribute__((constructor)) static void xoria_native_boot(void) {
	xoria_native_start();
}
"""

## Where the export goes (the .ipa path; the Xcode project sits beside it).
var _path := ""


func _get_name() -> String:
	return "XoriaNative"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformIOS


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_path = ""
	if not features.has("ios"):
		return
	_path = path
	add_apple_embedded_platform_cpp_code(CPP)


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	# Nothing here is part of the game: the Swift goes into the Xcode project.
	if path.begins_with("res://addons/xoria_native/"):
		skip()


## Godot has written the Xcode project by now (it calls this after the
## template and the pack): the Swift code takes dummy.swift's place.
func _export_end() -> void:
	if _path.is_empty():
		return
	var path := _path
	_path = ""
	if not Xcode.write_swift(path, FileAccess.get_file_as_string(SWIFT)):
		push_error("Xoria native: the native code didn't go into the Xcode project at %s" % path)
	if not Xcode.allow_windows(path):
		push_error("Xoria native: no Info.plist in the Xcode project at %s" % path)
