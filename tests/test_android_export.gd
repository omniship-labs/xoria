extends GutTest
## The Android app's native code (addons/xoria_native/android): the export step
## copies it into Godot's build template, it speaks the same messages as the
## game's side (net/native_bridge.gd), and the manifest opens the same links
## the game sends. Gradle itself compiles it in CI's Android export, and
## tests/android/run.sh runs the parts that need no Android.

const SOURCES := "res://addons/xoria_native/android"
const DIR := "user://test_android_export"


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(f))
		DirAccess.remove_absolute(DIR)


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


## The export step's own source: export plugins load only in the editor.
func _step() -> String:
	return _read("res://addons/xoria_native/android_export.gd")


func _const(name: String) -> String:
	var found := RegEx.create_from_string("(?s)const %s := (\"{1,3})(.*?)(?<!\\\\)\\1\\n" % name).search(_step())
	return found.get_string(2).c_unescape() if found else ""


func test_every_kotlin_file_belongs_to_the_package_the_step_copies_to() -> void:
	var count := 0
	for file in DirAccess.get_files_at(SOURCES):
		if file.ends_with(".kt"):
			count += 1
			assert_string_starts_with(_read(SOURCES.path_join(file)), "package dev.omniship.xoria\n")
	assert_gt(count, 0)
	assert_string_ends_with(_const("TARGET"), "/src/main/java/dev/omniship/xoria")
	assert_eq(_const("SOURCES"), SOURCES)


func test_the_manifest_starts_the_class_the_game_looks_for() -> void:
	var src := _read(SOURCES.path_join("XoriaNative.kt"))
	assert_string_contains(src, "class XoriaNative(godot: Godot) : GodotPlugin(godot)")
	assert_string_contains(src, "getPluginName(): String = \"%s\"" % XoriaNativeBridge.SINGLETON)
	var manifest := _const("APPLICATION")
	assert_string_contains(manifest, "org.godotengine.plugin.v2.%s\"" % XoriaNativeBridge.SINGLETON)
	assert_string_contains(manifest, "android:value=\"dev.omniship.xoria.XoriaNative\"")


func test_both_sides_speak_the_same_messages() -> void:
	var src := _read(SOURCES.path_join("XoriaNative.kt"))
	for op in ["hello", "ready", "link", "share", "shared", "ble_start", "ble_stop", "ble_close", "ble_send"]:
		assert_string_contains(src, "\"%s\"" % op, op)
	for key in ["\"features\"", "\"url\"", "\"text\"", "\"done\""]:
		assert_string_contains(src, key)
	for method in ["fun send(line: String)", "fun take(): String"]:
		assert_string_contains(src, "@UsedByGodot\n\t" + method)


func test_bluetooth_is_the_same_on_android_and_iphone() -> void:
	# An iPhone and an Android phone meet only if these agree to the letter.
	var swift := _read("res://addons/xoria_native/ios/XoriaNative.swift")
	var wire := _read(SOURCES.path_join("XoriaBleWire.kt"))
	var ble := _read(SOURCES.path_join("XoriaBle.kt"))
	var ids := {"service": "SERVICE", "inboxUUID": "INBOX", "outboxUUID": "OUTBOX"}
	for name: String in ids:
		var found := RegEx.create_from_string("static let %s = CBUUID\\(string: \"([0-9A-F-]+)\"" % name).search(swift)
		assert_not_null(found, name)
		assert_string_contains(wire, "const val %s = \"%s\"" % [ids[name], found.get_string(1)])
	assert_string_contains(swift, "static let maxMessage = 64 * 1024")
	assert_string_contains(wire, "const val MAX_MESSAGE = 64 * 1024")
	assert_string_contains(swift, "static let maxValue = 512")
	assert_string_contains(wire, "const val MAX_VALUE = 512")
	for op in ["ble_state", "ble_up", "ble_down", "ble_data"]:
		assert_string_contains(ble, "\"%s\"" % op, op)
		assert_string_contains(swift, "\"%s\"" % op, op)
	assert_string_contains(ble, "TOKEN_LENGTH = %d" % XoriaBleTransport.token_for("aaaa0001").length(),
		"the whole token fits in the advert")


func test_bluetooth_never_asks_where_the_player_is() -> void:
	var asks := _const("PERMISSIONS")
	assert_string_contains(asks, "BLUETOOTH_SCAN\" android:usesPermissionFlags=\"neverForLocation\"")
	assert_false(asks.contains("LOCATION\""))
	assert_eq(asks.count("android:required=\"false\""), 2, "a phone without Bluetooth can still install it")


func test_an_invite_link_opens_the_app() -> void:
	var link := XoriaInviteLink.make("KQ7RMP", "Sunny Cloud")
	var host := link.trim_prefix("https://").get_slice("/", 0)
	var filter := _const("ACTIVITY")
	assert_string_contains(filter, "android:autoVerify=\"true\"")
	assert_string_contains(filter, "android:scheme=\"https\" android:host=\"%s\" android:path=\"/\"" % host)
	for part in ["action.VIEW", "category.DEFAULT", "category.BROWSABLE"]:
		assert_string_contains(filter, "android.intent." + part)
	assert_string_contains(_read(SOURCES.path_join("XoriaLinks.kt")), "const val HOST = \"%s\"" % host)


func test_every_android_build_compiles_our_code() -> void:
	# Only Godot's Gradle build can: without it links and the share sheet are
	# gone, and nothing else would say so.
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var seen := 0
	for section in cfg.get_sections():
		if not section.ends_with(".options") and cfg.get_value(section, "platform", "") == "Android":
			seen += 1
			assert_true(cfg.get_value(section + ".options", "gradle_build/use_gradle_build", false),
				str(cfg.get_value(section, "name")))
	assert_eq(seen, 2, "the APK and the Google Play bundle")
	assert_string_contains(_read("res://addons/xoria_native/plugin.gd"), "android_export.gd")
