extends GutTest
## The iMessage game (issue #308): a Messages extension added beside the app
## by tools/ios/add_targets.rb, built with XoriaKit's rules (checked against
## the game's own by test_rules_cases.gd and XoriaKit's Swift tests).

const DIR := "res://addons/xoria_native/ios/XoriaMessages/"
const SHARED := "res://addons/xoria_native/ios/XoriaShared/"


func test_the_extension_is_a_messages_app_added_with_xoriakit() -> void:
	var plist := FileAccess.get_file_as_string(DIR + "Info.plist")
	assert_string_contains(plist, "com.apple.message-payload-provider")
	assert_string_contains(plist, "$(PRODUCT_MODULE_NAME).MessagesViewController")
	var script := FileAccess.get_file_as_string("res://tools/ios/add_targets.rb")
	assert_string_contains(script, "dir: \"XoriaMessages\"")
	assert_string_contains(script, "type: :messages_extension")
	assert_string_contains(script, "dev.omniship.xoria.messages")
	assert_string_contains(script, "shared: [\"native/XoriaKit/Sources/XoriaKit\", \"addons/xoria_native/ios/XoriaShared\"]")
	assert_true(FileAccess.file_exists("res://native/XoriaKit/Sources/XoriaKit/ChatGame.swift"))
	assert_true(FileAccess.get_file_as_string(DIR + "MessagesViewController.swift").contains("ChatGame(url:"))


func test_its_pictures_and_icon_are_in_its_catalog() -> void:
	var catalog := DIR + "Assets.xcassets/"
	assert_true(FileAccess.file_exists(catalog + ".gdignore"), "Godot leaves the pictures alone")
	for name in ["World", "LandPineWood", "LandCliffFalls", "LandStandingStones"]:
		assert_true(FileAccess.file_exists(catalog + name + ".imageset/" + name + ".png"), name)
	var icon := catalog + "iMessage App Icon.stickersiconset/"
	var contents := JSON.parse_string(FileAccess.get_file_as_string(icon + "Contents.json")) as Dictionary
	assert_eq((contents.images as Array).size(), 13)
	for image: Dictionary in contents.images:
		assert_true(FileAccess.file_exists(icon + str(image.filename)), str(image.filename))
	assert_string_contains(FileAccess.get_file_as_string("res://tools/ios/add_targets.rb"),
		"app_icon: \"iMessage App Icon\"")


func test_every_picture_the_game_names_is_there() -> void:
	var text := FileAccess.get_file_as_string(SHARED + "XoriaBoardViews.swift")
	for name in ["LandPineWood", "LandSnowyRidge", "LandCliffFalls", "LandRustWastes", "LandVillageGreen",
			"LandPirateCove", "LandBlossomHills", "LandJungleFalls", "LandStandingStones"]:
		assert_true(text.contains("\"%s\"" % name), name)
		assert_true(DirAccess.dir_exists_absolute(DIR + "Assets.xcassets/" + name + ".imageset"), name)


func test_the_game_never_shows_place_names() -> void:
	for file in [DIR + "XoriaChatView.swift", DIR + "MessagesViewController.swift", SHARED + "XoriaBoardViews.swift"]:
		var text := FileAccess.get_file_as_string(file)
		for name in ["Pine", "Snowy", "Cliff", "Rust", "Village", "Pirate", "Blossom", "Jungle", "Stones"]:
			assert_false(text.contains("\"%s" % name) or text.contains(" %s " % name), "%s in %s" % [name, file])


func test_each_land_up_close_is_a_sharp_square_in_both_catalogs() -> void:
	var text := FileAccess.get_file_as_string(SHARED + "XoriaBoardViews.swift")
	assert_string_contains(text, "XoriaLands.closeUps[land]")
	for dir in [DIR, "res://addons/xoria_native/ios/XoriaClip/"]:
		for name in ["CloseSnowyRidge", "ClosePineWood", "CloseStandingStones"]:
			var path: String = dir + "Assets.xcassets/" + name + ".imageset/" + name + ".png"
			var image := Image.load_from_file(ProjectSettings.globalize_path(path))
			assert_not_null(image, path)
			if image:
				assert_eq(image.get_size(), Vector2i(900, 900), path)


func test_its_icon_is_the_apps_logo() -> void:
	var icon := DIR + "Assets.xcassets/iMessage App Icon.stickersiconset/"
	var big := FileAccess.get_file_as_bytes(icon + "icon-1024x1024@1x-ios-marketing.png")
	assert_eq(big, FileAccess.get_file_as_bytes("res://assets/ui/logo/icon-ios-1024.png"))
	assert_string_contains(FileAccess.get_file_as_string("res://tools/widgets/make_pictures.py"), "def logo_icon(")
