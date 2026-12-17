class_name XoriaPhoneTier
extends RefCounted
## What a phone's GPU can afford. Measured on the play view: the cloud
## raymarch is over half the frame, MSAA another third, and a retina screen
## has far more pixels than the game needs for its soft painted look. So on a
## phone (the native app or a phone's browser) the clouds are lit from their
## own thickness with fewer steps, MSAA is off and the 3D picture is drawn at
## a lower scale, then stretched up; the interface stays sharp at full size.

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


## Puts the phone settings on a viewport. Does nothing on a desktop.
static func apply(vp: Viewport) -> void:
	if not is_phone():
		return
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale_for(vp.size)


## Frames a second a phone draws for now (Engine.max_fps), so every frame is
## finished and the phone runs cooler. Battery saver has the same 30 on any device.
const FPS_CAP := 30


## The frame cap to set: 0 is no cap.
static func frame_cap(battery_saver: bool, phone: bool = is_phone()) -> int:
	return FPS_CAP if (battery_saver or phone) else 0
