extends GutTest
## The App Clip (issue #311): a native SwiftUI target added beside the app by
## tools/ios/add_targets.rb. A friend's invite link opens it; it joins the
## online game with XoriaKit's FarGame (tested in Swift, constants checked by
## test_far_game_swift.gd) and draws the board with XoriaShared's views.

const DIR := "res://addons/xoria_native/ios/XoriaClip/"


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func test_it_is_added_as_the_apps_app_clip() -> void:
	var script := _read("res://tools/ios/add_targets.rb")
	assert_string_contains(script, "dir: \"XoriaClip\"")
	assert_string_contains(script, "type: :application_on_demand_install_capable")
	assert_string_contains(script, "bundle_id: \"dev.omniship.xoria.Clip\"")
	assert_string_contains(script, "app_clip: true")
	assert_string_contains(script, "\"Embed App Clips\"")
	assert_string_contains(script, "$(CONTENTS_FOLDER_PATH)/AppClips")
	assert_string_contains(script, "com.apple.developer.associated-appclip-app-identifiers")
	assert_string_contains(script, "match_capabilities(export_dir, app, plist)",
		"the App Clip asks for the same device capabilities as the app, or Xcode refuses the archive")


func test_its_entitlements_tie_it_to_the_app_and_the_links() -> void:
	var ent := _read(DIR + "XoriaClip.entitlements")
	assert_string_contains(ent, "<string>appclips:xoria.omniship.dev</string>")
	assert_string_contains(ent, "com.apple.developer.on-demand-install-capable")
	assert_string_contains(ent, "<string>$(AppIdentifierPrefix)dev.omniship.xoria</string>")
	var plist := _read(DIR + "Info.plist")
	assert_string_contains(plist, "<key>NSAppClip</key>")
	assert_string_contains(plist, "<string>Ground</string>")
	assert_true(DirAccess.dir_exists_absolute(DIR + "Assets.xcassets/Ground.colorset"), "the launch colour")


func test_the_link_file_names_the_app_clip() -> void:
	assert_string_contains(_read("res://tools/web/write_well_known.py"), "\"appclips\"")


func test_it_opens_invite_links_and_plays_through_the_relay() -> void:
	var app := _read(DIR + "XoriaClipApp.swift")
	assert_string_contains(app, "NSUserActivityTypeBrowsingWeb")
	assert_string_contains(app, "FarGame.invite(from: url)")
	assert_string_contains(app, "FarGame.roomURL(")
	assert_string_contains(app, "webSocketTask(")
	# The relay's close codes (XoriaRelayTransport): a code that is gone, full
	# or busy can't be used; another socket of this player replaced this one.
	for code in [XoriaRelayTransport.CLOSE_UNKNOWN, XoriaRelayTransport.CLOSE_TAKEN,
			XoriaRelayTransport.CLOSE_BUSY, XoriaRelayTransport.CLOSE_REPLACED]:
		assert_string_contains(app, str(code))


func test_it_offers_the_full_game_at_the_end() -> void:
	assert_string_contains(_read(DIR + "XoriaClipView.swift"), "SKOverlay.AppClipConfiguration")


func test_its_icon_and_pictures_are_in_its_catalog() -> void:
	var catalog := DIR + "Assets.xcassets/"
	assert_true(FileAccess.file_exists(catalog + ".gdignore"), "Godot leaves the pictures alone")
	assert_true(FileAccess.file_exists(catalog + "AppIcon.appiconset/icon-1024.png"))
	var views := _read("res://addons/xoria_native/ios/XoriaShared/XoriaBoardViews.swift")
	var lands := RegEx.create_from_string("\"(Land[A-Za-z]+)\"")
	var found := lands.search_all(views)
	assert_eq(found.size(), 9)
	for m in found:
		assert_true(FileAccess.file_exists(catalog + m.get_string(1) + ".imageset/" + m.get_string(1) + ".png"),
			m.get_string(1))
	assert_true(FileAccess.file_exists(catalog + "World.imageset/World.png"))


func test_the_game_never_shows_place_names() -> void:
	for file in ["XoriaClipApp.swift", "XoriaClipView.swift"]:
		var text := _read(DIR + file)
		for name in ["Pine", "Snowy", "Cliff", "Rust", "Village", "Pirate", "Blossom", "Jungle", "Stones"]:
			assert_false(text.contains(name), "%s in %s" % [name, file])


func test_ci_checks_it_is_in_the_project_and_signs_it() -> void:
	assert_string_contains(_read("res://.github/workflows/build-xoria.yml"), "dev.omniship.xoria.Clip")
	var flight := _read("res://.github/workflows/testflight.yml")
	assert_string_contains(flight, "CLIP_ID: dev.omniship.xoria.Clip")
	var iphone := _read("res://.github/actions/testflight-iphone/action.yml")
	assert_string_contains(iphone, "\"$CLIP_ID=$CLIP_PROFILE_NAME\"")


func test_its_icon_is_the_apps_logo() -> void:
	var clip := FileAccess.get_file_as_bytes(DIR + "Assets.xcassets/AppIcon.appiconset/icon-1024.png")
	var app := FileAccess.get_file_as_bytes("res://assets/ui/logo/icon-ios-1024.png")
	assert_true(clip.size() > 0 and clip == app, "the App Clip uses the app's own icon")
