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
	var side := F.pick(Vector2(2556, 1179), PHONE)
	assert_false(side.portrait, "held sideways: the wide layouts")
	assert_true(side.get("short", false), "on a short base, so text keeps its size")


func test_a_phone_held_sideways_keeps_its_text_size() -> void:
	# iPhone 15 sideways: 852 x 393 points.
	var side := F.pick(Vector2(2556, 1179), PHONE)
	var dp_per_base: float = 1179.0 * PHONE / side.base.y
	assert_between(dp_per_base, 0.75, 0.85, "about the upright size (0.56 on the desktop base)")
	assert_almost_eq(float(side.base.x) / side.base.y, 2556.0 / 1179.0, 0.01, "the screen's own shape")
	# iPhone SE sideways, 667 x 375 points: the shortest, still 480 tall.
	var se := F.pick(Vector2(1334, 750), 0.5)
	assert_eq(se.base.y, 480)
	assert_eq(se.base.x, 854)


func test_desktop_windows_never_go_short() -> void:
	assert_false(F.pick(Vector2(852, 393), 0.0).get("short", false), "no density: the old rule")
	assert_false(F.pick(Vector2(2360, 1640), IPAD).get("short", false), "tablets keep the wide layout")


func test_a_tablet_held_upright_keeps_the_wide_layouts() -> void:
	var fit := F.pick(Vector2(1640, 2360), IPAD)
	assert_true(fit.portrait)
	assert_true(fit.get("big", false), "the screens show their wide layouts, not the phone's")
	var dp_per_base: float = 1640.0 * IPAD / fit.base.x
	assert_between(dp_per_base, 1.0, 1.4, "not blown up to phone size")
	assert_gt(fit.base.x, 390)


func test_every_upright_tablet_draws_at_the_size_meant() -> void:
	# Points or dp across and down: iPad mini, 11 and 13 inch, and Android
	# tablets of 7, 10 and 14 inches.
	for win: Vector2 in [Vector2(744, 1133), Vector2(834, 1210), Vector2(1032, 1376),
			Vector2(600, 960), Vector2(800, 1280), Vector2(924, 1480),
			Vector2(852, 883), Vector2(669, 869), Vector2(768, 1024)]: # and opened foldables
		var fit := F.pick(win, 1.0)
		var shown := win / F.ui_scale(win, fit.base)
		assert_almost_eq(shown.x, float(fit.base.x), 1.0, "%s: the width decides the scale" % win)
		assert_between(roundf(shown.x), 744.0, 960.0, "%s: room for the wide layouts" % win)
		assert_gt(F.ui_scale(win, fit.base), 0.8, "%s: text keeps its size" % win)


func test_small_windows_on_a_tablet() -> void:
	# Split screen and resized windows, in points.
	for win: Vector2 in [Vector2(375, 1032), Vector2(507, 1032), Vector2(590, 820), Vector2(590, 700), Vector2(560, 520)]:
		var fit := F.pick(win, 1.0)
		assert_true(fit.portrait, "%s: the upright phone layouts" % win)
		assert_eq(fit.base, Vector2i(390, 700))
	var stubby := F.pick(Vector2(680, 500), 1.0)
	assert_true(stubby.get("short", false), "wider than tall: the sideways phone layouts")
	assert_gte(stubby.base.x, 853, "never narrower than on the smallest phone")
	assert_almost_eq(float(stubby.base.x) / stubby.base.y, 680.0 / 500.0, 0.01, "the window's own shape")
	var square := F.pick(Vector2(700, 660), 1.0)
	assert_false(square.portrait)
	assert_gt(F.ui_scale(Vector2(700, 660), square.base), 0.85, "a square window isn't shrunk to fit 960 across")


func test_tablet_landscape_is_wide() -> void:
	var fit := F.pick(Vector2(2360, 1640), IPAD)
	assert_false(fit.portrait)
	assert_between(fit.base.x, 960, 1280)


func test_opened_foldable() -> void:
	var wide := F.pick(Vector2(2208, 1768), FOLD)
	assert_false(wide.portrait, "held wide")
	assert_eq(wide.base.x, 947, "one dp per pixel")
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


func test_no_safe_area_means_no_insets() -> void:
	var win := Rect2(0, 0, 1179, 2556)
	assert_eq(F.safe_insets(win, win, 3.0), Vector4.ZERO)
	assert_eq(F.safe_insets(win, Rect2(), 3.0), Vector4.ZERO, "a missing safe area is ignored")


func test_notch_and_home_bar_in_portrait() -> void:
	# iPhone 15: 59 pt at the top (Dynamic Island), 34 pt home bar, 3 px per pt.
	var win := Rect2(0, 0, 1179, 2556)
	var safe := Rect2(0, 177, 1179, 2556 - 177 - 102)
	var base: Vector2i = F.pick(win.size, PHONE).base
	var insets := F.safe_insets(win, safe, F.ui_scale(win.size, base))
	assert_eq(insets.x, 0.0)
	assert_eq(insets.z, 0.0)
	assert_almost_eq(insets.y, 177.0 / (1179.0 / 390.0), 0.01, "top inset in UI pixels")
	assert_gt(insets.w, 0.0, "home bar")


func test_notch_on_the_side_in_landscape() -> void:
	var win := Rect2(0, 0, 2556, 1179)
	var safe := Rect2(177, 0, 2556 - 354, 1179 - 63)
	var insets := F.safe_insets(win, safe, F.ui_scale(win.size, Vector2i(1280, 720)))
	assert_gt(insets.x, 0.0)
	assert_almost_eq(insets.x, insets.z, 0.01, "both sides, so the layout stays centred")
	assert_eq(insets.y, 0.0)


func test_ui_scale_follows_the_tighter_side() -> void:
	assert_almost_eq(F.ui_scale(Vector2(2560, 1440), Vector2i(1280, 720)), 2.0, 0.001)
	assert_almost_eq(F.ui_scale(Vector2(2556, 1179), Vector2i(1280, 720)), 1179.0 / 720.0, 0.001)


func test_no_fold_changes_nothing() -> void:
	var f := F.fold_layout(Vector2(1878, 2670), Rect2(), false)
	assert_eq(f.insets, Vector4.ZERO)
	assert_eq(f.world_bottom, 0.0)


func test_tabletop_puts_the_world_above_the_fold() -> void:
	# Held wide, half open: the fold runs across the middle.
	var f := F.fold_layout(Vector2(2670, 1878), Rect2(0, 930, 2670, 18), true)
	assert_eq(f.insets, Vector4(0, 948, 0, 0), "the UI sits below the fold")
	assert_eq(f.world_bottom, 1878.0 - 930.0, "the world sits above it")
	assert_eq(f.world_sides, Vector2.ZERO)


func test_a_flat_crease_does_nothing() -> void:
	assert_eq(F.fold_layout(Vector2(2670, 1878), Rect2(0, 930, 2670, 0), false).insets, Vector4.ZERO)
	assert_eq(F.fold_layout(Vector2(1878, 2670), Rect2(939, 0, 0, 2670), false).insets, Vector4.ZERO)


func test_two_screens_keep_the_ui_on_one() -> void:
	# Surface Duo spanned: two 1350 px screens and an 84 px hinge between.
	var f := F.fold_layout(Vector2(2784, 1800), Rect2(1350, 0, 84, 1800), false)
	assert_eq(f.insets, Vector4(0, 0, 2784 - 1350, 0), "the UI on the left screen")
	assert_eq(f.world_bottom, 0.0)


func test_a_book_half_open_keeps_the_ui_on_the_wider_side() -> void:
	var f := F.fold_layout(Vector2(1878, 2670), Rect2(1000, 0, 0, 2670), true)
	assert_eq(f.insets, Vector4(0, 0, 878, 0), "left is wider")
	assert_eq(f.world_sides, Vector2(1000, 0), "the world on the right")
	var g := F.fold_layout(Vector2(1878, 2670), Rect2(800, 0, 0, 2670), true)
	assert_eq(g.insets, Vector4(800, 0, 0, 0), "right is wider")
	assert_eq(g.world_sides, Vector2(0, 1078), "the world on the left")
