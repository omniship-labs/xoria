class_name XoriaPostEffects
extends RefCounted
## Whole-picture effects that bring the build closer to the concept paintings:
## a soft glow on the brightest light, a colour grade that mutes and unifies
## the palette (cool shadows, warm cream highlights), and depth of field in
## photo mode. Each renderer gets what it can draw (Technical design, "World
## and rendering"):
##
## - Forward+ (desktop): glow, grade, photo depth of field.
## - Mobile (phones' apps): glow on fewer levels, grade, photo depth of field
##   at a lower quality (project setting `.mobile`).
## - Compatibility (the web): its own lighter glow and the grade. It has no
##   depth of field, so web photos stay sharp all over.
##
## Battery saver and a device that can't keep up (ease.gd) drop the glow and
## keep the grade, which costs nothing extra (it runs in the tonemap pass that
## already draws every frame). A headset gets neither until that play mode is
## built and measured.

enum Renderer { FORWARD_PLUS, MOBILE, COMPATIBILITY }

## Only light brighter than this glows: the sun on the sky, lanterns, runes
## and the marks' seams. Lit grass, dirt and the marks themselves stay under
## it, so the board stays crisp (Art bible, "Keeping play readable").
const GLOW_THRESHOLD := 0.95
## The web's glow works on a narrower range of light, so it starts lower.
const COMPAT_GLOW_THRESHOLD := 0.85
## A whisper of glow over everything: the soft haze of a painting. The web
## only: in the apps' renderers it spreads over seven levels of blur and lays a
## pale veil over the whole picture.
const BLOOM := 0.06
const APP_BLOOM := 0.0
## How strong the glow is: the apps' is wider, so it takes less.
const GLOW_INTENSITY := 0.5
const APP_GLOW_INTENSITY := 0.35

## The grade: a touch less saturation, as in the paintings. Kept light: the
## lands' own colours are already on the paintings' palette, and a stronger
## grade on top turned the play view grey (tests/test_post_effects.gd).
const SATURATION := 0.95
const CONTRAST := 1.0
## The apps' renderers fill the shadows with light from the sky, which softens
## the colours; a little more of both brings them back to the web's.
const APP_SATURATION := 1.08
const APP_CONTRAST := 1.05
## Where black and white land after the grade: shadows lifted a touch and
## cool, the brightest light a warm cream instead of paper white.
const SHADOW := Color(0.015, 0.018, 0.035)
const MIDTONE := Color(0.51, 0.5, 0.485)
const HIGHLIGHT := Color(1.0, 0.985, 0.95)

## Photo mode focuses where the centre of the frame meets the ground, up to
## this far (metres); past it (the sky, the far haze) it focuses this far.
const FOCUS_FAR := 160.0
## How much of the way to a new focus it moves each frame, so the blur
## follows the drone smoothly instead of jumping.
const FOCUS_EASE := 0.25
## The ray steps this far at a time looking for the ground (metres).
const FOCUS_STEP := 0.5
## Blur is soft, so the land still reads in the photo.
const BLUR := 0.1
## Nothing nearer than this is blurred in front (metres).
const NEAR_MIN := 1.0


## The renderer drawing this run.
static func current_renderer() -> int:
	match RenderingServer.get_current_rendering_method():
		"mobile":
			return Renderer.MOBILE
		"gl_compatibility":
			return Renderer.COMPATIBILITY
		_:
			return Renderer.FORWARD_PLUS


## Whether a headset is drawing the world.
static func in_headset() -> bool:
	var xr := XRServer.primary_interface
	return xr != null and xr.is_initialized()


## What to switch on for this renderer and device, as plain values.
static func settings_for(renderer: int, phone: bool, battery_saver: bool,
		headset: bool = false, eased: bool = false) -> Dictionary:
	var compat := renderer == Renderer.COMPATIBILITY
	var out := {
		glow = not headset and not battery_saver and not eased,
		grade = not headset,
		photo_dof = not headset and not compat,
		glow_threshold = COMPAT_GLOW_THRESHOLD if compat else GLOW_THRESHOLD,
		glow_intensity = GLOW_INTENSITY if compat else APP_GLOW_INTENSITY,
		glow_bloom = BLOOM if compat else APP_BLOOM,
		saturation = SATURATION if compat else APP_SATURATION,
		contrast = CONTRAST if compat else APP_CONTRAST,
		# Levels 1 to 7 (Forward+ and Mobile; the web's glow has none): wide
		# and soft, like light bleeding into mist. Each level costs the ones
		# below it too, so a phone stops a level sooner.
		glow_levels = [0.0, 0.4, 1.0, 0.8, 0.4, 0.0, 0.0],
	}
	if phone and not compat:
		out.glow_levels = [0.0, 0.0, 1.0, 0.7, 0.0, 0.0, 0.0]
	return out


## Puts the effects on an environment. Safe to call again when a setting
## changes: it sets every value each time.
static func apply(env: Environment, s: Dictionary) -> void:
	env.glow_enabled = s.glow
	env.glow_intensity = s.glow_intensity
	env.glow_bloom = s.glow_bloom
	env.glow_hdr_threshold = s.glow_threshold
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_normalized = false
	for i in 7:
		env.set_glow_level(i, s.glow_levels[i])
	env.adjustment_enabled = s.grade
	env.adjustment_saturation = s.saturation
	env.adjustment_contrast = s.contrast
	env.adjustment_brightness = 1.0
	env.adjustment_color_correction = grade_ramp() if s.grade else null


## Puts the effects on the world's environment.
static func apply_to_world(world: Node, s: Dictionary) -> void:
	var node := world.get_node_or_null("WorldEnvironment") as WorldEnvironment if world else null
	if node == null or node.environment == null:
		return
	apply(node.environment, s)


static var _ramp: GradientTexture1D


## The grade as a ramp: each channel's value in, its graded value out.
static func grade_ramp() -> GradientTexture1D:
	if _ramp:
		return _ramp
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([SHADOW, MIDTONE, HIGHLIGHT])
	_ramp = GradientTexture1D.new()
	_ramp.gradient = g
	_ramp.width = 256
	return _ramp


## How far from origin, looking along dir, the view meets the ground, in
## metres (FOCUS_FAR when it doesn't). height(x, z) gives the ground's height.
static func focus_distance(origin: Vector3, dir: Vector3, height: Callable,
		far: float = FOCUS_FAR) -> float:
	var d := dir.normalized()
	if d == Vector3.ZERO:
		return far
	var t := FOCUS_STEP
	while t < far:
		var p := origin + d * t
		if p.y <= height.call(p.x, p.z):
			return t
		t += FOCUS_STEP
	return far


## Camera attributes for photo mode, focused at focus metres.
static func photo_attributes(focus: float) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true
	a.dof_blur_amount = BLUR
	set_focus(a, focus)
	return a


## Moves the focus: sharp from a little in front of the focus to a quarter
## as far again behind it, softening beyond.
static func set_focus(a: CameraAttributesPractical, focus: float) -> void:
	focus = maxf(focus, NEAR_MIN)
	a.dof_blur_far_distance = focus * 1.25 + 1.0
	a.dof_blur_far_transition = focus + 2.0
	var near := focus * 0.6
	a.dof_blur_near_enabled = near > NEAR_MIN
	a.dof_blur_near_distance = maxf(near, NEAR_MIN)
	a.dof_blur_near_transition = maxf(near * 0.6, 0.5)
