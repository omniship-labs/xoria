@tool
extends EditorExportPlugin
## Puts the Google Play Games Services plugin (MIT, godot-sdk-integrations/
## godot-play-game-services) into the Google Play bundle. Its Android library
## is not in the repository: tools/ci/fetch_play_games.sh fetches the pinned
## release just before that export, and the build takes it away again after.
## Without the library every export carries on as before, with no Google code
## in it.
##
## The plugin comes with an export step of its own, which isn't used: release
## 3.4.0 writes the game's id to a folder that Godot 4.8's build template no
## longer has, and it adds an autoload that the game doesn't need.

## The library, from res://addons/ (what Godot asks for).
const LIBRARY := "play_games/GodotPlayGameServices-release.aar"
## What the library needs from Google's Maven repository, as its release says.
const DEPENDENCIES: Array[String] = [
	"com.google.code.gson:gson:2.11.0",
	"com.google.android.gms:play-services-games-v2:21.0.0",
]
## Google's library reads the game's id from the manifest, which has to name a
## string resource: a bare number would be read as one too big to hold.
const MANIFEST := "<meta-data android:name=\"com.google.android.gms.games.APP_ID\" android:value=\"@string/xoria_play_games_id\" />\n"
## Where Godot 4.8's Android build template keeps its string resources.
const VALUES := "res://android/build/dataLib/src/main/res/values"
const Ids = preload("res://net/play_games_ids.gd")


func _get_name() -> String:
	return "XoriaPlayGames"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


## Only the Gradle build (the "Android Play" preset) can take a library.
func _wanted() -> bool:
	return get_option("gradle_build/use_gradle_build") == true and FileAccess.file_exists("res://addons/" + LIBRARY)


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	if not features.has("android") or not _wanted():
		return
	var f := FileAccess.open(VALUES + "/xoria_play_games.xml", FileAccess.WRITE)
	if f == null:
		push_error("Xoria Play Games: no Android build template at %s" % VALUES)
		return
	f.store_string("<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<resources><string name=\"xoria_play_games_id\" translatable=\"false\">%s</string></resources>\n" % Ids.GAME_ID)
	f.close()


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray([LIBRARY]) if _wanted() else PackedStringArray()


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray(DEPENDENCIES) if _wanted() else PackedStringArray()


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return MANIFEST if _wanted() else ""
