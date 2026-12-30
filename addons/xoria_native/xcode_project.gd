extends RefCounted
## Finds the Xcode project Godot wrote for an iPhone export and puts the
## native Swift code in it (export_plugin.gd calls this). Kept apart from the
## export plugin, which only loads in the editor, so tests can run it.

## In the native code (and so in the written dummy.swift), so CI can check the
## code went in.
const MARK := "XoriaNative bridge"
## The native code, in the order it goes into the one file Xcode compiles.
const SWIFT: Array[String] = ["res://addons/xoria_native/ios/XoriaNative.swift",
	"res://addons/xoria_native/ios/XoriaBle.swift"]


static func native_code() -> String:
	return "\n".join(SWIFT.map(func(path: String) -> String: return FileAccess.get_file_as_string(path)))


## Writes src over the project's dummy.swift. False when there is no project
## next to export_path or src isn't the native code.
static func write_swift(export_path: String, src: String) -> bool:
	if not src.contains(MARK):
		return false
	var target := find_dummy_swift(export_path)
	if target.is_empty():
		return false
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(src)
	f.close()
	print("Xoria native: wrote %s" % target)
	return true


## Lets the iPad app share the screen and live in a window of any size: takes
## UIRequiresFullScreen, which Godot's template always sets, out of the app's
## Info.plist. False when there is no Info.plist beside dummy.swift.
static func allow_windows(export_path: String) -> bool:
	var dir := find_dummy_swift(export_path).get_base_dir()
	if dir.is_empty():
		return false
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with("Info.plist"):
			continue
		var path := dir.path_join(file)
		var text := without_full_screen(FileAccess.get_file_as_string(path))
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return false
		f.store_string(text)
		f.close()
		return true
	return false


## An Info.plist's text without UIRequiresFullScreen.
static func without_full_screen(plist: String) -> String:
	return RegEx.create_from_string("\\s*<key>UIRequiresFullScreen</key>\\s*<(true|false)\\s*/>") \
		.sub(plist, "", true)


## The dummy.swift of the Xcode project written for export_path (the .ipa
## path; the project's own folder is beside it). "" when there is none.
static func find_dummy_swift(export_path: String) -> String:
	var dir := export_path.get_base_dir()
	if dir.is_empty():
		dir = "."
	if dir.is_relative_path():
		dir = ProjectSettings.globalize_path("res://").path_join(dir)
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for sub in d.get_directories():
		var candidate := dir.path_join(sub).path_join("dummy.swift")
		if FileAccess.file_exists(candidate):
			return candidate
	return ""
