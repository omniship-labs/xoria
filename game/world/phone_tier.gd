class_name XoriaPhoneTier
extends RefCounted
## What a phone's GPU can afford. MSAA costs a large part of the play view,
## and a retina screen has far more pixels than the game needs for its soft
## painted look. So on a phone (the native app or a phone's browser) MSAA is
## off and the 3D picture is drawn at a lower scale, then stretched up; the
## interface stays sharp at full size.
## The stretch uses a spatial upscaler where the device has one (mode_for),
## which keeps edges and painted detail much crisper than a plain bilinear
## stretch for a small, fixed cost per frame.

## The most 3D pixels drawn: the scale drops until the picture fits.
const MAX_3D_PIXELS := 1_300_000
## The scale never drops below this, so the picture stays clean.
const MIN_SCALE := 0.5
## Nor below this on a device that can't keep up (ease.gd).
const MIN_SCALE_EASED := 0.3


## The phone and tablet apps, and the website on a phone or tablet.
static func is_phone() -> bool:
	return OS.has_feature("mobile") or is_phone_browser()


## Whether this is the website on a phone or tablet. Godot goes by the name the
## browser gives itself, and every iPad, and any phone asked for the desktop
## site, calls itself a computer. So a touch screen as the main way to point
## counts too.
static func is_phone_browser() -> bool:
	if not OS.has_feature("web"):
		return false
	if _phone_browser < 0:
		_phone_browser = int(OS.has_feature("web_ios") or OS.has_feature("web_android")
			or bool(JavaScriptBridge.eval(TOUCHES, true)))
	return _phone_browser == 1


## Asks the browser once; -1 before that. No Mac has a touch screen.
static var _phone_browser := -1
const TOUCHES := "navigator.maxTouchPoints > 1 && (/Mac/.test(navigator.userAgent)" \
	+ " || matchMedia('(pointer: coarse)').matches) ? 1 : 0"


## The 3D render scale for a window of this many pixels: 1 when it is small
## enough already.
static func scale_for(window_px: Vector2i, most := MAX_3D_PIXELS) -> float:
	var px := float(window_px.x) * float(window_px.y)
	if px <= most:
		return 1.0
	return clampf(sqrt(most / px), MIN_SCALE if most >= MAX_3D_PIXELS else MIN_SCALE_EASED, 1.0)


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


## The most pixels a computer's screen may have for the full edge smoothing:
## above it (a Mac's Retina screen, a 4K one) they are so small that two samples
## each look the same as four, which took 58 bytes a pixel more than none, 330 MB
## on a 14-inch MacBook Pro.
const FULL_MSAA_PIXELS := 4_000_000


## The edge smoothing for a computer whose screen has this many pixels, where
## the project asks for this much. It goes by the screen and not the window, so
## pulling the window larger never changes it.
static func desktop_msaa(screen_px: Vector2i, asked: Viewport.MSAA) -> Viewport.MSAA:
	if screen_px.x * screen_px.y <= FULL_MSAA_PIXELS:
		return asked
	return mini(asked, Viewport.MSAA_2X) as Viewport.MSAA


## The most 3D pixels a computer draws, a 2560x1440 screen's worth. A sharper
## screen gets the picture stretched up, like a phone's: a 14-inch MacBook Pro
## drew 8 million of them 120 times a second, for looks nobody could tell from
## half as many, and its fans were heard.
const MAX_COMPUTER_PIXELS := 3_700_000
## The most frames a second a computer draws, for the same reason. The rate is
## one the screen divides into, so each frame shows for the same time: 60 on
## screens of 60, 120 and 240 Hz, 72 on one of 144.
const MAX_COMPUTER_RATE := 75.0


## The frame cap for a computer whose screen has this rate: 0, for none, where
## the screen holds the game to it anyway or doesn't say (a browser).
static func computer_cap(refresh: float) -> int:
	if refresh <= MAX_COMPUTER_RATE:
		return 0
	return roundi(refresh / ceilf(refresh / MAX_COMPUTER_RATE))


## How far the picture is eased on this device (ease.gd): main.gd sets it.
static var eased := 0


## Puts the phone settings on a viewport, or a computer's. Safe to call again.
static func apply(vp: Viewport) -> void:
	var look := XoriaEase.look(eased, is_phone())
	if not is_phone():
		var asked: Viewport.MSAA = ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d")
		vp.msaa_3d = mini(desktop_msaa(DisplayServer.screen_get_size(), asked), look.msaa) as Viewport.MSAA
		var computer := RenderingServer.get_current_rendering_method()
		vp.scaling_3d_scale = scale_for(vp.size, look.pixels)
		vp.scaling_3d_mode = mode_for(vp.scaling_3d_scale, computer, computer != "gl_compatibility" and has_metalfx())
		vp.mesh_lod_threshold = 1.0 if look.near_detail else LOD_PIXELS
		return
	var s := scale_for(vp.size, look.pixels)
	var method := RenderingServer.get_current_rendering_method()
	var metalfx := method != "gl_compatibility" and has_metalfx()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = mode_for(s, method, metalfx)
	vp.scaling_3d_scale = s
	vp.mesh_lod_threshold = LOD_PIXELS


## How far, in pixels of the 3D picture, a simpler version of a mesh may stray
## from the full one before the full one is drawn (1 on a desktop).
const LOD_PIXELS := 4.0
## Props lower than this many metres cast no sun shadow on a phone: the crops,
## grass, pebbles and flat ground were nearly half of the triangles drawn into
## the shadow map, for shadows a phone hardly shows. The shade baked into each
## land (XoriaLandShade) still grounds them.
const SHADOW_HEIGHT := 0.5


## The sun's shadows for a phone: two passes over the world in place of four.
static func lighten_sun(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## The camera heights, in metres, between which a phone's sun shadows fade out on
## the way up. The highest view of one land is at 27 m, the lowest of the whole
## board at 44 m. From there the shadows are a pixel or two wide, and most of
## the board lies past the distance they are drawn to anyway, but drawing them
## took a sixth of the frame (issue #71).
const SHADOWS_FULL := 30.0
const SHADOWS_GONE := 43.0


## How dark a phone's sun shadows are from this high up: 1 as set, 0 none.
static func shadow_strength(height: float) -> float:
	return 1.0 - smoothstep(SHADOWS_FULL, SHADOWS_GONE, height)


## Stops a land's low props casting shadows. Returns how many it stopped.
static func trim_shadows(land_root: Node3D) -> int:
	var stopped := 0
	var to_land := land_root.global_transform.affine_inverse()
	for g: GeometryInstance3D in land_root.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var height := 0.0
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			height = (to_land * g.global_transform * g.get_aabb()).size.y
		elif g is MultiMeshInstance3D and g.has_meta(XoriaPropBatch.PLACES):
			# A batch is as tall as its tallest copy, wherever the copies stand.
			var box := (g as MultiMeshInstance3D).multimesh.mesh.get_aabb()
			for place in XoriaPropBatch.places_of(g):
				height = maxf(height, (place * box).size.y)
		else:
			continue
		if height < SHADOW_HEIGHT:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stopped += 1
	return stopped


## Frames a second with the battery saver on, on any device, and in a phone's
## browser. The phone apps find what they can hold (pace.gd).
const FPS_CAP := 30


## Frames a second on a computer while nobody can see the window: enough for a
## friend's move and the computer's thinking to go on. Without a cap the engine
## ran the game about 145 times a second there, drawing nothing.
const HIDDEN_FPS := 10


## The frame cap to set: 0 is no cap.
static func frame_cap(battery_saver: bool, phone: bool = is_phone()) -> int:
	return FPS_CAP if (battery_saver or phone) else 0


## Whether a phone app finds its own frame rate (pace.gd).
static func finds_its_pace() -> bool:
	return is_phone() and not is_phone_browser()
