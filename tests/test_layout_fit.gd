extends GutTest
## Layout for phones, foldables and tablets (issue #62): web and desktop keep
## their old rule, phones stay on the phone base, big screens get a base that
## grows with them.

const F = preload("res://game/ui/layout_fit.gd")

## dp per pixel for some real screens (dpi / 160).
const PHONE := 160.0 / 460.0     # iPhone 15, 1179 x 2556
const IPAD := 160.0 / 264.0      # iPad 10th gen, 1640 x 2360
const FOLD := 160.0 / 373.0      # an opened foldable, 2208 x 1768


func test_desktop_and_web_keep_the_old_rule() -> void:
	assert_eq(F.pick(Vector2(1280, 720), 0.0), {"portrait": false, "base": Vector2i(1280, 720)})
	assert_eq(F.pick(Vector2(390, 844), 0.0), {"portrait": true, "base": Vector2i(390, 700)})
	assert_eq(F.pick(Vector2(900, 1000), 0.0).portrait, false, "a nearly square window stays wide")
	assert_eq(F.pick(Vector2(2732, 2048), 0.0).base, Vector2i(1280, 720), "big windows too, without a density")


func test_phones_keep_the_phone_layouts() -> void:
	assert_eq(F.pick(Vector2(1179, 2556), PHONE), {"portrait": true, "base": Vector2i(390, 700)})
	assert_eq(F.pick(Vector2(2556, 1179), PHONE), {"portrait": false, "base": Vector2i(1280, 720)})


func test_tablet_portrait_is_not_blown_up() -> void:
	var fit := F.pick(Vector2(1640, 2360), IPAD)
	assert_true(fit.portrait)
	var dp_per_base: float = 1640.0 * IPAD / fit.base.x
	assert_between(dp_per_base, 1.0, 1.4, "about 1.2 dp per base pixel, not phone size")
	assert_gt(fit.base.x, 390)


func test_tablet_landscape_is_wide() -> void:
	var fit := F.pick(Vector2(2360, 1640), IPAD)
	assert_false(fit.portrait)
	assert_between(fit.base.x, 960, 1280)


func test_opened_foldable() -> void:
	var wide := F.pick(Vector2(2208, 1768), FOLD)
	assert_false(wide.portrait, "held wide")
	assert_eq(wide.base.x, 960, "947 dp across, so the smallest wide base")
	var tall := F.pick(Vector2(1768, 2208), FOLD)
	assert_true(tall.portrait, "a big screen goes portrait as soon as it is taller than wide")
	assert_gt(tall.base.x, 390)


func test_folding_back_to_the_cover_screen() -> void:
	# A cover screen is phone sized: 904 x 2316 at 422 dpi.
	assert_eq(F.pick(Vector2(904, 2316), 160.0 / 422.0).base, Vector2i(390, 700))


func test_empty_window() -> void:
	assert_eq(F.pick(Vector2.ZERO, PHONE).base, Vector2i(1280, 720))


func test_iphone_duo() -> void:
	# Points per pixel is 1/3. Inner 1878 x 2670 (626 pt wide), outer 1398 x 2034.
	var inner := F.pick(Vector2(1878, 2670), 1.0 / 3.0)
	assert_true(inner.portrait)
	assert_gt(inner.base.x, 390, "open: the big-screen layout")
	assert_eq(F.pick(Vector2(1398, 2034), 1.0 / 3.0).base, Vector2i(390, 700), "closed: the phone layout")
	assert_false(F.pick(Vector2(2670, 1878), 1.0 / 3.0).portrait, "open and turned: wide")
