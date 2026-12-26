class_name XoriaLayoutFit
extends RefCounted

## Picks the UI's layout (phone portrait or wide) and base size from the
## window, so phones, foldables and tablets each get readable text and the
## layout that suits their shape.
##
## Desktop browsers and desktop apps keep one rule: portrait when the window
## is clearly taller than wide, on a 390 by 700 base; otherwise wide on 1280
## by 720.
##
## Phone and tablet apps, and the website on a phone or tablet, also know the
## screen's density. A phone held sideways gets the short layout: the wide
## layouts on a base about 480 pixels tall, so text keeps its upright size.
## Density also tells a big screen (tablet, opened foldable: shortest side
## 600 dp or more) from a phone. A big screen keeps the wide layouts (centred
## panels, not the phone's edge-to-edge ones) both ways up. Its base grows with
## the screen: about 1.1 dp per base pixel upright, on a base 744 to 960 across,
## and 1 dp per pixel held wide, up to 1280 across. Folding a phone, or
## resizing a window on a tablet, changes the window, and the layout follows.

## Shortest side, in dp, from which a screen counts as big (Android's own
## line between phones and tablets).
const BIG_SCREEN_DP := 600.0
const PHONE_PORTRAIT := Vector2i(390, 700)
const WIDE := Vector2i(1280, 720)
## Base widths for a big screen held upright: the wide layouts need the first,
## and the second keeps text from getting small on the largest tablets.
const BIG_UPRIGHT := Vector2(744.0, 960.0)
const BIG_UPRIGHT_DP_PER_BASE := 1.1
## A small window (split screen, say) less wide than this for its height gets
## the upright phone layouts: the sideways ones need more width.
const SHORT_LEAST_ASPECT := 1.2


## True for a phone's screen (also a foldable's outer one): the density is
## known and the shortest side is under BIG_SCREEN_DP.
static func is_phone_sized(win: Vector2, dp_per_px: float) -> bool:
	return dp_per_px > 0.0 and minf(win.x, win.y) * dp_per_px < BIG_SCREEN_DP


## The part of the window the UI's layout is picked for, in pixels: one of two
## screens or one side of a book half open (fold, the insets from fold_layout).
## On a phone it also leaves out what the clock, the camera and the home bar
## cover (safe): a closed iPhone Duo gives up 84 points down its right side,
## and every menu has to fit in what is left. So does a big screen (an opened
## one gives up 34 points for the home bar), as long as what is left is still big.
static func free_pane(win: Vector2, dp_per_px: float, fold: Vector4, safe: Vector4) -> Vector2:
	var pane := Vector2(win.x - fold.x - fold.z, win.y)
	if dp_per_px <= 0.0:
		return pane
	var clear := Vector2(win.x - maxf(fold.x, safe.x) - maxf(fold.z, safe.z), win.y - safe.y - safe.w)
	return clear if is_phone_sized(pane, dp_per_px) or is_big(clear, dp_per_px) else pane


## A base picked for a pane, widened to the whole window at the same scale.
static func widen(base: Vector2i, pane: Vector2, win: Vector2) -> Vector2i:
	if pane == win:
		return base
	var scale := ui_scale(pane, base)
	return Vector2i(roundi(win.x / scale), roundi(win.y / scale))


## Whether a window (in pixels) is as big as a tablet's.
static func is_big(win: Vector2, dp_per_px: float) -> bool:
	return dp_per_px > 0.0 and minf(win.x, win.y) * dp_per_px >= BIG_SCREEN_DP


## Returns {"portrait": bool, "base": Vector2i}, with "short": true for a phone
## held sideways and "big": true for a big screen held upright. win is the
## window in pixels; dp_per_px is 1 / (screen dpi / 160), or 0 when the density is not known
## (web and desktop).
static func pick(win: Vector2, dp_per_px: float) -> Dictionary:
	if win.x <= 0.0 or win.y <= 0.0:
		return {"portrait": false, "base": WIDE}
	var win_dp := win * dp_per_px
	if not is_big(win, dp_per_px):
		var tall := win.x < win.y * (SHORT_LEAST_ASPECT if dp_per_px > 0.0 else 0.8)
		if tall or dp_per_px <= 0.0:
			return {"portrait": tall, "base": PHONE_PORTRAIT if tall else WIDE}
		return {"portrait": false, "short": true, "base": short_base(win_dp)}
	if win.x < win.y:
		var w := clampf(win_dp.x / BIG_UPRIGHT_DP_PER_BASE, BIG_UPRIGHT.x, BIG_UPRIGHT.y)
		return {"portrait": true, "big": true,
			"base": Vector2i(roundi(w), roundi(w * win_dp.y / win_dp.x))}
	# No wider than the window's shape at 720 tall, so a nearly square window
	# isn't drawn smaller than it has to be.
	var least := clampf(WIDE.y * win_dp.x / win_dp.y, BIG_UPRIGHT.x, 960.0)
	var wide_w := clampf(win_dp.x, least, float(WIDE.x))
	return {"portrait": false, "base": Vector2i(roundi(wide_w), WIDE.y)}


## Base for a phone held sideways: the wide layouts on a short base, so text
## and buttons keep about their upright size instead of shrinking to half.
## SHORT_DP_PER_BASE dp per base pixel, height clamped to SHORT_HEIGHT: at
## least 480, so every menu fits the shortest phones (an iPhone SE sideways is
## 375 dp tall), where the UI draws a little smaller. The base is at least
## SHORT_LEAST_WIDTH across, as on that phone, so a stubbier window (half a
## tablet's screen) gets a taller base instead of a squeezed one.
const SHORT_DP_PER_BASE := 0.82
const SHORT_HEIGHT := Vector2(480.0, 540.0)
const SHORT_LEAST_WIDTH := 853.0


static func short_base(win_dp: Vector2) -> Vector2i:
	var h := clampf(win_dp.y / SHORT_DP_PER_BASE, SHORT_HEIGHT.x, SHORT_HEIGHT.y)
	var w := h * win_dp.x / win_dp.y
	if w < SHORT_LEAST_WIDTH:
		w = SHORT_LEAST_WIDTH
		h = w * win_dp.y / win_dp.x
	return Vector2i(roundi(w), roundi(h))


## dp per pixel for this device: known in the phone and tablet apps, 0
## elsewhere. A --density=<dpi> user argument (after --) sets it for testing.
static func device_dp_per_px() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--density="):
			var dpi := arg.trim_prefix("--density=").to_float()
			return 160.0 / dpi if dpi > 0.0 else 0.0
	# The website on a phone or tablet: the browser's pixel ratio gives CSS
	# pixels, which are the phone's dp. Desktop browsers keep the old rule.
	if XoriaPhoneTier.is_phone_browser():
		var ratio := DisplayServer.screen_get_scale()
		return 1.0 / ratio if ratio > 0.0 else 0.0
	if not OS.has_feature("mobile"):
		return 0.0
	# iOS: Apple's points are its dp, and the screen scale is always right,
	# while Godot's dpi comes from a list of models that misses new ones
	# (such as iPhone Duo).
	if OS.get_name() == "iOS":
		var scale := DisplayServer.screen_get_scale()
		return 1.0 / scale if scale > 0.0 else 0.0
	var dpi := float(DisplayServer.screen_get_dpi())
	return 160.0 / dpi if dpi > 0.0 else 0.0


## How far the UI must stay in from each edge, in UI pixels, to keep clear of
## notches, camera holes, rounded corners and the home bar. window and safe
## are in screen pixels (DisplayServer.get_display_safe_area()); ui_scale is
## screen pixels per UI pixel. Returns left, top, right, bottom as x, y, z, w.
static func safe_insets(window: Rect2, safe: Rect2, ui_scale: float) -> Vector4:
	if ui_scale <= 0.0 or safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return Vector4.ZERO
	var left := maxf(safe.position.x - window.position.x, 0.0)
	var top := maxf(safe.position.y - window.position.y, 0.0)
	var right := maxf(window.end.x - safe.end.x, 0.0)
	var bottom := maxf(window.end.y - safe.end.y, 0.0)
	return Vector4(left, top, right, bottom) / ui_scale


## Screen pixels per UI pixel for a window shown on a base size, with the
## project's canvas_items stretch and expand aspect.
static func ui_scale(win: Vector2, base: Vector2i) -> float:
	if base.x <= 0 or base.y <= 0:
		return 1.0
	return minf(win.x / float(base.x), win.y / float(base.y))


## The safe area for this device, in screen pixels: the phone's own in the
## apps, the whole window elsewhere. A --insets=<left>,<top>,<right>,<bottom>
## user argument (screen pixels, after --) fakes one for testing.
static func device_safe_insets_px() -> Vector4:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--insets="):
			var p := arg.trim_prefix("--insets=").split(",")
			if p.size() == 4:
				return Vector4(p[0].to_float(), p[1].to_float(), p[2].to_float(), p[3].to_float())
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var win := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
	return safe_insets(win, Rect2(DisplayServer.get_display_safe_area()), 1.0)


## Where a fold or hinge puts the UI and the world (Surface Duo spanned,
## book foldables, iPhone Duo and flip phones half open). win and fold are in
## screen pixels; fold is empty when there is none.
##
## - A fold across the screen, half open (tabletop): the world sits above the
##   fold and every screen and the in-game bar sit below it.
## - A fold down the screen with a real gap (two screens), or half open like a
##   book: the UI keeps to the wider side, clear of the fold, and the world is
##   centred on the other, like facing pages.
## - A flat crease does nothing.
##
## Returns {"insets": Vector4 (left, top, right, bottom, screen pixels) to add
## to the safe area, "world_bottom": screen pixels kept free under the world,
## "world_sides": screen pixels kept free left (x) and right (y) of it}.
static func fold_layout(win: Vector2, fold: Rect2, half_open: bool) -> Dictionary:
	var none := {"insets": Vector4.ZERO, "world_bottom": 0.0, "world_sides": Vector2.ZERO}
	if fold.size.x <= 0.0 and fold.size.y <= 0.0:
		return none
	var across := fold.size.x >= fold.size.y
	if across:
		if not half_open:
			return none
		return {"insets": Vector4(0, fold.end.y, 0, 0), "world_bottom": win.y - fold.position.y,
			"world_sides": Vector2.ZERO}
	if not half_open and fold.size.x <= 0.0:
		return none
	var left := fold.position.x
	var right := win.x - fold.end.x
	# Pages of the same size, give or take a pixel, put the UI on the left.
	if left >= right - 2.0:
		return {"insets": Vector4(0, 0, win.x - fold.position.x, 0), "world_bottom": 0.0,
			"world_sides": Vector2(fold.end.x, 0.0)}
	return {"insets": Vector4(fold.end.x, 0, 0, 0), "world_bottom": 0.0,
		"world_sides": Vector2(0.0, win.x - fold.position.x)}


## The fold the iPhone app's native code last told of ({"op":"fold"}, see
## XoriaNative.swift): {"rect", "half_open"}, or empty before it has.
static var native_fold := {}


## Takes in the native code's fold message, in screen pixels.
static func set_native_fold(msg: Dictionary) -> void:
	var rect := Rect2(float(msg.get("x", 0.0)), float(msg.get("y", 0.0)),
		maxf(float(msg.get("w", 0.0)), 0.0), maxf(float(msg.get("h", 0.0)), 0.0))
	native_fold = {"rect": rect, "half_open": rect.has_area() and bool(msg.get("half", false))}


## The fold for this device, in screen pixels, and whether it is half open:
## from the native code on iPhone, the XoriaFold plugin where the app has one
## (Android), or a --fold=<x>,<y>,<w>,<h>[,half] user argument for testing.
## None elsewhere.
static func device_fold() -> Dictionary:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fold="):
			var p := arg.trim_prefix("--fold=").split(",")
			if p.size() >= 4:
				return {"rect": Rect2(p[0].to_float(), p[1].to_float(), p[2].to_float(), p[3].to_float()),
					"half_open": p.size() > 4 and p[4] == "half"}
	if not native_fold.is_empty():
		# A flat iPhone Duo has no gap, so its fold counts only half open.
		return native_fold if native_fold.half_open else {"rect": Rect2(), "half_open": false}
	if Engine.has_singleton("XoriaFold"):
		var plugin := Engine.get_singleton("XoriaFold")
		var r: Array = plugin.call("fold_rect")
		if r.size() == 4:
			return {"rect": Rect2(r[0], r[1], r[2], r[3]), "half_open": bool(plugin.call("is_half_open"))}
	return {"rect": Rect2(), "half_open": false}
