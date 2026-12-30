extends GutTest
## The iPhone build's native code (addons/xoria_native): it goes into the
## Xcode project Godot writes, and it speaks the same messages as the game's
## side (net/native_bridge.gd, net/ble_transport.gd). Xcode itself compiles it
## in CI's Mac check; these check what can be checked without a Mac.

const Xcode = preload("res://addons/xoria_native/xcode_project.gd")
const DIR := "user://test_native_export"


func after_each() -> void:
	_remove(ProjectSettings.globalize_path(DIR))


func _remove(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _project() -> String:
	var root := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(root.path_join("Xoria"))
	DirAccess.make_dir_recursive_absolute(root.path_join("Xoria.xcodeproj"))
	var f := FileAccess.open(root.path_join("Xoria/dummy.swift"), FileAccess.WRITE)
	f.store_string("import Foundation\n")
	f.close()
	return root


func test_the_swift_code_takes_the_place_of_dummy_swift() -> void:
	var root := _project()
	var src := Xcode.native_code()
	assert_true(Xcode.write_swift(root.path_join("Xoria.ipa"), src))
	assert_eq(FileAccess.get_file_as_string(root.path_join("Xoria/dummy.swift")), src)


func test_nothing_is_written_without_a_project_or_the_right_code() -> void:
	var root := _project()
	assert_false(Xcode.write_swift(root.path_join("Xoria.ipa"), "import Foundation\n"), "not the native code")
	assert_false(Xcode.write_swift(root.path_join("nowhere/Xoria.ipa"), Xcode.native_code()))
	assert_eq(Xcode.find_dummy_swift(root.path_join("nowhere/Xoria.ipa")), "")


func test_the_ipad_app_may_live_in_a_window() -> void:
	var root := _project()
	var plist := root.path_join("Xoria/Xoria-Info.plist")
	var f := FileAccess.open(plist, FileAccess.WRITE)
	f.store_string("<dict>\n\t<key>UIRequiresFullScreen</key>\n\t<true/>\n\t<key>UIStatusBarHidden</key>\n\t<true/>\n</dict>\n")
	f.close()
	assert_true(Xcode.allow_windows(root.path_join("Xoria.ipa")))
	assert_eq(FileAccess.get_file_as_string(plist),
		"<dict>\n\t<key>UIStatusBarHidden</key>\n\t<true/>\n</dict>\n")
	assert_false(Xcode.allow_windows(root.path_join("nowhere/Xoria.ipa")))
	assert_eq(int(ProjectSettings.get_setting("display/window/handheld/orientation")),
		DisplayServer.SCREEN_SENSOR, "an iPad window needs every orientation")


func test_the_swift_code_is_started_and_marked() -> void:
	var src := Xcode.native_code()
	assert_string_contains(src, Xcode.MARK)
	assert_string_contains(src, "@_cdecl(\"xoria_native_start\")", "dummy.cpp calls this name")
	assert_string_contains(src, "\"%s\"" % XoriaNativeBridge.ENV, "the variable the game reads")
	assert_string_contains(FileAccess.get_file_as_string("res://addons/xoria_native/export_plugin.gd"),
		"xoria_native_start();")


func test_both_sides_speak_the_same_messages() -> void:
	var src := Xcode.native_code()
	for op in ["hello", "ready", "link", "share", "shared", "ble_start", "ble_stop", "ble_close",
			"ble_send", "ble_state", "ble_up", "ble_down", "ble_data"]:
		assert_string_contains(src, "\"%s\"" % op, op)
	for key in ["\"token\"", "\"features\"", "\"url\"", "\"text\"", "\"link\"", "\"data\"", "\"state\""]:
		assert_string_contains(src, key)


func test_the_iphone_build_asks_for_bluetooth_and_opens_invite_links() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var ios := ""
	for section in cfg.get_sections():
		if section.ends_with(".options") or not cfg.has_section_key(section, "platform"):
			continue
		if cfg.get_value(section, "platform") == "iOS":
			ios = section + ".options"
	assert_ne(ios, "", "an iOS preset")
	assert_string_contains(cfg.get_value(ios, "application/additional_plist_content", ""),
		"NSBluetoothAlwaysUsageDescription", "iOS stops an app that uses Bluetooth without saying why")
	assert_string_contains(cfg.get_value(ios, "entitlements/additional", ""),
		"applinks:" + XoriaInviteLink.BASE.trim_prefix("https://").trim_suffix("/"))
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	assert_true(enabled.has("res://addons/xoria_native/plugin.cfg"), "the export step is on")


func test_the_app_and_its_widgets_share_one_app_group() -> void:
	# The widgets read what the game writes to the App Group, so the app's
	# entitlement, the extension's and the Swift constant must name the same
	# group (issue #297).
	const GROUP := "group.dev.omniship.xoria"
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var additional := ""
	for section in cfg.get_sections():
		if section.ends_with(".options") or not cfg.has_section_key(section, "platform"):
			continue
		if cfg.get_value(section, "platform") == "iOS":
			additional = str(cfg.get_value(section + ".options", "entitlements/additional", ""))
	assert_string_contains(additional, "com.apple.security.application-groups")
	assert_string_contains(additional, GROUP)
	var dir := "res://addons/xoria_native/ios/XoriaWidgets/"
	assert_string_contains(FileAccess.get_file_as_string(dir + "XoriaWidgets.entitlements"), GROUP)
	assert_string_contains(FileAccess.get_file_as_string(dir + "XoriaWidgets.swift"), "\"%s\"" % GROUP)
	assert_string_contains(FileAccess.get_file_as_string(dir + "Info.plist"), "com.apple.widgetkit-extension")
	var script := FileAccess.get_file_as_string("res://tools/ios/add_targets.rb")
	assert_string_contains(script, "dev.omniship.xoria.widgets")
	assert_string_contains(script, "dir: \"XoriaWidgets\"")


## iOS kills an app that has not closed within 5 s and calls it a crash.
func test_the_app_closes_well_within_the_time_ios_gives() -> void:
	var src := Xcode.native_code()
	assert_string_contains(src, "XoriaQuickExit.hook(cls)")
	assert_string_contains(src, "applicationWillTerminate:")
	var found := RegEx.create_from_string("static let grace = ([0-9.]+)").search(src)
	assert_not_null(found)
	assert_between(found.get_string(1).to_float(), 0.5, 3.0)


func test_the_mac_plays_over_bluetooth_with_the_iphones_code() -> void:
	var program := FileAccess.get_file_as_string("res://native/bluetooth/mac/main.swift")
	for op in ["hello", "ready", "ble_start", "ble_stop", "ble_close", "ble_send"]:
		assert_string_contains(program, "\"%s\"" % op, op)
	assert_string_contains(program, "STDIN_FILENO", "the game talks to it on a pipe (XoriaBluetoothHelper.piped)")
	assert_false(program.contains("SOCK_STREAM"), "the App Store app may not listen on a socket")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var found := 0
	for section in cfg.get_sections():
		if str(cfg.get_value(section, "name", "")).begins_with("macOS"):
			found += 1
			assert_string_contains(str(cfg.get_value(section + ".options", "application/additional_plist_content")),
				"NSBluetoothAlwaysUsageDescription", "macOS stops an app that uses Bluetooth without saying why")
	assert_eq(found, 2, "the download and the App Store")
