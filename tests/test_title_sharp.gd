extends GutTest
## The title on a phone: the wordmark is drawn at the screen's own pixels, not
## stretched up with the interface, and the four buttons are one height.


func _logo_at(k: float) -> XoriaLogo:
	# The test window may be stretched itself: k screen pixels per UI pixel.
	var plain := Control.new()
	add_child_autofree(plain)
	var layer := CanvasLayer.new()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2.ONE * k / XoriaCrisp.scale_of(plain))
	add_child_autofree(layer)
	var logo := XoriaLogo.new(76)
	logo.position = Vector2(10.3, 20.7)
	layer.add_child(logo)
	return logo


func test_the_wordmark_has_a_pixel_for_every_screen_pixel() -> void:
	var logo := _logo_at(3.0)
	await wait_process_frames(2)
	var word: TextureRect = logo.get_node("Wordmark")
	assert_almost_eq(word.texture.get_width() / word.size.x, 3.0, 0.01)
	assert_almost_eq(word.size.x, logo.custom_minimum_size.x, 1.0, "no bigger on screen")


func test_the_wordmark_sits_on_whole_pixels() -> void:
	var logo := _logo_at(3.0)
	await wait_process_frames(2)
	var word: TextureRect = logo.get_node("Wordmark")
	var at := (word.get_viewport().get_final_transform() * word.get_global_transform_with_canvas()).origin
	assert_almost_eq(at.x, roundf(at.x), 0.01)
	assert_almost_eq(at.y, roundf(at.y), 0.01)


func test_the_phone_buttons_are_one_height_and_the_round_ones_round() -> void:
	var t := XoriaTitleScreen.new()
	add_child_autofree(t)
	for on in [true, false]:
		t.set_portrait(on)
		await wait_process_frames(2)
		var tall := float(XoriaTitleScreen.PHONE_BUTTON if on else XoriaTitleScreen.WIDE_BUTTON)
		assert_eq(t.play_button.size.y, tall)
		for b: Button in [t.achievements_button, t.settings_button]:
			assert_eq(b.size, Vector2(tall, tall), "a circle, not an oval")
