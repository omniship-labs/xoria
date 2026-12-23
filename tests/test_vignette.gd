extends GutTest
## The wash behind the interface (XoriaUI.Vignette) darkens the world in the
## Dark theme only: in the Light theme it would be cream and pale the lands.

var _was_dark := true


func before_all() -> void:
	_was_dark = XoriaPalette.dark


func after_all() -> void:
	XoriaPalette.set_dark(_was_dark)


func test_only_the_dark_theme_washes_the_world() -> void:
	XoriaPalette.set_dark(false)
	assert_false(XoriaUI.Vignette.shows())
	XoriaPalette.set_dark(true)
	assert_true(XoriaUI.Vignette.shows())
