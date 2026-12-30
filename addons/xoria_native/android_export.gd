@tool
extends EditorExportPlugin
## Puts Xoria's native Android code into the app, with no prebuilt library: the
## Kotlin files in android/ go into Godot's Android build template just before
## Gradle compiles it, and the manifest names the class Godot should start and
## the links that open the app. The iPhone's code goes in the same way
## (export_plugin.gd).
##
## The game reaches this code as the engine singleton "XoriaNative"
## (net/native_bridge.gd): the share sheet, invite links that open the app and
## Bluetooth for nearby play.

const SOURCES := "res://addons/xoria_native/android"
## Where Godot 4.8's Android build template keeps the app's own code.
const TARGET := "res://android/build/src/main/java/dev/omniship/xoria"
## Godot starts every class named this way in the manifest.
const APPLICATION := "<meta-data android:name=\"org.godotengine.plugin.v2.XoriaNative\" android:value=\"dev.omniship.xoria.XoriaNative\" />\n"
## Bluetooth (android/XoriaBle.kt). From Android 12 on the player is asked once,
## as "nearby devices"; neverForLocation keeps the player's location out of it.
## Earlier Androids can't scan without the location, so there the game leaves
## Bluetooth alone and asks for nothing. Not required: a phone without
## Bluetooth still gets the game.
const PERMISSIONS := """<uses-feature android:name="android.hardware.bluetooth" android:required="false" />
<uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" tools:targetApi="s" />
<uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
"""
## Invite links (https://xoria.omniship.dev/?join=...). With autoVerify Android
## checks the site's /.well-known/assetlinks.json (tools/web/write_well_known.py)
## and then opens them in the app without asking. Only the front page: the About
## pages and the nightly game stay in the browser.
const ACTIVITY := """<intent-filter android:autoVerify="true">
	<action android:name="android.intent.action.VIEW" />
	<category android:name="android.intent.category.DEFAULT" />
	<category android:name="android.intent.category.BROWSABLE" />
	<data android:scheme="https" android:host="xoria.omniship.dev" android:path="/" />
</intent-filter>
"""


func _get_name() -> String:
	return "XoriaAndroid"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


## Only the Gradle build compiles code of our own.
func _wanted() -> bool:
	return get_option("gradle_build/use_gradle_build") == true


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	if features.has("android") and _wanted() and copy_sources(SOURCES, TARGET) == 0:
		push_error("Xoria native: the Android code didn't go into the build template at %s" % TARGET)


## Copies every Kotlin file of from into to, and says how many went.
static func copy_sources(from: String, to: String) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to))
	var copied := 0
	for file in DirAccess.get_files_at(from):
		if not file.ends_with(".kt"):
			continue
		var f := FileAccess.open(to.path_join(file), FileAccess.WRITE)
		if f == null:
			return 0
		f.store_string(FileAccess.get_file_as_string(from.path_join(file)))
		f.close()
		copied += 1
	return copied


func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return PERMISSIONS if _wanted() else ""


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return APPLICATION if _wanted() else ""


func _get_android_manifest_activity_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return ACTIVITY if _wanted() else ""
