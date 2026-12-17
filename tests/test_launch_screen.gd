extends GutTest
## Phones show a square launch card: the wide one, fitted to a portrait
## screen, shrank to a speck.


func test_mobile_builds_use_the_square_splash() -> void:
	var square := "res://assets/ui/studio/boot-splash-square.png"
	assert_true(ResourceLoader.exists(square), "the square splash is in the project")
	var img := (load(square) as Texture2D).get_image()
	assert_eq(img.get_width(), img.get_height(), "square")
	assert_gte(img.get_width(), 1000, "sharp on a 3x phone")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK)
	assert_eq(cfg.get_value("application", "boot_splash/image.mobile", ""), square)


func test_the_iphone_launch_screen_fits_the_square_to_the_screen() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var found := false
	for sec in cfg.get_sections():
		if cfg.get_value(sec, "platform", "") == "iOS":
			var o := sec + ".options"
			assert_eq(cfg.get_value(o, "storyboard/image_scale_mode"), 2, "Scale to Fit")
			assert_ne(cfg.get_value(o, "storyboard/custom_image@2x", ""), "")
			assert_ne(cfg.get_value(o, "storyboard/custom_image@3x", ""), "")
			found = true
	assert_true(found, "the iOS preset exists")
