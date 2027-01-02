extends GutTest
## The Liquid Glass app icon (issue #561): Icon Composer's file, written by
## art/brand/make_logo.py, goes into the iPhone app, the App Clip and the Mac
## app. Xcode compiles it in CI's Mac check; these check the rest.

const DIR := "res://addons/xoria_native/ios/Icon/"
const ICON := DIR + "AppIcon.icon/"


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func test_every_layer_it_names_is_there() -> void:
	assert_true(FileAccess.file_exists(DIR + ".gdignore"), "Godot leaves the layers alone")
	var icon := JSON.parse_string(_read(ICON + "icon.json")) as Dictionary
	var names: Array[String] = []
	for group: Dictionary in icon.groups:
		assert_false(group.specular, "no shine on the marks")
		for layer: Dictionary in group.layers:
			assert_false(layer.glass, "sharp edges, no bevel")
			names.append(str(layer.name))
			var art := _read(ICON + "Assets/" + str(layer["image-name"]))
			assert_string_contains(art, "viewBox=\"0 0 1024 1024\"")
			assert_false(art.contains("stroke"), "filled outlines")
			var looks: Array = layer["fill-specializations"].map(
				func(one: Dictionary) -> String: return one.get("appearance", ""))
			assert_has(looks, "tinted", "%s has its own shade in the clear and tinted looks" % layer.name)
	assert_eq(names, ["2-cross", "1-ring"] as Array[String], "the cross lies over the ring")
	var grounds: Array = icon["fill-specializations"].map(
		func(one: Dictionary) -> String: return one.get("appearance", ""))
	assert_has(grounds, "dark")


func test_the_app_and_the_app_clip_get_it() -> void:
	var script := _read("res://tools/ios/add_targets.rb")
	assert_string_contains(script, "\"Icon\", \"AppIcon.icon\"")
	assert_string_contains(script, "ICON_TARGETS = [APP_TARGET, \"XoriaClip\"]")


func test_both_mac_apps_get_it_before_they_are_signed() -> void:
	for part: Array in [["testflight-mac", "macos_app_store.sh sign"], ["mac-notarize", "macos_developer_id.sh sign"]]:
		var steps := _read("res://.github/actions/%s/action.yml" % part[0])
		var added := steps.find("tools/ci/mac_icon.sh add")
		assert_gt(added, -1, part[0])
		assert_lt(added, steps.find(part[1]), "%s adds it before signing" % part[0])
