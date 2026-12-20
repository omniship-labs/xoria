class_name XoriaPhoneTier
extends RefCounted
## What a phone's GPU can afford. Measured on the play view: the cloud
## raymarch is over half the frame, MSAA another third, and a retina screen
## has far more pixels than the game needs for its soft painted look. So on a
## phone (the native app or a phone's browser) the clouds are lit from their
## own thickness with fewer steps, MSAA is off and the 3D picture is drawn at
## a lower scale, then stretched up; the interface stays sharp at full size.
## The stretch uses a spatial upscaler where the device has one (mode_for),
## which keeps edges and painted detail much crisper than a plain bilinear
## stretch for a small, fixed cost per frame.

## Steps through the clouds on a phone, against 80 on a desktop.
const CLOUD_STEPS := 24
## The most 3D pixels drawn: the scale drops until the picture fits.
const MAX_3D_PIXELS := 1_300_000
## The scale never drops below this, so the picture stays clean.
const MIN_SCALE := 0.5


static func is_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_ios") \
		or OS.has_feature("web_android")


## The 3D render scale for a window of this many pixels: 1 when it is small
## enough already.
static func scale_for(window_px: Vector2i) -> float:
	var px := float(window_px.x) * float(window_px.y)
	if px <= MAX_3D_PIXELS:
		return 1.0
	return clampf(sqrt(MAX_3D_PIXELS / px), MIN_SCALE, 1.0)


## How the smaller 3D picture is stretched to the screen, for a render scale,
## a rendering method (RenderingServer.get_current_rendering_method()) and
## whether the GPU has Apple's MetalFX spatial scaler. Only spatial upscalers:
## the temporal ones (FSR 2, MetalFX temporal) cost far more on a phone.
## - At full scale nothing is stretched, so bilinear (no pass at all).
## - MetalFX spatial on an iPhone or iPad on Metal (Mobile renderer).
## - FSR 1 where Godot runs it, which in 4.8 is only the Forward+ renderer.
## - Bilinear otherwise: Android's Mobile renderer and the web build
##   (Compatibility) have no spatial upscaler in Godot 4.8.
static func mode_for(scale: float, method: String, metalfx: bool) -> Viewport.Scaling3DMode:
	if scale >= 1.0:
		return Viewport.SCALING_3D_MODE_BILINEAR
	if metalfx and (method == "mobile" or method == "forward_plus"):
		return Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	if method == "forward_plus":
		return Viewport.SCALING_3D_MODE_FSR
	return Viewport.SCALING_3D_MODE_BILINEAR


## Whether this GPU has MetalFX's spatial scaler: Metal on iOS 16 or later.
## The web export leaves RenderingDevice out of the engine, so it is reached
## by name: naming the class in code stops this script compiling there.
static func has_metalfx() -> bool:
	if not ClassDB.class_exists("RenderingDevice") \
			or not RenderingServer.has_method("get_rendering_device"):
		return false
	var rd: Object = RenderingServer.call("get_rendering_device")
	if rd == null:
		return false
	var feature := ClassDB.class_get_integer_constant("RenderingDevice", "SUPPORTS_METALFX_SPATIAL")
	return bool(rd.call("has_feature", feature))


## Puts the phone settings on a viewport. Does nothing on a desktop.
static func apply(vp: Viewport) -> void:
	if not is_phone():
		return
	var s := scale_for(vp.size)
	var method := RenderingServer.get_current_rendering_method()
	var metalfx := method != "gl_compatibility" and has_metalfx()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = mode_for(s, method, metalfx)
	vp.scaling_3d_scale = s


## Frames a second a phone draws for now (Engine.max_fps), so every frame is
## finished and the phone runs cooler. Battery saver has the same 30 on any device.
const FPS_CAP := 30


## The frame cap to set: 0 is no cap.
static func frame_cap(battery_saver: bool, phone: bool = is_phone()) -> int:
	return FPS_CAP if (battery_saver or phone) else 0
