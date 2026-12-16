class_name XoriaLayoutFit
extends RefCounted

## Picks the UI's layout (phone portrait or wide) and base size from the
## window, so phones, foldables and tablets each get readable text and the
## layout that suits their shape.
##
## Web and desktop keep one rule: portrait when the window is clearly taller
## than wide, on a 390 by 700 base; otherwise wide on 1280 by 720.
##
## Phone and tablet apps also know the screen's density, so they can tell a
## big screen (tablet, opened foldable: shortest side 600 dp or more) from a
## phone. A big screen goes portrait as soon as it is taller than wide, and its
## base grows with the screen so the UI is not blown up to phone size: about
## 1.2 dp per base pixel in portrait, and 1 dp in wide, with the wide base
## between 960 and 1280 pixels across. Folding or unfolding a phone changes
## the window, and the layout follows.

## Shortest side, in dp, from which a screen counts as big (Android's own
## line between phones and tablets).
const BIG_SCREEN_DP := 600.0
const PHONE_PORTRAIT := Vector2i(390, 700)
const WIDE := Vector2i(1280, 720)


## Returns {"portrait": bool, "base": Vector2i}. win is the window in pixels;
## dp_per_px is 1 / (screen dpi / 160), or 0 when the density is not known
## (web and desktop).
static func pick(win: Vector2, dp_per_px: float) -> Dictionary:
	if win.x <= 0.0 or win.y <= 0.0:
		return {"portrait": false, "base": WIDE}
	var win_dp := win * dp_per_px
	var big := dp_per_px > 0.0 and minf(win_dp.x, win_dp.y) >= BIG_SCREEN_DP
	if not big:
		var tall := win.x < win.y * 0.8
		return {"portrait": tall, "base": PHONE_PORTRAIT if tall else WIDE}
	if win.x < win.y:
		var w := clampf(win_dp.x / 1.2, float(PHONE_PORTRAIT.x), 720.0)
		var h := w * float(PHONE_PORTRAIT.y) / float(PHONE_PORTRAIT.x)
		return {"portrait": true, "base": Vector2i(roundi(w), roundi(h))}
	var wide_w := clampf(win_dp.x, 960.0, float(WIDE.x))
	return {"portrait": false, "base": Vector2i(roundi(wide_w), WIDE.y)}


## dp per pixel for this device: known in the phone and tablet apps, 0
## elsewhere. A --density=<dpi> user argument (after --) sets it for testing.
static func device_dp_per_px() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--density="):
			var dpi := arg.trim_prefix("--density=").to_float()
			return 160.0 / dpi if dpi > 0.0 else 0.0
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
